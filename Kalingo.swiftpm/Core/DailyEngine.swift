import Foundation

enum TodayPlan: Equatable, Sendable {
    /// A new phrase is waiting.
    case lesson(Phrase)
    /// Today's new phrase is learned.
    case done(Phrase)
    /// Every phrase is learned; today is a short personal review.
    case review([Phrase])
    case reviewDone
}

struct LessonReward: Equatable, Sendable {
    var xp: Int
    var streak: Int
    var stageBefore: BirdStage
    var stageAfter: BirdStage
    var milestone: Milestone?
    var achievements: [Achievement]
    var finishedCategory: String?
    var levelBefore: Int
    var levelAfter: Int
    var hatched: Bool { stageBefore == .egg && stageAfter > .egg }
}

/// The one-phrase-a-day rules. Pure functions over ProgressState.
struct DailyEngine: Sendable {
    let library: ContentLibrary
    var access = AccessPolicy()

    // MARK: Today

    func today(_ state: ProgressState, at now: Moment) -> TodayPlan {
        let open = library.phrases.filter { access.canAccess($0) }
        let learnedToday = open.filter { p in state.records[p.id].map { countsAsToday($0.learnedOn, now.day) } ?? false }
        if learnedToday.count >= access.newPhrasesPerDay, let last = learnedToday.last { return .done(last) }
        if let id = state.assignedPhraseID, let p = library[id], state.records[id] == nil, access.canAccess(p) { return .lesson(p) }
        if let next = open.first(where: { state.records[$0.id] == nil }) { return .lesson(next) }
        if let last = state.lastCompletion, countsAsToday(last.day, now.day) { return .reviewDone }
        return .review(ReviewScheduler.queue(state, library: library, on: now.day, limit: GameConfig.dailyReviewSize))
    }

    /// Pins today's phrase, so new content or a restart can't swap it.
    func assign(_ state: inout ProgressState, at now: Moment) {
        if case .lesson(let p) = today(state, at: now) { state.assignedPhraseID = p.id }
    }

    /// Flying west can make "today" one day earlier than the last lesson. That is still the same
    /// lesson day. Further ahead than that means the clock was wrong, so it is ignored.
    private func countsAsToday(_ day: Day, _ today: Day) -> Bool { (0...1).contains(day - today) }

    // MARK: Completing

    /// Returns nil, and changes nothing, unless this really is today's unfinished phrase.
    func completeLesson(_ phraseID: String, allFirstTry: Bool, state: inout ProgressState, at now: Moment) -> LessonReward? {
        guard case .lesson(let phrase) = today(state, at: now), phrase.id == phraseID else { return nil }
        return reward(&state, at: now, xp: GameConfig.lessonXP + (allFirstTry ? GameConfig.firstTryBonusXP : 0)) { state in
            state.records[phraseID] = PhraseRecord(learnedOn: now.day, due: now.day + GameConfig.reviewIntervals[0], lastPracticed: now.day)
            state.assignedPhraseID = nil
        }
    }

    func completeDailyReview(state: inout ProgressState, at now: Moment) -> LessonReward? {
        guard case .review = today(state, at: now) else { return nil }
        return reward(&state, at: now, xp: GameConfig.dailyReviewXP) { _ in }
    }

    private func reward(_ state: inout ProgressState, at now: Moment, xp: Int, _ change: (inout ProgressState) -> Void) -> LessonReward {
        let learnedBefore = state.learnedIDs, levelBefore = state.level
        change(&state)
        state.xp += xp
        advanceStreak(&state, at: now)
        state.activeDays.insert(now.day)
        let learned = state.learnedIDs
        let earned = Achievement.allCases.filter {
            state.achievements[$0] == nil && $0.isEarned(learned: learned, bestStreak: state.bestStreak, library: library)
        }
        for a in earned { state.achievements[a] = now.day }
        let finished = library.categories.first { c in
            c.phrases.allSatisfy { learned.contains($0.id) } && !c.phrases.allSatisfy { learnedBefore.contains($0.id) }
        }
        return LessonReward(xp: xp, streak: state.streak,
                            stageBefore: .at(phrases: learnedBefore.count), stageAfter: state.stage,
                            milestone: .reached(from: learnedBefore.count, to: learned.count),
                            achievements: earned, finishedCategory: finished?.name,
                            levelBefore: levelBefore, levelAfter: state.level)
    }

    // MARK: Streak

    private func advanceStreak(_ state: inout ProgressState, at now: Moment) {
        if let last = state.lastCompletion, countsAsToday(last.day, now.day) { return }
        state.streak = streakIsAlive(state, at: now) ? state.streak + 1 : 1
        state.bestStreak = max(state.bestStreak, state.streak)
        state.lastCompletion = Completion(day: now.day, date: now.date, zoneOffset: now.zone.secondsFromGMT(for: now.date))
    }

    /// Days the learner chose not to practice never break a streak.
    private func streakIsAlive(_ state: ProgressState, at now: Moment) -> Bool {
        guard let last = state.lastCompletion else { return false }
        guard last.day < now.day else { return true }
        let missed = (last.day.number + 1..<now.day.number).prefix(8).contains { state.reminder.days.contains(Day(number: $0).weekday) }
        if !missed { return true }
        // Flying east can skip a date without a real day passing.
        let travelled = last.zoneOffset != now.zone.secondsFromGMT(for: now.date)
        return travelled && now.day - last.day == 2 && now.date.timeIntervalSince(last.date) < 36 * 3600
    }

    func currentStreak(_ state: ProgressState, at now: Moment) -> Int { streakIsAlive(state, at: now) ? state.streak : 0 }

    // MARK: Practice

    /// Records one practice answer and returns the XP it earned, up to the daily cap.
    func recordPractice(_ phraseID: String, correct: Bool, state: inout ProgressState, at now: Moment) -> Int {
        guard var record = state.records[phraseID] else { return 0 }
        ReviewScheduler.update(&record, correct: correct, on: now.day)
        state.records[phraseID] = record
        if state.practiceXPDay != now.day { state.practiceXPDay = now.day; state.practiceXPToday = 0 }
        guard correct else { return 0 }
        let xp = min(GameConfig.practiceXPPerCorrect, GameConfig.practiceXPDailyCap - state.practiceXPToday)
        state.practiceXPToday += xp
        state.xp += xp
        return xp
    }
}

/// Spaced repetition with a few boxes: right answers wait longer, wrong ones come back tomorrow.
enum ReviewScheduler {
    static func update(_ r: inout PhraseRecord, correct: Bool, on day: Day) {
        let last = GameConfig.reviewIntervals.count - 1
        if correct {
            // Repeating a phrase the same day is welcome but only spaced practice moves it up.
            if day >= r.due { r.box = min(r.box + 1, last) }
            r.due = max(r.due, day + GameConfig.reviewIntervals[r.box])
        } else {
            r.misses += 1
            r.box = 0
            r.due = day + GameConfig.reviewIntervals[0]
        }
        r.lastPracticed = day
    }

    /// Learned phrases, most in need of review first.
    static func queue(_ state: ProgressState, library: ContentLibrary, on day: Day, limit: Int) -> [Phrase] {
        library.phrases.filter { state.records[$0.id] != nil }
            .sorted { a, b in
                let x = state.records[a.id]!, y = state.records[b.id]!
                return (x.due.number, x.box, a.displayOrder) < (y.due.number, y.box, b.displayOrder)
            }
            .prefix(limit).map { $0 }
    }

    static func dueCount(_ state: ProgressState, on day: Day) -> Int { state.records.values.filter { $0.due <= day }.count }

    static func needsPractice(_ state: ProgressState, library: ContentLibrary) -> [Phrase] {
        library.phrases.filter { (state.records[$0.id]?.misses ?? 0) > 0 && state.records[$0.id]!.box < 2 }
    }
}
