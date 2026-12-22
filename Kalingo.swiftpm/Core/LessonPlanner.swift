import Foundation

/// Small seeded generator, so a lesson looks the same if it is reopened.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(_ text: String) { state = text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 } }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Put tiles in order to make the phrase.
struct TileTask: Hashable, Sendable {
    /// Tiles in the right order.
    let answer: [String]
    /// Text shown for free after an answer position: spaces between spelled words, "-" or "?".
    let fixedAfter: [Int: String]
    /// Everything on offer, shuffled, including extras that don't belong.
    let tiles: [String]
    let isSpelling: Bool

    func isCorrect(_ picked: [String]) -> Bool { picked == answer }
}

enum Exercise: Hashable, Sendable {
    case discover
    case listen(options: [Phrase])
    case recognize(options: [Phrase])
    case build(TileTask)
    case speak
    case recall(TileTask)

    var isGraded: Bool {
        switch self {
        case .discover, .speak: false
        default: true
        }
    }
}

struct LessonStep: Hashable, Identifiable, Sendable {
    let phrase: Phrase
    let exercise: Exercise
    let id: Int
}

enum PracticeMode: Hashable, Sendable {
    case dailyReview, mixed, listenRepeat, translate, speaking, recent, needsPractice, weekly
    case category(String)
    case single(String)
}

struct LessonPlanner: Sendable {
    let library: ContentLibrary

    /// The steps that teach one new phrase.
    func lesson(for phrase: Phrase) -> [LessonStep] {
        var rng = SeededRandom(phrase.id)
        var steps: [Exercise] = [.discover, .listen(options: options(for: phrase, &rng)), .recognize(options: options(for: phrase, &rng))]
        if phrase.words.count >= 3 { steps.append(.build(wordTiles(phrase, extras: 0, &rng))) }
        steps += [.speak, .recall(recallTask(phrase, &rng))]
        return steps.enumerated().map { LessonStep(phrase: phrase, exercise: $1, id: $0) }
    }

    func practice(_ mode: PracticeMode, state: ProgressState, at now: Moment) -> [LessonStep] {
        var rng = SeededRandom("\(mode)\(now.date.timeIntervalSince1970)")
        let phrases = Array(self.phrases(for: mode, state: state, on: now.day).prefix(GameConfig.practiceSessionSize))
        var out: [Exercise] = [], owners: [Phrase] = []
        func add(_ p: Phrase, _ e: Exercise) { owners.append(p); out.append(e) }
        for (i, p) in phrases.enumerated() {
            switch mode {
            case .listenRepeat, .speaking: add(p, .speak)
            case .translate:
                add(p, i.isMultiple(of: 2) ? .recognize(options: options(for: p, &rng)) : .recall(recallTask(p, &rng)))
            case .single:
                add(p, .listen(options: options(for: p, &rng)))
                add(p, .speak)
                add(p, .recall(recallTask(p, &rng)))
            default:
                switch i % 4 {
                case 0: add(p, .listen(options: options(for: p, &rng)))
                case 1: add(p, .recall(recallTask(p, &rng)))
                case 2: add(p, .recognize(options: options(for: p, &rng)))
                default: add(p, .speak)
                }
            }
        }
        return zip(owners, out).enumerated().map { LessonStep(phrase: $1.0, exercise: $1.1, id: $0) }
    }

    func phrases(for mode: PracticeMode, state: ProgressState, on day: Day) -> [Phrase] {
        let queue = ReviewScheduler.queue(state, library: library, on: day, limit: .max)
        switch mode {
        case .recent:
            return queue.sorted { (state.records[$0.id]!.learnedOn, $0.displayOrder) > (state.records[$1.id]!.learnedOn, $1.displayOrder) }
        case .needsPractice: return ReviewScheduler.needsPractice(state, library: library)
        case .weekly: return queue.filter { day - state.records[$0.id]!.learnedOn < 7 }
        case .category(let slug): return queue.filter { $0.categorySlug == slug }
        case .single(let id): return queue.filter { $0.id == id }
        default: return queue
        }
    }

    // MARK: Choices

    /// The phrase plus three others nobody could mistake for it, by meaning or by sound.
    func options<R: RandomNumberGenerator>(for phrase: Phrase, _ rng: inout R) -> [Phrase] {
        var picked = [phrase]
        let others = library.phrases.filter { $0.id != phrase.id }.shuffled(using: &rng)
        let near = others.filter { $0.categorySlug == phrase.categorySlug }
        for p in near + others where picked.count < 4 {
            if picked.allSatisfy({ !Self.confusable($0, p) }) { picked.append(p) }
        }
        return picked.shuffled(using: &rng)
    }

    /// Several phrases share Igbo ("Ekele") or differ by a syllable ("Isaalachi", "Saalachi").
    static func confusable(_ a: Phrase, _ b: Phrase) -> Bool {
        if IgboText.similarity(a.igbo, b.igbo) >= 0.7 || IgboText.similarity(a.english, b.english) >= 0.8 { return true }
        let x = IgboText.fold(a.igbo), y = IgboText.fold(b.igbo)
        return min(x.count, y.count) >= 4 && (x.hasPrefix(y) || y.hasPrefix(x))
    }

    // MARK: Tiles

    func recallTask<R: RandomNumberGenerator>(_ p: Phrase, _ rng: inout R) -> TileTask {
        if p.words.count <= 2 {
            let task = letterTiles(p, &rng)
            if task.answer.count <= 12 { return task }
        }
        return wordTiles(p, extras: p.words.count >= 7 ? 1 : 2, &rng)
    }

    func wordTiles<R: RandomNumberGenerator>(_ p: Phrase, extras: Int, _ rng: inout R) -> TileTask {
        let own = Set(p.words.map(IgboText.fold))
        var used = own, extra: [String] = []
        for w in library.phrases.filter({ $0.id != p.id }).flatMap(\.words).shuffled(using: &rng) where extra.count < extras {
            let f = IgboText.fold(w)
            if f.count > 1, w.last?.isLetter == true, used.insert(f).inserted { extra.append(w) }
        }
        return TileTask(answer: p.words, fixedAfter: [:], tiles: mixed(p.words, extra, &rng), isSpelling: false)
    }

    func letterTiles<R: RandomNumberGenerator>(_ p: Phrase, _ rng: inout R) -> TileTask {
        var answer: [String] = [], fixed: [Int: String] = [:]
        // Lowercase, because a capital I and a small l look the same on a tile.
        for l in IgboText.letters(p.igbo.lowercased()) {
            if l.contains(where: \.isLetter) { answer.append(l) } else if !answer.isEmpty { fixed[answer.count - 1, default: ""] += l }
        }
        let pool = ["a", "e", "i", "o", "u", "m", "n", "r", "k", "gb", "ch"].filter { !answer.contains($0) }
        let extra = Array(pool.shuffled(using: &rng).prefix(answer.count < 5 ? 3 : 1))
        return TileTask(answer: answer, fixedAfter: fixed, tiles: mixed(answer, extra, &rng), isSpelling: true)
    }

    private func mixed<R: RandomNumberGenerator>(_ answer: [String], _ extra: [String], _ rng: inout R) -> [String] {
        for _ in 0..<10 {
            let tiles = (answer + extra).shuffled(using: &rng)
            if Array(tiles.prefix(answer.count)) != answer { return tiles }
        }
        return extra + answer.reversed()
    }
}
