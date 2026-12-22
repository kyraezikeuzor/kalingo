import SwiftUI

/// Runs a list of exercises. A missed one comes back once at the end.
@MainActor
final class LessonRunner: ObservableObject {
    enum Verdict: Equatable { case right, wrong }

    @Published private(set) var steps: [LessonStep]
    @Published private(set) var index = 0
    @Published var verdict: Verdict?
    /// Set by the current exercise when its main button may be pressed.
    @Published var ready = false
    @Published private(set) var missed: Set<Int> = []
    @Published private(set) var finished = false
    private let originalCount: Int
    private var graded = 0

    init(_ steps: [LessonStep]) { self.steps = steps; originalCount = steps.count }

    var step: LessonStep { steps[index] }
    var isRepeat: Bool { index >= originalCount }
    /// Never moves backwards, even when a missed exercise is added to the end.
    @Published private(set) var progress = 0.0
    var allFirstTry: Bool { missed.isEmpty }
    var gradedCount: Int { graded }
    var rightFirstTime: Int { graded - missed.count }

    /// Returns true if this was the learner's first answer to this exercise.
    @discardableResult
    func answer(_ correct: Bool) -> Bool {
        guard verdict == nil else { return false }
        verdict = correct ? .right : .wrong
        if !isRepeat { graded += 1 }
        if !correct, !isRepeat {
            missed.insert(step.id)
            steps.append(step)
        }
        return !isRepeat
    }

    func advance() {
        verdict = nil
        ready = false
        if index + 1 < steps.count { index += 1 } else { finished = true }
        progress = finished ? 1 : max(progress, Double(index) / Double(steps.count))
    }
}

struct LessonView: View {
    let session: LessonSession
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @StateObject private var runner: LessonRunner
    @State private var leaving = false
    @State private var reward: LessonReward?
    @State private var practiceXP = 0

    init(session: LessonSession) {
        self.session = session
        _runner = StateObject(wrappedValue: LessonRunner(session.steps))
    }

    private var isDaily: Bool { if case .daily = session.kind { return true } else { return false } }

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if runner.finished {
                if case .daily(let phrase) = session.kind, let reward {
                    CelebrationView(phrase: phrase, reward: reward, close: close)
                } else {
                    PracticeDoneView(right: runner.rightFirstTime, total: runner.gradedCount, xp: practiceXP + (reward?.xp ?? 0), close: close)
                }
            } else {
                VStack(spacing: 0) {
                    topBar
                    ExerciseView(step: runner.step, isRepeat: runner.isRepeat, answered: answered, next: advance)
                        .id(runner.index)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }
                .environmentObject(runner)
            }
        }
        .confirmationDialog("Leave for now?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave lesson", role: .destructive) { close() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text(isDaily ? "This phrase will be waiting when you come back." : "What you've practiced so far is saved.")
        }
    }

    private var topBar: some View {
        HStack(spacing: Theme.Space.m) {
            Button { runner.index == 0 ? close() : (leaving = true) } label: { IconView(.close, size: 24, color: Theme.inkSoft).frame(width: 44, height: 44) }
                .accessibilityLabel("Close lesson")
            ProgressTrack(value: runner.progress).accessibilityLabel("Lesson progress")
        }
        .padding(.horizontal, Theme.Space.m).padding(.top, 4)
        .frame(maxWidth: Theme.maxWidth)
    }

    private func answered(_ correct: Bool) {
        let first = runner.answer(correct)
        if first, !isDaily { practiceXP += app.recordPractice(runner.step.phrase, correct: correct) }
        Chimes.shared.play(correct ? .correct : .tryAgain)
        correct ? Haptics.success() : Haptics.bump()
        UIAccessibility.post(notification: .announcement, argument: correct ? "Correct" : "Not quite")
    }

    private func advance() {
        player.stop()
        withAnimation(Theme.Motion.settle) { runner.advance() }
        guard runner.finished else { return }
        switch session.kind {
        case .daily(let p): reward = app.finishDaily(p, allFirstTry: runner.allFirstTry)
        case .practice(.dailyReview): reward = app.finishReview()
        case .practice: break
        }
        if reward?.hatched != true { Chimes.shared.play(.celebrate) }
    }

    private func close() {
        player.stop()
        app.session = nil
        if isDaily, runner.finished { app.tab = .home }
    }
}

// MARK: - Shared frame for exercises

/// Prompt at the top, the exercise in the middle, one main button at the bottom.
struct ExerciseFrame<Content: View, Footer: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: Theme.Space.l) {
                    Text(title).font(.heading).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                    content
                }
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.l)
                .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
            }
            footer
        }
    }
}

struct ExerciseView: View {
    let step: LessonStep
    let isRepeat: Bool
    let answered: (Bool) -> Void
    let next: () -> Void

    var body: some View {
        switch step.exercise {
        case .discover: DiscoverStep(phrase: step.phrase, next: next)
        case .listen(let options): ChoiceStep(phrase: step.phrase, options: options, hearing: true, answered: answered, next: next)
        case .recognize(let options): ChoiceStep(phrase: step.phrase, options: options, hearing: false, answered: answered, next: next)
        case .build(let task): TileStep(phrase: step.phrase, task: task, fromMemory: false, answered: answered, next: next)
        case .recall(let task): TileStep(phrase: step.phrase, task: task, fromMemory: true, answered: answered, next: next)
        case .speak: SpeakStep(phrase: step.phrase, answered: answered, next: next)
        }
    }
}

/// Check, then the result and Continue.
struct AnswerFooter: View {
    let phrase: Phrase
    let check: () -> Void
    let next: () -> Void
    @EnvironmentObject private var runner: LessonRunner

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if let verdict = runner.verdict {
                let right = verdict == .right
                HStack(alignment: .top, spacing: 12) {
                    IconView(right ? .check : .hint, size: 26, color: right ? Theme.leafText : Theme.mangoText)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(right ? ["That's it!", "Lovely!", "You've got it!"][runner.index % 3] : "Almost. Here it is:").font(.subheading).foregroundStyle(right ? Theme.leafText : Theme.mangoText)
                        if !right {
                            Text(phrase.igbo).font(.subheading).foregroundStyle(Theme.ink)
                            Text(phrase.english).font(.small).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                Button("Continue", action: next).buttonStyle(ChunkyButtonStyle(swatch: right ? Theme.leaf : Theme.mango))
            } else {
                Button("Check", action: check).buttonStyle(ChunkyButtonStyle()).disabled(!runner.ready)
            }
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m)
        .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
        .background((runner.verdict == nil ? Color.clear : Theme.panel).ignoresSafeArea())
        .animation(Theme.Motion.settle, value: runner.verdict)
    }
}

// MARK: - Discover

struct DiscoverStep: View {
    let phrase: Phrase
    let next: () -> Void
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer

    var body: some View {
        ExerciseFrame(title: "Today's phrase") {
            VStack(spacing: Theme.Space.l) {
                BirdView(stage: app.state.stage, mood: player.isPlaying(phrase) ? .talking : .idle, accessory: app.state.accessory).frame(height: 170)
                VStack(spacing: 10) {
                    PhraseText(phrase: phrase, time: player.isPlaying(phrase) ? player.time : nil)
                    Text(phrase.english).font(.heading).fontWeight(.medium).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                }
                ProgressTrack(value: player.isPlaying(phrase) ? player.progress : 0, tint: Theme.sun.face, height: 8).frame(width: 150).accessibilityHidden(true)
                HStack(spacing: Theme.Space.l) {
                    CircleButton(icon: .speaker, label: "Play", swatch: Theme.sun, size: 84) { player.play(phrase) }
                    CircleButton(icon: .slow, label: "Play slowly", swatch: Theme.sky, size: 62) { player.play(phrase, slow: true) }
                }
                if let note = phrase.pronunciationNote { Text(note).font(.small).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center) }
                if let context = phrase.culturalContext { Text(context).font(.small).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center) }
            }
        } footer: {
            Button("Continue", action: next).buttonStyle(ChunkyButtonStyle())
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(maxWidth: Theme.maxWidth)
        }
        .task {
            guard app.state.autoplay else { return }
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !Task.isCancelled { player.play(phrase) }
        }
    }
}

/// The Igbo phrase, lighting up word by word only when its timings can be trusted.
struct PhraseText: View {
    let phrase: Phrase
    var time: TimeInterval?
    var body: some View {
        if phrase.timestampsReliable, let time {
            let active = phrase.wordTimestamps.firstIndex { time >= $0.start && time < $0.end }
            FlowLayout(spacing: 8) {
                ForEach(Array(phrase.words.enumerated()), id: \.offset) { i, w in
                    Text(w).font(.hero).foregroundStyle(i == active ? Theme.mangoText : Theme.ink)
                }
            }
        } else {
            Text(phrase.igbo).font(.hero).foregroundStyle(Theme.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Multiple choice

struct ChoiceStep: View {
    let phrase: Phrase
    let options: [Phrase]
    /// True: hear Igbo, pick English. False: read English, pick Igbo.
    let hearing: Bool
    let answered: (Bool) -> Void
    let next: () -> Void
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @EnvironmentObject private var runner: LessonRunner
    @State private var picked: String?

    var body: some View {
        ExerciseFrame(title: hearing ? "What does this mean?" : "How do you say this?") {
            if hearing {
                HStack(spacing: Theme.Space.l) {
                    CircleButton(icon: .speaker, label: "Play the phrase", swatch: Theme.sun, size: 96) { player.play(phrase) }
                    CircleButton(icon: .slow, label: "Play slowly", swatch: Theme.sky, size: 62) { player.play(phrase, slow: true) }
                }.padding(.vertical, Theme.Space.s)
            } else {
                HStack(alignment: .bottom, spacing: 4) {
                    BirdView(stage: app.state.stage, mood: runner.verdict == .right ? .happy : runner.verdict == .wrong ? .encouraging : .idle, accessory: app.state.accessory).frame(width: 110, height: 121)
                    Text(phrase.english).font(.heading).foregroundStyle(Theme.ink)
                        .padding(.horizontal, 18).padding(.vertical, 16)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.panel))
                        .padding(.bottom, 30)
                    Spacer(minLength: 0)
                }
            }
            VStack(spacing: 12) {
                ForEach(options) { o in
                    Button {
                        guard runner.verdict == nil else { return }
                        picked = o.id
                        runner.ready = true
                    } label: {
                        HStack {
                            Text(hearing ? o.english : o.igbo).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if runner.verdict != nil, o.id == phrase.id { IconView(.check, size: 20, color: Theme.leaf.text) }
                        }
                    }
                    .buttonStyle(ChunkyButtonStyle(swatch: swatch(o), depth: 4))
                    .accessibilityAddTraits(picked == o.id ? .isSelected : [])
                }
            }
        } footer: {
            AnswerFooter(phrase: phrase, check: { answered(picked == phrase.id); if !hearing { player.play(phrase) } }, next: next)
        }
        .task {
            guard hearing else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { player.play(phrase) }
        }
    }

    private func swatch(_ o: Phrase) -> Swatch {
        if runner.verdict != nil {
            if o.id == phrase.id { return Theme.leaf }
            if o.id == picked { return Theme.mango }
            return Theme.quiet
        }
        return picked == o.id ? Theme.sun : Theme.quiet
    }
}

// MARK: - Tiles

struct TileStep: View {
    let phrase: Phrase
    let task: TileTask
    let fromMemory: Bool
    let answered: (Bool) -> Void
    let next: () -> Void
    @EnvironmentObject private var player: SpeechPlayer
    @EnvironmentObject private var runner: LessonRunner
    @State private var placed: [Int] = []
    @State private var hints = 0
    @Namespace private var space

    private var title: String { fromMemory ? (task.isSpelling ? "From memory: spell it" : "From memory: build it") : "Put it together" }

    var body: some View {
        ExerciseFrame(title: title) {
            HStack {
                Text(phrase.english).font(.heading).fontWeight(.medium).foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 0)
                if !fromMemory { CircleButton(icon: .speaker, label: "Play the phrase", swatch: Theme.sun, size: 54) { player.play(phrase) } }
            }
            answerArea
            FlowLayout(spacing: 10) {
                ForEach(task.tiles.indices, id: \.self) { i in
                    ZStack {
                        tile(task.tiles[i]).opacity(0)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.sunken))
                        if !placed.contains(i) {
                            Button { place(i) } label: { tile(task.tiles[i]) }
                                .buttonStyle(.plain).matchedGeometryEffect(id: i, in: space)
                        }
                    }
                }
            }
            .padding(.top, Theme.Space.s)
            if fromMemory, runner.verdict == nil {
                Button(action: hint) {
                    HStack(spacing: 8) { IconView(.hint, size: 20, color: Theme.mangoText); Text(hints == 0 ? "Give me a hint" : "Another hint") }
                        .font(.subheading).foregroundStyle(Theme.mangoText).frame(minHeight: 44)
                }
            }
        } footer: {
            AnswerFooter(phrase: phrase, check: {
                answered(task.isCorrect(placed.map { task.tiles[$0] }))
                player.play(phrase)
            }, next: next)
        }
    }

    private var answerArea: some View {
        FlowLayout(spacing: task.isSpelling ? 5 : 10) {
            ForEach(Array(placed.enumerated()), id: \.element) { spot, i in
                HStack(spacing: 0) {
                    Button { remove(i) } label: { tile(task.tiles[i]) }
                        .buttonStyle(.plain).matchedGeometryEffect(id: i, in: space)
                        .accessibilityHint("Removes this tile")
                    if let gap = task.fixedAfter[spot] {
                        Text(gap).font(.heading).foregroundStyle(Theme.ink).frame(minWidth: 14)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: task.isSpelling && task.answer.count > 6 ? 108 : 70, alignment: .top)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6])))
    }

    private func tile(_ text: String) -> some View {
        Text(text).font(.heading).foregroundStyle(Theme.ink)
            .padding(.horizontal, task.isSpelling ? 13 : 16).padding(.vertical, 10)
            .frame(minWidth: 44, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.line, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.line).offset(y: 4))
            .padding(.bottom, 4)
    }

    private func place(_ i: Int) {
        guard runner.verdict == nil, placed.count < task.answer.count else { return }
        Haptics.tap()
        withAnimation(Theme.Motion.settle) { placed.append(i) }
        runner.ready = placed.count == task.answer.count
    }

    private func remove(_ i: Int) {
        guard runner.verdict == nil else { return }
        Haptics.tap()
        withAnimation(Theme.Motion.settle) { placed.removeAll { $0 == i } }
        runner.ready = false
    }

    /// Keeps the part that is right so far and adds the next correct tile.
    private func hint() {
        hints += 1
        var good = 0
        while good < placed.count, task.tiles[placed[good]] == task.answer[good] { good += 1 }
        var keep = Array(placed.prefix(good))
        if good < task.answer.count, let i = task.tiles.indices.first(where: { !keep.contains($0) && task.tiles[$0] == task.answer[good] }) { keep.append(i) }
        withAnimation(Theme.Motion.settle) { placed = keep }
        runner.ready = placed.count == task.answer.count
        Haptics.bump()
    }
}
