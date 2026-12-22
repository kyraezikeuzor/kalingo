import AVFoundation
import UIKit

@MainActor
enum Haptics {
    static var enabled = true
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let notice = UINotificationFeedbackGenerator()

    static func tap() { if enabled { light.impactOccurred() } }
    static func bump() { if enabled { soft.impactOccurred() } }
    static func success() { if enabled { notice.notificationOccurred(.success) } }
}

/// Short wooden chimes, made in code so there are no sound files to license.
@MainActor
final class Chimes {
    enum Sound: CaseIterable { case correct, tryAgain, celebrate, crack }
    static let shared = Chimes()
    static var enabled = true
    private var players: [Sound: AVAudioPlayer] = [:]

    func play(_ sound: Sound) {
        guard Self.enabled else { return }
        if players[sound] == nil { players[sound] = try? AVAudioPlayer(data: Self.wave(sound)) }
        players[sound]?.volume = 0.5
        players[sound]?.currentTime = 0
        players[sound]?.play()
    }

    private static func wave(_ sound: Sound) -> Data {
        let notes: [(Double, Double)] = switch sound {   // (start, frequency)
        case .correct: [(0, 659), (0.09, 988)]
        case .tryAgain: [(0, 330), (0.12, 294)]
        case .celebrate: [(0, 523), (0.11, 659), (0.22, 784), (0.33, 1047), (0.5, 1319)]
        case .crack: [(0, 180), (0.05, 240), (0.13, 160)]
        }
        let rate = 22_050.0, length = Int((notes.last!.0 + 0.6) * rate)
        var pcm = [Int16](repeating: 0, count: length)
        for n in 0..<length {
            let t = Double(n) / rate
            var v = 0.0
            for (start, f) in notes where t >= start {
                let u = t - start
                v += (sin(2 * .pi * f * u) + 0.35 * sin(2 * .pi * f * 3.93 * u) * exp(-u * 30)) * exp(-u * (sound == .crack ? 40 : 9)) * min(1, u * 400)
            }
            pcm[n] = Int16(max(-1, min(1, v * 0.35)) * 32_000)
        }
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + length * 2)); d.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(UInt32(length * 2)); pcm.forEach { put($0) }
        return d
    }
}
