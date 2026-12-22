import AVFoundation
import XCTest
@testable import KalingoCore

private let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../../../Kalingo.swiftpm/Resources/Igbo").standardized
private let library = try! ContentLibrary(json: Data(contentsOf: resources.appendingPathComponent("offline_lessons.json")))
private let engine = DailyEngine(library: library)
private let newYork = TimeZone(identifier: "America/New_York")!

private func at(_ text: String, _ zone: TimeZone = newYork) -> Moment {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return Moment(f.date(from: text)!, zone: zone)
}

@discardableResult
private func learn(_ s: inout ProgressState, _ now: Moment, firstTry: Bool = false) -> LessonReward? {
    guard case .lesson(let p) = engine.today(s, at: now) else { return nil }
    return engine.completeLesson(p.id, allFirstTry: firstTry, state: &s, at: now)
}

final class ContentTests: XCTestCase {
    func testInventory() {
        XCTAssertEqual(library.phrases.count, 83)
        XCTAssertEqual(library.categories.map(\.name), ["Greetings", "Family", "Parents", "Everyday Conversations", "School", "Work", "Parties", "Traveling Back Home"])
        for p in library.phrases { XCTAssertTrue(FileManager.default.fileExists(atPath: resources.appendingPathComponent(p.storageKey).path), p.english) }
    }
    func testIgboLetters() {
        XCTAssertEqual(IgboText.letters("Isaalachi"), ["I", "s", "a", "a", "l", "a", "ch", "i"])
        XCTAssertEqual(IgboText.letters("gbaa"), ["gb", "a", "a"])
        XCTAssertEqual(IgboText.fold("Ụlọ"), "ulo")
    }
}

final class DayTests: XCTestCase {
    func testCalendarFacts() {
        XCTAssertEqual(at("2026-12-22 23:59").day.description, "2026-12-22")
        XCTAssertEqual(at("2026-12-22 12:00").day.weekday, 3) // Tuesday
        XCTAssertEqual(at("2024-02-29 01:00").day + 1, at("2024-03-01 01:00").day)
    }
    func testDaylightSavingDaysStayOneApart() {
        for (a, b) in [("2026-03-07 23:30", "2026-03-08 00:30"), ("2026-03-08 23:30", "2026-03-09 00:30"), ("2026-10-31 23:30", "2026-11-01 00:30"), ("2026-11-01 23:30", "2026-11-02 00:30")] {
            XCTAssertEqual(at(b).day - at(a).day, 1)
        }
    }
}

final class DailyEngineTests: XCTestCase {
    func testOnePhrasePerDayAndNoDoubleRewards() {
        var s = ProgressState()
        let first = library.phrases[0]
        XCTAssertEqual(engine.today(s, at: at("2026-01-05 09:00")), .lesson(first))
        let r = learn(&s, at("2026-01-05 09:00"), firstTry: true)
        XCTAssertEqual(r?.xp, 30)
        XCTAssertEqual(r?.hatched, true)
        XCTAssertEqual(r?.achievements, [.firstWords])
        let saved = s
        XCTAssertNil(engine.completeLesson(first.id, allFirstTry: true, state: &s, at: at("2026-01-05 10:00")))
        XCTAssertNil(engine.completeLesson(library.phrases[1].id, allFirstTry: true, state: &s, at: at("2026-01-05 23:59")))
        XCTAssertEqual(s, saved)
        XCTAssertEqual(engine.today(s, at: at("2026-01-05 23:59")), .done(first))
        XCTAssertEqual(engine.today(s, at: at("2026-01-06 00:01")), .lesson(library.phrases[1]))
    }
    func testMissedDaysKeepThePhraseAndTheGrowth() {
        var s = ProgressState()
        for d in 5...8 { learn(&s, at("2026-01-0\(d) 09:00")) }
        XCTAssertEqual(s.streak, 4)
        engine.assign(&s, at: at("2026-01-09 09:00"))
        XCTAssertEqual(engine.today(s, at: at("2026-02-20 09:00")), .lesson(library.phrases[4]))
        XCTAssertEqual(engine.currentStreak(s, at: at("2026-01-09 20:00")), 4)
        XCTAssertEqual(engine.currentStreak(s, at: at("2026-01-10 09:00")), 0)
        learn(&s, at("2026-02-20 09:00"))
        XCTAssertEqual(s.streak, 1)
        XCTAssertEqual(s.bestStreak, 4)
        XCTAssertEqual(s.stage, .chick)
    }
    func testDaysOffDoNotBreakAStreak() {
        var s = ProgressState()
        s.reminder.days = [2, 4, 6] // Mon, Wed, Fri
        for d in ["05", "07", "09", "12"] { learn(&s, at("2026-01-\(d) 18:00")) }
        XCTAssertEqual(s.streak, 4)
        learn(&s, at("2026-01-16 18:00")) // missed Wednesday
        XCTAssertEqual(s.streak, 1)
    }
    func testFlyingWestDoesNotGiveASecondLesson() {
        var s = ProgressState()
        let lagos = TimeZone(identifier: "Africa/Lagos")!
        learn(&s, at("2026-01-06 02:00", lagos))
        let sameHourInNY = Moment(at("2026-01-06 03:00", lagos).date, zone: newYork)
        XCTAssertEqual(sameHourInNY.day.description, "2026-01-05")
        XCTAssertEqual(engine.today(s, at: sameHourInNY), .done(library.phrases[0]))
        learn(&s, at("2026-01-07 09:00"))
        XCTAssertEqual(s.streak, 2)
    }
    func testCrossingTheDateLineEastKeepsTheStreak() {
        var s = ProgressState()
        learn(&s, at("2026-01-05 21:00", TimeZone(identifier: "Pacific/Honolulu")!))
        learn(&s, at("2026-01-07 09:00", TimeZone(identifier: "Pacific/Auckland")!)) // 13 hours later
        XCTAssertEqual(s.streak, 2)
    }
    func testAWrongClockCannotLockTheLearnerOut() {
        var s = ProgressState()
        learn(&s, at("2027-01-05 09:00"))
        XCTAssertEqual(engine.today(s, at: at("2026-01-05 09:00")), .lesson(library.phrases[1]))
    }
    func testWholeCurriculumThenReview() {
        var s = ProgressState()
        let start = at("2026-01-01 09:00")
        var milestones: [Milestone] = []
        for d in 0..<83 { if let m = learn(&s, Moment(start.date.addingTimeInterval(Double(d) * 86_400), zone: newYork))?.milestone { milestones.append(m) } }
        XCTAssertEqual(milestones, Milestone.allCases)
        XCTAssertEqual(s.streak, 83)
        XCTAssertEqual(Set(s.achievements.keys), Set(Achievement.allCases))
        let next = Moment(start.date.addingTimeInterval(83 * 86_400), zone: newYork)
        guard case .review(let r) = engine.today(s, at: next) else { return XCTFail("expected review") }
        XCTAssertEqual(r.count, GameConfig.dailyReviewSize)
        XCTAssertEqual(engine.completeDailyReview(state: &s, at: next)?.xp, 10)
        XCTAssertNil(engine.completeDailyReview(state: &s, at: next))
        XCTAssertEqual(engine.today(s, at: next), .reviewDone)
        XCTAssertEqual(s.streak, 84)
    }
    func testAccessRulesAreConfigurable() {
        var s = ProgressState()
        var two = engine
        two.access.newPhrasesPerDay = 2
        let now = at("2026-01-05 09:00")
        XCTAssertNotNil(two.completeLesson(library.phrases[0].id, allFirstTry: false, state: &s, at: now))
        XCTAssertNotNil(two.completeLesson(library.phrases[1].id, allFirstTry: false, state: &s, at: now))
        XCTAssertNil(two.completeLesson(library.phrases[2].id, allFirstTry: false, state: &s, at: now))
        XCTAssertEqual(s.streak, 1)
    }
    func testPracticeXPIsCappedAndOnlyForLearnedPhrases() {
        var s = ProgressState()
        learn(&s, at("2026-01-05 09:00"))
        let before = s.xp
        for _ in 0..<50 { _ = engine.recordPractice(library.phrases[0].id, correct: true, state: &s, at: at("2026-01-05 10:00")) }
        XCTAssertEqual(s.xp - before, GameConfig.practiceXPDailyCap)
        XCTAssertEqual(engine.recordPractice(library.phrases[9].id, correct: true, state: &s, at: at("2026-01-06 10:00")), 0)
    }
}

final class ReviewTests: XCTestCase {
    func testSpacing() {
        let day = Day(number: 20_000)
        var r = PhraseRecord(learnedOn: day, due: day + 1, lastPracticed: day)
        ReviewScheduler.update(&r, correct: true, on: day)
        XCTAssertEqual(r.box, 0) // same-day practice doesn't move it up
        ReviewScheduler.update(&r, correct: true, on: day + 1)
        XCTAssertEqual(r.box, 1)
        XCTAssertEqual(r.due, day + 3)
        ReviewScheduler.update(&r, correct: false, on: day + 3)
        XCTAssertEqual(r.box, 0)
        XCTAssertEqual(r.due, day + 4)
        XCTAssertEqual(r.misses, 1)
    }
}

final class LessonPlannerTests: XCTestCase {
    let planner = LessonPlanner(library: library)

    func testEveryPhraseMakesASolvableLesson() {
        for p in library.phrases {
            let steps = planner.lesson(for: p)
            XCTAssertEqual(steps, planner.lesson(for: p), "a reopened lesson must be identical")
            for step in steps {
                switch step.exercise {
                case .listen(let o), .recognize(let o):
                    XCTAssertEqual(o.count, 4, p.english)
                    XCTAssertTrue(o.contains(p))
                    XCTAssertEqual(Set(o.map(\.english)).count, 4)
                    XCTAssertEqual(Set(o.map { IgboText.fold($0.igbo) }).count, 4, p.english)
                case .build(let t), .recall(let t):
                    var pool = t.tiles
                    for a in t.answer { XCTAssertNotNil(pool.firstIndex(of: a).map { pool.remove(at: $0) }, p.english) }
                    XCTAssertFalse(t.isCorrect(Array(t.tiles.prefix(t.answer.count))), "tiles start solved: \(p.english)")
                    // Tiles plus the fixed spaces and punctuation give back the exact phrase.
                    let text = t.answer.enumerated().map { $1 + (t.isSpelling ? t.fixedAfter[$0] ?? "" : "") }.joined(separator: t.isSpelling ? "" : " ")
                    // Spelling tiles are lowercase: a capital I and a small l look the same.
                    XCTAssertEqual(text, t.isSpelling ? p.igbo.lowercased() : p.igbo)
                default: break
                }
            }
        }
    }
    func testLookalikesAreNeverOfferedTogether() {
        func phrase(_ e: String) -> Phrase { library.phrases.first { $0.english == e }! }
        XCTAssertTrue(LessonPlanner.confusable(phrase("Congratulations"), phrase("Cheers")))
        XCTAssertTrue(LessonPlanner.confusable(phrase("Good morning"), phrase("Good evening")))
        XCTAssertFalse(LessonPlanner.confusable(phrase("Yes"), phrase("Welcome")))
    }
    func testPracticeUsesOnlyLearnedPhrases() {
        var s = ProgressState()
        for d in 10...19 { learn(&s, at("2026-01-\(d) 09:00")) }
        for mode in [PracticeMode.mixed, .listenRepeat, .translate, .speaking, .recent, .weekly, .category("greetings")] {
            let steps = planner.practice(mode, state: s, at: at("2026-01-19 12:00"))
            XCTAssertFalse(steps.isEmpty)
            XCTAssertTrue(steps.allSatisfy { s.records[$0.phrase.id] != nil })
        }
        XCTAssertTrue(planner.practice(.needsPractice, state: s, at: at("2026-01-19 12:00")).isEmpty)
        XCTAssertTrue(planner.practice(.mixed, state: ProgressState(), at: at("2026-01-19 12:00")).isEmpty)
    }
}

final class ReminderTests: XCTestCase {
    func testPlan() {
        var r = ReminderSettings()
        r.hour = 19
        let now = at("2026-01-05 10:00")
        let plan = ReminderPlanner.plan(r, birdName: "Kal", doneToday: false, at: now)
        XCTAssertEqual(plan.count, 30)
        XCTAssertEqual(Set(plan.map(\.id)).count, 30)
        XCTAssertEqual(plan[0].id, "kalingo.daily.2026-01-05")
        XCTAssertEqual(plan[0].title, "Kal")
        XCTAssertNil(plan[0].when.timeZone)
        XCTAssertEqual(ReminderPlanner.plan(r, birdName: "", doneToday: true, at: now)[0].id, "kalingo.daily.2026-01-06")
        XCTAssertEqual(ReminderPlanner.plan(r, birdName: "", doneToday: false, at: at("2026-01-05 19:00"))[0].id, "kalingo.daily.2026-01-06")
        r.days = [1]
        XCTAssertEqual(ReminderPlanner.plan(r, birdName: "", doneToday: false, at: now).map(\.id).prefix(2), ["kalingo.daily.2026-01-11", "kalingo.daily.2026-01-18"])
        r.enabled = false
        XCTAssertTrue(ReminderPlanner.plan(r, birdName: "", doneToday: false, at: now).isEmpty)
    }
}

final class PersistenceTests: XCTestCase {
    private func temporary() -> ProgressFile { ProgressFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID())/p.json")) }

    func testRoundTrip() throws {
        let file = temporary()
        XCTAssertEqual(file.load(), ProgressState())
        var s = ProgressState()
        s.birdName = "Ọma"
        s.accessory = .beads
        learn(&s, at("2026-01-05 09:00"))
        try file.save(s)
        XCTAssertEqual(file.load(), s)
    }
    func testDamagedFileFallsBackToBackup() throws {
        let file = temporary()
        var s = ProgressState()
        s.birdName = "Kal"
        try file.save(s)
        s.xp = 5
        try file.save(s)
        try Data("{broken".utf8).write(to: file.url)
        XCTAssertEqual(file.load().birdName, "Kal")
        try file.save(s) // must not copy the broken file over the good backup
        XCTAssertEqual(file.load().xp, 5)
    }
    func testOlderSavesWithMissingFieldsStillLoad() throws {
        let s = try JSONDecoder().decode(ProgressState.self, from: Data(#"{"birdName":"Kal","xp":40}"#.utf8))
        XCTAssertEqual(s.birdName, "Kal")
        XCTAssertEqual(s.reminder, ReminderSettings())
    }
}

final class PronunciationTests: XCTestCase {
    private let matcher = AcousticMatcher(phrases: library.phrases) { resources.appendingPathComponent($0) }

    private func write(_ x: [Float]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(x.count))!
        b.frameLength = b.frameCapacity
        for (i, v) in x.enumerated() { b.floatChannelData![0][i] = v }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: b)
        return url
    }

    func testReferenceMatchesItselfAndNotAnother() throws {
        let p = library.phrases[3], other = library.phrases[40]
        let url = resources.appendingPathComponent(p.storageKey)
        let report = try matcher.evaluate(recording: url, target: p)
        XCTAssertEqual(report.verdict, .matches)
        XCTAssertEqual(report.pace ?? 0, 1, accuracy: 0.01)
        XCTAssertGreaterThan(report.referenceMelody.count, 10)
        XCTAssertEqual(try matcher.evaluate(recording: url, target: other).verdict, .unsure)
    }
    func testUnusableRecordings() throws {
        let p = library.phrases[0]
        XCTAssertEqual(try matcher.evaluate(recording: write([Float](repeating: 0, count: 32_000)), target: p).verdict, .unusable(.silent))
        XCTAssertEqual(try matcher.evaluate(recording: write((0..<32_000).map { _ in Float.random(in: -0.1...0.1) }), target: p).verdict, .unusable(.tooNoisy))
        XCTAssertEqual(try matcher.evaluate(recording: write([Float](repeating: 0, count: 800)), target: p).verdict, .unusable(.tooShort))
    }
    func testServiceSurvivesAnUnreadableFile() async {
        let r = await PronunciationService(engines: [matcher]).evaluate(recording: URL(fileURLWithPath: "/nope.wav"), target: library.phrases[0])
        XCTAssertEqual(r.verdict, .unsure)
    }
}
