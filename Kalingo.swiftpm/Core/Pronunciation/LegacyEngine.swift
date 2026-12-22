import AVFoundation

/// The app's original comparison, kept as a fallback and as the benchmark baseline.
/// It hears loudness and pitch but not vowels or consonants, so it may only say "unsure".
struct LegacyEngine: PronunciationEngine {
    let library: ContentLibrary
    let locate: @Sendable (String) -> URL?

    func evaluate(recording: URL, target: Phrase) throws -> PronunciationReport {
        if case .failure(let e) = AudioFeatures.findSpeech(try AudioFeatures.load(recording)) {
            return PronunciationReport(verdict: .unusable(e.problem))
        }
        return PronunciationReport(verdict: .unsure)
    }

    /// The caps and boosts the old screen applied on top of the score.
    static func adjusted(_ s: PronunciationScore, target: Phrase, user: URL) -> Int {
        var overall = s.overall
        if s.margin < 0.04 || s.targetDistance >= s.bestImpostorDistance { overall = min(overall, 35) }
        if target.wordTimestamps.count <= 2 {
            if s.timing >= 65 { overall = max(overall, 60) }
            if s.margin > 0.03 { overall = max(overall, 70) }
            overall = min(overall, 90)
        }
        return overall
    }
}
