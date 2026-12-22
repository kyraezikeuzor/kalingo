import Foundation

/// What we can honestly say about a recording. There is no score: similarity to one
/// recording is not proof of good pronunciation, so the app never shows a number.
enum PronunciationVerdict: Equatable, Sendable {
    /// Nothing usable was recorded.
    case unusable(RecordingProblem)
    /// Closer to this phrase's recording than to any other phrase in the app.
    case matches
    /// Usable, but no clear match. This is NOT evidence of a mistake: in the benchmark most
    /// correct phrases from unfamiliar voices land here. The app must never call it wrong.
    case unsure
}

enum RecordingProblem: Equatable, Sendable { case silent, tooShort, tooNoisy }

struct PronunciationReport: Sendable {
    var verdict: PronunciationVerdict
    /// Speaking time compared with the recording. 1 = same pace, 2 = twice as long.
    var pace: Double?
    /// Pitch over time in semitones around each speaker's own middle, 0...1 along the phrase.
    /// Shown side by side for the learner to compare. Never graded.
    var yourMelody: [MelodyPoint] = []
    var referenceMelody: [MelodyPoint] = []
}

struct MelodyPoint: Hashable, Sendable {
    let position: Double
    let semitones: Double
}

/// One way of judging a recording. Acoustic matching today; a Core ML model could be another.
protocol PronunciationEngine: Sendable {
    func evaluate(recording: URL, target: Phrase) throws -> PronunciationReport
}

/// Tries engines in order, so the app keeps working when one is missing or fails.
actor PronunciationService {
    private let engines: [any PronunciationEngine]
    init(engines: [any PronunciationEngine]) { self.engines = engines }

    func evaluate(recording: URL, target: Phrase) -> PronunciationReport {
        for engine in engines {
            if let report = try? engine.evaluate(recording: recording, target: target) { return report }
        }
        return PronunciationReport(verdict: .unsure)
    }
}
