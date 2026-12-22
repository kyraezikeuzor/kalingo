import Combine
import SwiftUI
import UIKit

enum AppTab: Hashable, CaseIterable { case home, learn, practice, profile }

/// A full-screen run of exercises.
struct LessonSession: Identifiable {
    enum Kind: Equatable { case daily(Phrase), practice(PracticeMode) }
    let id = UUID()
    let kind: Kind
    let steps: [LessonStep]
}

/// Holds saved progress and the current screen, and connects the core rules to the system.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state: ProgressState
    @Published private(set) var now = Moment()
    @Published var tab: AppTab = .home
    @Published var session: LessonSession?
    @Published private(set) var contentProblem = false

    let library: ContentLibrary
    let engine: DailyEngine
    let planner: LessonPlanner
    let reminders = Reminders()
    let pronunciation: PronunciationService
    private let matcher: AcousticMatcher
    private let file: ProgressFile
    private var bag = Set<AnyCancellable>()
    /// Moves the clock in debug builds, for trying out tomorrow.
    private var clockShift: TimeInterval = 0

    init(file: ProgressFile = .standard) {
        self.file = file
        let loaded = try? ContentBundle.loadLibrary()
        let library = loaded ?? .empty
        self.library = library
        engine = DailyEngine(library: library)
        planner = LessonPlanner(library: library)
        let locate: @Sendable (String) -> URL? = { ContentBundle.url(for: $0) }
        let matcher = AcousticMatcher(phrases: library.phrases, locate: locate)
        self.matcher = matcher
        pronunciation = PronunciationService(engines: [matcher, LegacyEngine(library: library, locate: locate)])
        state = file.load()
        contentProblem = loaded == nil

        #if DEBUG
        applyDemoArguments()
        #endif
        applyFeedbackSettings()
        VoiceRecorder.removeLeftovers()
        reminders.onOpenLesson = { [weak self] in self?.openFromReminder() }
        reminders.start()
        refresh()

        let center = NotificationCenter.default
        for name in [UIApplication.willEnterForegroundNotification, UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange] {
            center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &bag)
        }
        Timer.publish(every: 60, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.tick() }.store(in: &bag)
    }

    // MARK: Reading

    var today: TodayPlan { engine.today(state, at: now) }
    var streak: Int { engine.currentStreak(state, at: now) }
    var isTodayDone: Bool {
        switch today {
        case .done, .reviewDone: true
        default: false
        }
    }
    var todaysPhrase: Phrase? {
        switch today {
        case .lesson(let p), .done(let p): p
        default: nil
        }
    }
    func isLearned(_ p: Phrase) -> Bool { state.records[p.id] != nil }
    func learnedCount(in c: PhraseCategory) -> Int { c.phrases.filter(isLearned).count }

    // MARK: Changing

    /// Every change to saved progress goes through here, so nothing is changed without being saved.
    func update(_ change: (inout ProgressState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        let old = state
        state = next
        try? file.save(next)
        applyFeedbackSettings()
        if old.reminder != next.reminder || old.birdName != next.birdName || old.lastCompletion != next.lastCompletion || old.onboardingDone != next.onboardingDone {
            scheduleReminders()
        }
    }

    func refresh() {
        now = Moment(Date().addingTimeInterval(clockShift))
        update { engine.assign(&$0, at: now) }
        scheduleReminders()
        Task { await reminders.refreshStatus() }
    }

    private func tick() {
        let next = Moment(Date().addingTimeInterval(clockShift))
        if next.day != now.day || next.hour != now.hour { refresh() }
    }

    func scheduleReminders() {
        guard state.onboardingDone else { return }
        reminders.reschedule(ReminderPlanner.plan(state.reminder, birdName: state.birdName, doneToday: isTodayDone, at: now))
    }

    private func applyFeedbackSettings() {
        Haptics.enabled = state.hapticsOn
        Chimes.enabled = state.soundOn
    }

    // MARK: Lessons

    func startToday() {
        now = Moment(Date().addingTimeInterval(clockShift))
        switch today {
        case .lesson(let p): session = LessonSession(kind: .daily(p), steps: planner.lesson(for: p))
        case .review: startPractice(.dailyReview)
        case .done, .reviewDone: tab = .practice
        }
        warmUpMatcher()
    }

    func startPractice(_ mode: PracticeMode) {
        let steps = planner.practice(mode, state: state, at: now)
        guard !steps.isEmpty else { return }
        session = LessonSession(kind: .practice(mode), steps: steps)
        warmUpMatcher()
    }

    private func warmUpMatcher() {
        let matcher = matcher
        Task.detached(priority: .utility) { matcher.prepare() }
    }

    private func openFromReminder() {
        guard state.onboardingDone, session == nil else { return }
        refresh()
        tab = .home
        if !isTodayDone { startToday() }
    }

    func finishDaily(_ phrase: Phrase, allFirstTry: Bool) -> LessonReward? {
        // A lesson that runs past midnight counts for the day it ends.
        now = Moment(Date().addingTimeInterval(clockShift))
        var reward: LessonReward?
        update { reward = engine.completeLesson(phrase.id, allFirstTry: allFirstTry, state: &$0, at: now) }
        return reward
    }

    func finishReview() -> LessonReward? {
        var reward: LessonReward?
        update { reward = engine.completeDailyReview(state: &$0, at: now) }
        return reward
    }

    func recordPractice(_ phrase: Phrase, correct: Bool) -> Int {
        var xp = 0
        update { xp = engine.recordPractice(phrase.id, correct: correct, state: &$0, at: now) }
        return xp
    }

    // MARK: Debug

    #if DEBUG
    /// Launch arguments for screenshots and manual testing, e.g. `-demoLearned 25 -demoHour 19`.
    private func applyDemoArguments() {
        let d = UserDefaults.standard
        if let path = d.string(forKey: "demoIcon") { IconArt.export(to: path) }
        if let path = d.string(forKey: "demoStore") { StoreArt.export(folder: path) }
        if d.bool(forKey: "demoReset") { state = ProgressState(); try? file.save(state) }
        if d.object(forKey: "demoDays") != nil { clockShift = Double(d.integer(forKey: "demoDays")) * 86_400 }
        if d.object(forKey: "demoHour") != nil {
            clockShift += Double(d.integer(forKey: "demoHour") - Calendar.current.component(.hour, from: Date())) * 3600
        }
        if d.object(forKey: "demoLearned") != nil {
            var s = ProgressState()
            s.onboardingDone = true
            s.birdName = "Ada"
            s.reminder.enabled = false
            let n = d.integer(forKey: "demoLearned"), base = Date().addingTimeInterval(clockShift)
            for (i, p) in library.phrases.prefix(n).enumerated() {
                let then = Moment(base.addingTimeInterval(Double(i - n) * 86_400))
                _ = engine.completeLesson(p.id, allFirstTry: i.isMultiple(of: 2), state: &s, at: then)
            }
            s.accessory = d.string(forKey: "demoWear").flatMap(Accessory.init)
            state = s
            try? file.save(s)
        }
        switch d.string(forKey: "demoTab") {
        case "learn": tab = .learn
        case "practice": tab = .practice
        case "profile": tab = .profile
        default: break
        }
        // -demoStart today|review|speaking, from exercise -demoStep, with -demoVoice /path/to.wav as the voice.
        guard let start = d.string(forKey: "demoStart") else { return }
        Task { @MainActor in
            start == "today" ? startToday() : startPractice(start == "speaking" ? .speaking : .mixed)
            if let s = session { session = LessonSession(kind: s.kind, steps: Array(s.steps.dropFirst(min(d.integer(forKey: "demoStep"), s.steps.count - 1)))) }
        }
    }
    #endif
}
