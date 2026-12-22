//
//  PronunciationScorer.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation
import AVFoundation
import Accelerate

enum WeakSegment: String {
    case start, middle, end
}

struct PronunciationScore {
    let overall: Int
    let timing: Int
    let rhythm: Int
    let clarity: Int
    let weakestSegment: WeakSegment

    let margin: Double
    let targetDistance: Float
    let bestImpostorDistance: Float
}

enum PronunciationScorerError: Error {
    case decodeFailed
    case emptyAudio
    case noImpostors
}

enum PronunciationScorer {

    // MARK: - Sample rate assumed after loading (AVAudioFile gives us this)
    private static let kDefaultSR: Float = 44100

    static func score(referenceURL: URL, userURL: URL, impostorURLs: [URL]) throws -> PronunciationScore {
        guard !impostorURLs.isEmpty else { throw PronunciationScorerError.noImpostors }

        let (refRaw, refSR) = try loadMonoSamples(from: referenceURL)
        let (usrRaw, usrSR) = try loadMonoSamples(from: userURL)

        let ref = normalize(trimSilence(refRaw))
        let usr = normalize(trimSilence(usrRaw))
        guard !ref.isEmpty, !usr.isEmpty else { throw PronunciationScorerError.emptyAudio }

        // --- Energy envelope (original signal) ---
        let refEnv = rmsEnvelope(ref, frame: 512, hop: 256)
        let usrEnv = rmsEnvelope(usr, frame: 512, hop: 256)

        // --- Pitch contour (new: critical for tonal languages) ---
        let refPitch = pitchContour(ref, sampleRate: refSR, frameSize: 1024, hop: 512)
        let usrPitch = pitchContour(usr, sampleRate: usrSR, frameSize: 1024, hop: 512)

        // Combined feature distance: 60% energy shape + 40% pitch contour
        let targetDistEnv   = dtwDistance(usrEnv,   refEnv)
        let targetDistPitch = dtwDistancePitch(usrPitch, refPitch)
        let targetDist = targetDistEnv * 0.6 + targetDistPitch * 0.4

        // Score against impostors with same combined features
        var bestOther = Float.greatestFiniteMagnitude
        for url in impostorURLs {
            let (oRaw, oSR) = try loadMonoSamples(from: url)
            let o = normalize(trimSilence(oRaw))
            if o.isEmpty { continue }
            let oEnv   = rmsEnvelope(o, frame: 512, hop: 256)
            let oPitch = pitchContour(o, sampleRate: oSR, frameSize: 1024, hop: 512)
            let d = dtwDistance(usrEnv, oEnv) * 0.6 + dtwDistancePitch(usrPitch, oPitch) * 0.4
            if d < bestOther { bestOther = d }
        }
        if !bestOther.isFinite { throw PronunciationScorerError.noImpostors }

        let margin = Double((bestOther - targetDist) / max(bestOther, 1e-6))

        // --- Subscores ---
        let durRatio = min(Double(ref.count), Double(usr.count)) / max(Double(ref.count), Double(usr.count))
        let timing   = clampInt(Int(durRatio * 100))

        let n  = max(refEnv.count, usrEnv.count, 1)
        let rr = resample(refEnv, to: n)
        let uu = resample(usrEnv, to: n)
        let corr    = pearson(rr, uu)
        let rhythm  = clampInt(Int((corr + 1) * 50))
        let clarity = clampInt(Int(100 - abs(voicedRatio(rr) - voicedRatio(uu)) * 220))

        // Pitch tone score (new subscore — how well tones match)
        let toneScore = pitchSimilarityScore(refPitch, usrPitch)

        // Base overall: blend margin signal with tone score
        // Tone gets 35% weight since Igbo is tonal
        var overall = clampInt(Int((margin + 0.15) * 120))
        overall = clampInt(Int(Double(overall) * 0.65 + Double(toneScore) * 0.35))

        // Hard gates (anti-gibberish)
        let speechAct = speechActivityRatio(uu)
        if speechAct < 0.25              { overall = min(overall, 30) }
        if durRatio < 0.75 || durRatio > 1.35 { overall = min(overall, 45) }
        if corr < 0.12                   { overall = min(overall, 40) }
        if margin < 0.05                 { overall = min(overall, 35) }

        let weak = weakestSegment(rr, uu)

        return PronunciationScore(
            overall: overall,
            timing: timing,
            rhythm: rhythm,
            clarity: clarity,
            weakestSegment: weak,
            margin: margin,
            targetDistance: targetDist,
            bestImpostorDistance: bestOther
        )
    }

    // MARK: - Pitch / F0 extraction via autocorrelation

    // Pitch lives below 4kHz — downsample to 8kHz before extraction.
    // Shrinks lag range from ~520 iterations → ~94, making it ~5-6x faster.
    private static let kPitchSR: Float = 8000
    private static let kPitchFrame     = 512   // ~64ms at 8kHz
    private static let kPitchHop       = 256   // 50% overlap

    /// Returns a sequence of F0 values (Hz) per frame. 0 = unvoiced.
    private static func pitchContour(_ x: [Float], sampleRate: Float, frameSize: Int, hop: Int) -> [Float] {
        let ratio = Int(max(1, (sampleRate / kPitchSR).rounded()))
        let ds    = downsample(x, by: ratio)
        let dsSR  = sampleRate / Float(ratio)

        guard ds.count >= kPitchFrame else { return [] }

        let minLag = Int(dsSR / 400)
        let maxLag = Int(dsSR / 70)
        guard minLag < maxLag else { return [] }

        var out: [Float] = []
        var i = 0
        while i + kPitchFrame <= ds.count {
            let frame = Array(ds[i..<(i + kPitchFrame)])
            out.append(autocorrelationF0(frame, minLag: minLag, maxLag: maxLag, sampleRate: dsSR))
            i += kPitchHop
        }
        return out
    }

    /// Downsample by integer ratio using non-overlapping window averages (basic anti-alias).
    private static func downsample(_ x: [Float], by ratio: Int) -> [Float] {
        guard ratio > 1 else { return x }
        let outLen = x.count / ratio
        var out = [Float](repeating: 0, count: outLen)
        for i in 0..<outLen {
            let start = i * ratio
            let count = min(ratio, x.count - start)
            var s: Float = 0
            vDSP_sve(Array(x[start..<(start + count)]), 1, &s, vDSP_Length(count))
            out[i] = s / Float(ratio)
        }
        return out
    }

    /// Autocorrelation-based F0 using vDSP dot product — no inner Swift loop.
    private static func autocorrelationF0(_ frame: [Float], minLag: Int, maxLag: Int, sampleRate: Float) -> Float {
        let n = frame.count
        guard minLag < maxLag, maxLag < n else { return 0 }

        // Voiced/unvoiced gate via vDSP
        var rmsSquared: Float = 0
        vDSP_svesq(frame, 1, &rmsSquared, vDSP_Length(n))
        guard sqrt(rmsSquared / Float(n)) > 0.01 else { return 0 }

        let zeroLagNorm: Float = max(rmsSquared, 1e-9)
        var bestLag = minLag
        var bestVal: Float = -1

        frame.withUnsafeBufferPointer { ptr in
            guard let base = ptr.baseAddress else { return }
            for lag in minLag...maxLag {
                var sum: Float = 0
                vDSP_dotpr(base, 1, base + lag, 1, &sum, vDSP_Length(n - lag))
                let norm = sum / zeroLagNorm
                if norm > bestVal { bestVal = norm; bestLag = lag }
            }
        }

        guard bestVal > 0.25 else { return 0 }
        return sampleRate / Float(bestLag)
    }

    /// DTW distance specifically for pitch contours.
    /// Unvoiced frames (F0 == 0) are handled specially — they only match other unvoiced frames cheaply.
    private static func dtwDistancePitch(_ a: [Float], _ b: [Float]) -> Float {
        guard !a.isEmpty, !b.isEmpty else { return 1_000 }
        let n = a.count, m = b.count
        var prev = [Float](repeating: .infinity, count: m + 1)
        var curr = [Float](repeating: .infinity, count: m + 1)
        prev[0] = 0

        for i in 1...n {
            curr[0] = .infinity
            for j in 1...m {
                let cost = pitchCost(a[i - 1], b[j - 1])
                curr[j] = cost + min(prev[j], curr[j - 1], prev[j - 1])
            }
            swap(&prev, &curr)
        }
        return prev[m] / Float(n + m)
    }

    /// Cost between two F0 values. Uses semitone distance (perceptually uniform).
    /// Unvoiced-to-unvoiced = 0, voiced-to-unvoiced = penalty.
    private static func pitchCost(_ f1: Float, _ f2: Float) -> Float {
        let v1 = f1 > 0
        let v2 = f2 > 0
        if !v1 && !v2 { return 0 }            // both unvoiced: free
        if v1 != v2   { return 1.0 }           // voicing mismatch: full penalty
        // Both voiced: semitone distance (log scale, perceptually uniform)
        let semitones = abs(12 * log2(f1 / f2))
        return min(semitones / 12.0, 1.0)      // normalize: 1 octave = 1.0
    }

    /// 0–100 score of how well pitch contours match.
    private static func pitchSimilarityScore(_ ref: [Float], _ usr: [Float]) -> Int {
        guard !ref.isEmpty, !usr.isEmpty else { return 50 } // neutral if can't compute
        let n = max(ref.count, usr.count)
        let r = resample(ref, to: n)
        let u = resample(usr, to: n)

        var totalCost: Float = 0
        for i in 0..<n { totalCost += pitchCost(r[i], u[i]) }
        let avgCost = totalCost / Float(n)
        return clampInt(Int((1 - avgCost) * 100))
    }

    // MARK: - Audio loading (updated to return sample rate)

    private static func loadMonoSamples(from url: URL) throws -> ([Float], Float) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let sampleRate = Float(format.sampleRate)
        let frames = AVAudioFrameCount(file.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw PronunciationScorerError.decodeFailed
        }
        try file.read(into: buffer)
        guard let channels = buffer.floatChannelData else { throw PronunciationScorerError.decodeFailed }

        let chCount = Int(format.channelCount)
        let len = Int(buffer.frameLength)
        if len == 0 { return ([], sampleRate) }

        var mono = [Float](repeating: 0, count: len)
        for c in 0..<chCount {
            let ch = channels[c]
            for i in 0..<len { mono[i] += ch[i] }
        }
        let div = Float(max(chCount, 1))
        for i in 0..<len { mono[i] /= div }
        return (mono, sampleRate)
    }

    // MARK: - Existing helpers (unchanged)

    private static func trimSilence(_ x: [Float], threshold: Float = 0.01) -> [Float] {
        guard !x.isEmpty else { return x }
        var s = 0
        var e = x.count - 1
        while s < x.count && abs(x[s]) < threshold { s += 1 }
        while e > s && abs(x[e]) < threshold { e -= 1 }
        if s >= e { return x }
        return Array(x[s...e])
    }

    private static func normalize(_ x: [Float]) -> [Float] {
        guard let p = x.map({ abs($0) }).max(), p > 0 else { return x }
        return x.map { $0 / p }
    }

    private static func rmsEnvelope(_ x: [Float], frame: Int, hop: Int) -> [Float] {
        guard !x.isEmpty else { return [] }
        if x.count <= frame {
            let e = sqrt(x.reduce(0) { $0 + $1 * $1 } / Float(max(1, x.count)))
            return [e]
        }
        var out: [Float] = []
        var i = 0
        while i + frame <= x.count {
            let sl = x[i..<(i + frame)]
            let e = sqrt(sl.reduce(0) { $0 + $1 * $1 } / Float(frame))
            out.append(e)
            i += hop
        }
        return out
    }

    private static func dtwDistance(_ a: [Float], _ b: [Float]) -> Float {
        guard !a.isEmpty, !b.isEmpty else { return 1_000 }
        let n = a.count, m = b.count
        var prev = [Float](repeating: .infinity, count: m + 1)
        var curr = [Float](repeating: .infinity, count: m + 1)
        prev[0] = 0
        for i in 1...n {
            curr[0] = .infinity
            for j in 1...m {
                let cost = abs(a[i - 1] - b[j - 1])
                curr[j] = cost + min(prev[j], curr[j - 1], prev[j - 1])
            }
            swap(&prev, &curr)
        }
        return prev[m] / Float(n + m)
    }

    private static func resample(_ x: [Float], to n: Int) -> [Float] {
        guard !x.isEmpty, n > 0 else { return [] }
        if x.count == n { return x }
        if n == 1 { return [x[0]] }
        let scale = Float(x.count - 1) / Float(n - 1)
        return (0..<n).map { i in
            let p = Float(i) * scale
            let l = Int(floor(p))
            let r = min(l + 1, x.count - 1)
            let t = p - Float(l)
            return x[l] * (1 - t) + x[r] * t
        }
    }

    private static func pearson(_ x: [Float], _ y: [Float]) -> Float {
        guard x.count == y.count, !x.isEmpty else { return 0 }
        let n = Float(x.count)
        let mx = x.reduce(0, +) / n
        let my = y.reduce(0, +) / n
        var num: Float = 0, dx: Float = 0, dy: Float = 0
        for i in 0..<x.count {
            let a = x[i] - mx
            let b = y[i] - my
            num += a * b
            dx += a * a
            dy += b * b
        }
        let den = sqrt(dx * dy)
        return den == 0 ? 0 : max(-1, min(1, num / den))
    }

    private static func voicedRatio(_ env: [Float]) -> Float {
        guard !env.isEmpty else { return 0 }
        let mean = env.reduce(0, +) / Float(env.count)
        let th = max(0.015, mean * 0.6)
        return Float(env.filter { $0 > th }.count) / Float(env.count)
    }

    private static func speechActivityRatio(_ env: [Float]) -> Float {
        guard !env.isEmpty else { return 0 }
        let mean = env.reduce(0, +) / Float(env.count)
        let th = max(0.02, mean * 0.65)
        return Float(env.filter { $0 > th }.count) / Float(env.count)
    }

    private static func weakestSegment(_ a: [Float], _ b: [Float]) -> WeakSegment {
        let n = max(a.count, b.count, 90)
        let x = resample(a, to: n)
        let y = resample(b, to: n)
        let k = max(n / 3, 1)

        let d1 = meanAbsDiff(Array(x[0..<k]),        Array(y[0..<k]))
        let d2 = meanAbsDiff(Array(x[k..<(2 * k)]),  Array(y[k..<(2 * k)]))
        let d3 = meanAbsDiff(Array(x[(2 * k)..<n]),  Array(y[(2 * k)..<n]))

        if d1 >= d2 && d1 >= d3 { return .start }
        if d2 >= d1 && d2 >= d3 { return .middle }
        return .end
    }

    private static func meanAbsDiff(_ a: [Float], _ b: [Float]) -> Float {
        guard !a.isEmpty, a.count == b.count else { return 0 }
        var s: Float = 0
        for i in 0..<a.count { s += abs(a[i] - b[i]) }
        return s / Float(a.count)
    }

    private static func clampInt(_ x: Int, min lo: Int = 0, max hi: Int = 100) -> Int {
        Swift.max(lo, Swift.min(hi, x))
    }
}
