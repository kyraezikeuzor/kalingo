import Foundation

/// Every progression number in one place.
enum GameConfig {
    static let lessonXP = 20
    static let firstTryBonusXP = 10
    static let practiceXPPerCorrect = 2
    static let practiceXPDailyCap = 20
    static let dailyReviewXP = 10
    static let dailyReviewSize = 5
    static let practiceSessionSize = 6
    static let reviewIntervals = [1, 2, 4, 8, 16, 32]

    /// Total XP needed to reach a level: 0, 20, 60, 120, 200...
    static func xpNeeded(forLevel level: Int) -> Int { 10 * (level - 1) * level }
    static func level(forXP xp: Int) -> Int {
        var level = 1
        while xpNeeded(forLevel: level + 1) <= xp { level += 1 }
        return level
    }
}

/// What the user may open. A future subscription plugs in here.
struct AccessPolicy: Sendable {
    var newPhrasesPerDay = 1
    var canAccess: @Sendable (Phrase) -> Bool = { _ in true }
}

/// The bird grows with phrases learned, which only ever goes up.
enum BirdStage: Int, CaseIterable, Codable, Comparable, Sendable {
    case egg, hatchling, chick, fledgling, young, adult

    var phrasesNeeded: Int {
        switch self {
        case .egg: 0
        case .hatchling: 1
        case .chick: 3
        case .fledgling: 7
        case .young: 14
        case .adult: 50
        }
    }
    var name: String {
        switch self {
        case .egg: "Egg"
        case .hatchling: "Hatchling"
        case .chick: "Chick"
        case .fledgling: "Fledgling"
        case .young: "Young weaver"
        case .adult: "Grown weaver"
        }
    }
    static func at(phrases n: Int) -> BirdStage { allCases.last { $0.phrasesNeeded <= n } ?? .egg }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Things that happen to the bird and its home as phrases add up.
enum Milestone: Int, CaseIterable, Sendable {
    case hatch = 1, feathers = 3, nestBegins = 7, firstFlight = 14, nestDone = 25, plumage = 50, newHome = 83

    func message(_ bird: String) -> String {
        switch self {
        case .hatch: "\(bird) hatched!"
        case .feathers: "\(bird) grew first feathers"
        case .nestBegins: "\(bird) started weaving a nest"
        case .firstFlight: "\(bird) learned to fly"
        case .nestDone: "\(bird) finished the nest"
        case .plumage: "\(bird) has grown-up feathers"
        case .newHome: "\(bird) found a golden grove"
        }
    }
    var upcoming: String {
        switch self {
        case .hatch: "Hatches"
        case .feathers: "First feathers"
        case .nestBegins: "Starts a nest"
        case .firstFlight: "First flight"
        case .nestDone: "Nest finished"
        case .plumage: "Grown-up feathers"
        case .newHome: "Golden grove"
        }
    }
    static func next(after n: Int) -> Milestone? { allCases.first { $0.rawValue > n } }
    static func reached(from a: Int, to b: Int) -> Milestone? { allCases.last { $0.rawValue > a && $0.rawValue <= b } }

    /// 0...1 how much of the nest is woven.
    static func nestProgress(phrases n: Int) -> Double {
        n < nestBegins.rawValue ? 0 : min(1, Double(n - nestBegins.rawValue + 1) / Double(nestDone.rawValue - nestBegins.rawValue + 1))
    }
}

enum Accessory: String, CaseIterable, Codable, Identifiable, Sendable {
    case flower, beads, scarf, sunHat
    var id: String { rawValue }
    var name: String {
        switch self {
        case .flower: "Hibiscus"
        case .beads: "Coral beads"
        case .scarf: "Woven scarf"
        case .sunHat: "Sun hat"
        }
    }
    var phrasesNeeded: Int {
        switch self {
        case .flower: 5
        case .beads: 10
        case .scarf: 20
        case .sunHat: 35
        }
    }
}

enum Achievement: String, CaseIterable, Codable, Identifiable, Sendable {
    case firstWords, threeDays, oneWeek, ten, twentyFive, fifty, firstCategory, allPhrases
    var id: String { rawValue }
    var title: String {
        switch self {
        case .firstWords: "First Words"
        case .threeDays: "Three Days Together"
        case .oneWeek: "One Week Together"
        case .ten: "10 Phrases Learned"
        case .twentyFive: "25 Phrases Learned"
        case .fifty: "50 Phrases Learned"
        case .firstCategory: "First Category Completed"
        case .allPhrases: "All Phrases Learned"
        }
    }
    func isEarned(learned: Set<String>, bestStreak: Int, library: ContentLibrary) -> Bool {
        switch self {
        case .firstWords: learned.count >= 1
        case .threeDays: bestStreak >= 3
        case .oneWeek: bestStreak >= 7
        case .ten: learned.count >= 10
        case .twentyFive: learned.count >= 25
        case .fifty: learned.count >= 50
        case .firstCategory: library.categories.contains { $0.phrases.allSatisfy { learned.contains($0.id) } }
        case .allPhrases: !library.phrases.isEmpty && library.phrases.allSatisfy { learned.contains($0.id) }
        }
    }
}
