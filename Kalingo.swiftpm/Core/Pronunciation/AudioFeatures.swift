import Accelerate
import AVFoundation

/// Turns audio into numbers that can be compared. All offline, no learned weights.
enum AudioFeatures {
    static let sampleRate = 16_000.0
    static let hop = 160          // 10 ms
    private static let frame = 400 // 25 ms
    private static let fftSize = 512
    private static let bands = 26
    static let coefficients = 12

    enum LoadError: Error { case unreadable }

    /// Decodes any audio file to 16 kHz mono.
    static func load(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard file.length > 0 else { return [] }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false),
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              let converter = AVAudioConverter(from: file.processingFormat, to: format) else { throw LoadError.unreadable }
        try file.read(into: input)
        let capacity = AVAudioFrameCount(Double(input.frameLength) * sampleRate / file.processingFormat.sampleRate) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { throw LoadError.unreadable }
        nonisolated(unsafe) var fed = false
        nonisolated(unsafe) let source = input
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            status.pointee = fed ? .endOfStream : .haveData
            defer { fed = true }
            return fed ? nil : source
        }
        guard failure == nil, let data = output.floatChannelData else { throw LoadError.unreadable }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(output.frameLength)))
    }

    struct Speech {
        var samples: [Float]
        var seconds: Double
    }

    /// Finds the spoken part, or says why the recording can't be used.
    static func findSpeech(_ x: [Float]) -> Result<Speech, ProblemError> {
        let levels = loudness(x)
        guard levels.count > 10 else { return .failure(.init(problem: .tooShort)) }
        let sorted = levels.sorted()
        let floor = sorted[sorted.count / 10], peak = sorted[sorted.count * 97 / 100]
        if peak < -48 { return .failure(.init(problem: .silent)) }
        // Speech rises and falls. A steady hum or hiss does not.
        if peak - floor < 9 { return .failure(.init(problem: .tooNoisy)) }
        let gate = max(floor + 6, peak - 32)
        let active = levels.indices.filter { levels[$0] > gate }
        guard active.count >= 12, let first = active.first, let last = active.last else { return .failure(.init(problem: .tooShort)) }
        let start = max(0, first - 3) * hop, end = min(x.count, (last + 4) * hop + frame)
        return .success(Speech(samples: Array(x[start..<end]), seconds: Double(end - start) / sampleRate))
    }

    struct ProblemError: Error { let problem: RecordingProblem }

    /// Level of each 10 ms step in dBFS.
    static func loudness(_ x: [Float]) -> [Float] {
        guard x.count >= frame else { return [] }
        return x.withUnsafeBufferPointer { p in
            stride(from: 0, through: x.count - frame, by: hop).map { i in
                var rms: Float = 0
                vDSP_rmsqv(p.baseAddress! + i, 1, &rms, vDSP_Length(frame))
                return 20 * log10(max(rms, 1e-7))
            }
        }
    }

    // MARK: Timbre (MFCC)

    /// Flat frame-major matrix of cepstral features, normalised per recording so that the
    /// microphone and the overall voice matter less than the sequence of sounds.
    struct Matrix: Sendable {
        var values: [Float]
        let width: Int
        var count: Int { values.count / width }
    }

    /// `warp` stretches the frequency axis, to compare children and adults more fairly.
    static func mfcc(_ x: [Float], warp: Float = 1) -> Matrix {
        guard x.count > frame, let fft = vDSP.FFT(log2n: 9, radix: .radix2, ofType: DSPSplitComplex.self) else {
            return Matrix(values: [], width: coefficients * 2)
        }
        var emphasized = x
        for i in stride(from: x.count - 1, to: 0, by: -1) { emphasized[i] = x[i] - 0.97 * x[i - 1] }
        let window = vDSP.window(ofType: Float.self, usingSequence: .hamming, count: frame, isHalfWindow: false)
        let filters = melFilters(warp: warp)
        var rows: [[Float]] = []
        var real = [Float](repeating: 0, count: fftSize / 2), imag = real, power = real
        for start in stride(from: 0, through: x.count - frame, by: hop) {
            var buffer = vDSP.multiply(emphasized[start..<start + frame], window) + [Float](repeating: 0, count: fftSize - frame)
            real.withUnsafeMutableBufferPointer { r in
                imag.withUnsafeMutableBufferPointer { i in
                    var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                    buffer.withUnsafeMutableBytes {
                        vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(fftSize / 2))
                    }
                    fft.forward(input: split, output: &split)
                    vDSP.squareMagnitudes(split, result: &power)
                }
            }
            let mel = filters.map { f in log(max(vDSP.dot(power[f.range], f.weights), 1e-6)) }
            rows.append(cosines.map { vDSP.dot(mel, $0) })
        }
        return normalized(rows)
    }

    private static let cosines: [[Float]] = (1...coefficients).map { k in
        (0..<bands).map { cos(Float.pi * Float(k) * (Float($0) + 0.5) / Float(bands)) }
    }

    private struct Filter { let range: Range<Int>; let weights: [Float] }

    private static func melFilters(warp: Float) -> [Filter] {
        func mel(_ f: Float) -> Float { 2595 * log10(1 + f / 700) }
        func hz(_ m: Float) -> Float { 700 * (pow(10, m / 2595) - 1) }
        let low = mel(120), high = mel(6200)
        let edges = (0..<bands + 2).map { i -> Float in
            min(hz(low + (high - low) * Float(i) / Float(bands + 1)) * warp, 7900) * Float(fftSize) / Float(sampleRate)
        }
        return (0..<bands).map { b in
            let (l, c, r) = (edges[b], edges[b + 1], edges[b + 2])
            let lo = max(1, Int(l.rounded(.up))), hi = min(fftSize / 2 - 1, max(Int(r), lo))
            let w = (lo...hi).map { k -> Float in max(0, min((Float(k) - l) / max(c - l, 0.01), (r - Float(k)) / max(r - c, 0.01))) }
            return Filter(range: lo..<hi + 1, weights: w)
        }
    }

    /// Zero mean, unit spread per coefficient, with slopes appended.
    private static func normalized(_ rows: [[Float]]) -> Matrix {
        let n = rows.count, k = coefficients
        var out = [Float](repeating: 0, count: n * k * 2)
        for c in 0..<k {
            let column = rows.map { $0[c] }
            let mean = vDSP.mean(column)
            let spread = max(sqrt(vDSP.meanSquare(vDSP.add(-mean, column))), 1e-3)
            for i in 0..<n { out[i * k * 2 + c] = (column[i] - mean) / spread }
            for i in 0..<n {
                let a = max(0, i - 2), b = min(n - 1, i + 2)
                out[i * k * 2 + k + c] = (column[b] - column[a]) / spread * 0.6
            }
        }
        return Matrix(values: out, width: k * 2)
    }

    // MARK: Alignment

    /// Dynamic time warping: average distance along the best alignment of two recordings.
    static func distance(_ a: Matrix, _ b: Matrix) -> Float {
        let n = a.count, m = b.count, w = vDSP_Length(a.width)
        guard n > 1, m > 1 else { return .infinity }
        var previous = [Float](repeating: .infinity, count: m + 1), current = previous
        previous[0] = 0
        a.values.withUnsafeBufferPointer { pa in
            b.values.withUnsafeBufferPointer { pb in
                for i in 1...n {
                    current[0] = .infinity
                    let row = pa.baseAddress! + (i - 1) * a.width
                    for j in 1...m {
                        var d: Float = 0
                        vDSP_distancesq(row, 1, pb.baseAddress! + (j - 1) * b.width, 1, &d, w)
                        d = d.squareRoot()
                        // A diagonal step covers both recordings, so it costs double.
                        current[j] = min(previous[j - 1] + 2 * d, previous[j] + d, current[j - 1] + d)
                    }
                    swap(&previous, &current)
                }
            }
        }
        return previous[m] / Float(n + m)
    }

    // MARK: Pitch

    /// Pitch relative to the speaker's own median, in semitones. Unvoiced parts are left out.
    static func melody(_ x: [Float]) -> [MelodyPoint] {
        let size = 640, step = 160, low = Int(sampleRate / 420), high = Int(sampleRate / 75)
        guard x.count > size + high else { return [] }
        var peak: Float = 0
        vDSP_maxmgv(x, 1, &peak, vDSP_Length(x.count))
        var hits: [(Int, Double)] = []
        let frames = (x.count - size - high) / step
        x.withUnsafeBufferPointer { p in
            for f in 0..<frames {
                let base = p.baseAddress! + f * step
                var energy: Float = 0
                vDSP_svesq(base, 1, &energy, vDSP_Length(size))
                guard sqrt(energy / Float(size)) > peak * 0.05 else { continue }
                var scores = [Float](repeating: 0, count: high + 1)
                for lag in low...high {
                    var dot: Float = 0, shifted: Float = 0
                    vDSP_dotpr(base, 1, base + lag, 1, &dot, vDSP_Length(size))
                    vDSP_svesq(base + lag, 1, &shifted, vDSP_Length(size))
                    scores[lag] = dot / max(sqrt(energy * shifted), 1e-9)
                }
                guard let best = scores[low...high].max(), best > 0.6 else { continue }
                // The shortest near-best lag avoids reporting an octave too low.
                let lag = (low + 1..<high).first { scores[$0] >= best * 0.9 && scores[$0] >= scores[$0 - 1] && scores[$0] >= scores[$0 + 1] } ?? low
                hits.append((f, sampleRate / Double(lag)))
            }
        }
        guard hits.count >= 8 else { return [] }
        let median = hits.map(\.1).sorted()[hits.count / 2]
        return hits.compactMap { f, hz in
            let s = 12 * log2(hz / median)
            return abs(s) > 9 ? nil : MelodyPoint(position: Double(f) / Double(max(frames - 1, 1)), semitones: s)
        }
    }
}
