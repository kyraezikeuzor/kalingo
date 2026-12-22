import Foundation

enum LearningReason: String, CaseIterable, Codable, Sendable {
    case family = "Talk to my family"
    case culture = "Connect with my culture"
    case trip = "Prepare for a trip home"
    case children = "Learn with my children"
    case fun = "Just for fun"
}

enum IgboExperience: String, CaseIterable, Codable, Sendable {
    case new = "I'm completely new"
    case words = "I know a few words"
    case understands = "I understand more than I speak"
    case conversational = "I can have simple conversations"
}

struct PhraseRecord: Codable, Equatable, Sendable {
    var learnedOn: Day
    var box = 0
    var due: Day
    var misses = 0
    var lastPracticed: Day
}

struct Completion: Codable, Equatable, Sendable {
    var day: Day
    var date: Date
    var zoneOffset: Int
}

struct ReminderSettings: Codable, Equatable, Sendable {
    var enabled = true
    var hour = 18
    var minute = 0
    /// Calendar weekdays, 1 = Sunday.
    var days: Set<Int> = Set(1...7)
}

/// Everything the app remembers. Saved as one JSON file on the device.
struct ProgressState: Codable, Equatable, Sendable {
    var schemaVersion = 1

    var onboardingStep = 0
    var onboardingDone = false
    var reason: LearningReason?
    var experience: IgboExperience?
    var origin = ""
    var birdName = ""

    var xp = 0
    var records: [String: PhraseRecord] = [:]
    var activeDays: Set<Day> = []
    var lastCompletion: Completion?
    var streak = 0
    var bestStreak = 0
    var assignedPhraseID: String?
    var practiceXPDay: Day?
    var practiceXPToday = 0
    var achievements: [Achievement: Day] = [:]
    var accessory: Accessory?

    var reminder = ReminderSettings()
    var soundOn = true
    var hapticsOn = true
    var autoplay = true
    var calmMotion = false

    var learnedIDs: Set<String> { Set(records.keys) }
    var level: Int { GameConfig.level(forXP: xp) }
    var stage: BirdStage { .at(phrases: records.count) }
    var displayName: String { birdName.isEmpty ? "Your bird" : birdName }

    init() {}

    /// Missing fields fall back to defaults, so adding one later never loses saved progress.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) throws -> T {
            try c.decodeIfPresent(T.self, forKey: key) ?? fallback
        }
        schemaVersion = try read(.schemaVersion, 1)
        onboardingStep = try read(.onboardingStep, 0)
        onboardingDone = try read(.onboardingDone, false)
        reason = try c.decodeIfPresent(LearningReason.self, forKey: .reason)
        experience = try c.decodeIfPresent(IgboExperience.self, forKey: .experience)
        origin = try read(.origin, "")
        birdName = try read(.birdName, "")
        xp = try read(.xp, 0)
        records = try read(.records, [:])
        activeDays = try read(.activeDays, [])
        lastCompletion = try c.decodeIfPresent(Completion.self, forKey: .lastCompletion)
        streak = try read(.streak, 0)
        bestStreak = try read(.bestStreak, 0)
        assignedPhraseID = try c.decodeIfPresent(String.self, forKey: .assignedPhraseID)
        practiceXPDay = try c.decodeIfPresent(Day.self, forKey: .practiceXPDay)
        practiceXPToday = try read(.practiceXPToday, 0)
        achievements = try read(.achievements, [:])
        accessory = try c.decodeIfPresent(Accessory.self, forKey: .accessory)
        reminder = try read(.reminder, ReminderSettings())
        soundOn = try read(.soundOn, true)
        hapticsOn = try read(.hapticsOn, true)
        autoplay = try read(.autoplay, true)
        calmMotion = try read(.calmMotion, false)
    }
}

/// Reads and writes ProgressState. Keeps the previous save as a backup in case one is damaged.
struct ProgressFile: Sendable {
    let url: URL
    private var backup: URL { url.appendingPathExtension("backup") }

    static var standard: ProgressFile {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ProgressFile(url: dir.appendingPathComponent("kalingo-progress.json"))
    }

    func load() -> ProgressState {
        for file in [url, backup] {
            if let data = try? Data(contentsOf: file), let state = try? JSONDecoder().decode(ProgressState.self, from: data) {
                return state
            }
        }
        return ProgressState()
    }

    func save(_ state: ProgressState) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let old = try? Data(contentsOf: url), (try? JSONDecoder().decode(ProgressState.self, from: old)) != nil {
            try? old.write(to: backup, options: .atomic)
        }
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }
}
