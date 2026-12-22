import Foundation

/// Asks one narrow question the app can answer offline: of all the phrases it knows, is this
/// recording closest to the one being practiced? See docs/pronunciation.md for how well that works.
final class AcousticMatcher: PronunciationEngine, @unchecked Sendable {
    struct Tuning: Sendable {
        /// How far ahead of the best other phrase the target must be, in spreads of the group.
        var matchLead: Float = 0
        var warps: [Float] = [0.84, 0.92, 1, 1.09, 1.19]
    }

    private struct Reference { let phrase: Phrase; let features: AudioFeatures.Matrix; let seconds: Double }

    private let phrases: [Phrase]
    private let locate: @Sendable (String) -> URL?
    private let tuning: Tuning
    private let lock = NSLock()
    private var cached: [Reference]?

    init(phrases: [Phrase], tuning: Tuning = Tuning(), locate: @escaping @Sendable (String) -> URL?) {
        self.phrases = phrases
        self.tuning = tuning
        self.locate = locate
    }

    /// Reads every reference once. Call off the main thread, ahead of the first recording.
    func prepare() { _ = references() }

    private func references() -> [Reference] {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let phrases = phrases, locate = locate
        let found = Slots<Reference>(phrases.count)
        DispatchQueue.concurrentPerform(iterations: phrases.count) { i in
            guard let url = locate(phrases[i].storageKey), let x = try? AudioFeatures.load(url),
                  case .success(let s) = AudioFeatures.findSpeech(x) else { return }
            found[i] = Reference(phrase: phrases[i], features: AudioFeatures.mfcc(s.samples), seconds: s.seconds)
        }
        let all = found.values
        cached = all
        return all
    }

    /// Lead of the target over the best rival, in group spreads. Positive means the target is closest.
    struct Evidence: Sendable { let lead: Float; let rank: Int }

    enum MatchError: Error { case missingReference }

    func evidence(speech: [Float], target: Phrase) throws -> Evidence {
        let refs = references()
        guard refs.count > 3, refs.contains(where: { $0.phrase.id == target.id }) else { throw MatchError.missingReference }
        // The warp is picked by the best fit to any phrase, so it can't favour the target.
        let warped = tuning.warps.map { AudioFeatures.mfcc(speech, warp: $0) }
        let grid = Slots<[Float]>(warped.count * refs.count)
        DispatchQueue.concurrentPerform(iterations: warped.count * refs.count) { n in
            grid[n] = [AudioFeatures.distance(warped[n / refs.count], refs[n % refs.count].features)]
        }
        let flat = grid.values.flatMap { $0 }
        let rows = stride(from: 0, to: flat.count, by: refs.count).map { Array(flat[$0..<$0 + refs.count]) }
        guard let row = rows.min(by: { $0.min()! < $1.min()! }) else { throw MatchError.missingReference }

        // Phrases that sound nearly the same as the target count as the target, not as rivals.
        var own = Float.infinity, rivals: [Float] = []
        for (r, d) in zip(refs, row) {
            if r.phrase.id == target.id || LessonPlanner.confusable(r.phrase, target) { own = min(own, d) } else { rivals.append(d) }
        }
        let mean = rivals.reduce(0, +) / Float(rivals.count)
        let spread = max(sqrt(rivals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(rivals.count)), 1e-4)
        return Evidence(lead: (rivals.min()! - own) / spread, rank: rivals.filter { $0 < own }.count)
    }

    func evaluate(recording: URL, target: Phrase) throws -> PronunciationReport {
        let speech: AudioFeatures.Speech
        switch AudioFeatures.findSpeech(try AudioFeatures.load(recording)) {
        case .failure(let e): return PronunciationReport(verdict: .unusable(e.problem))
        case .success(let s): speech = s
        }
        let e = try evidence(speech: speech.samples, target: target)
        var report = PronunciationReport(verdict: e.lead >= tuning.matchLead ? .matches : .unsure)
        report.yourMelody = AudioFeatures.melody(speech.samples)
        if let url = locate(target.storageKey), case .success(let r) = AudioFeatures.findSpeech(try AudioFeatures.load(url)) {
            report.referenceMelody = AudioFeatures.melody(r.samples)
            report.pace = speech.seconds / r.seconds
        }
        return report
    }
}

/// Fixed slots written from parallel loops, each index by one thread only.
private final class Slots<T>: @unchecked Sendable {
    private let storage: UnsafeMutableBufferPointer<T?>
    init(_ n: Int) { storage = .allocate(capacity: n); storage.initialize(repeating: nil) }
    deinit { storage.deinitialize(); storage.deallocate() }
    subscript(i: Int) -> T? { get { storage[i] } set { storage[i] = newValue } }
    var values: [T] { storage.compactMap { $0 } }
}
