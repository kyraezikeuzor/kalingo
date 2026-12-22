import SwiftUI

enum BirdMood: Hashable { case idle, happy, celebrating, listening, talking, sleeping, encouraging, flying }

/// Pieces of the bird, drawn back to front. To replace one with finished artwork, add an image
/// named "bird-<stage>-<part>" (e.g. "bird-chick-wing") to Assets, drawn on the 200 x 220 grid.
enum BirdPart: String, CaseIterable { case tail, feet, body, mask, eyes, beak, wing, shell }

/// How a growth stage looks. Loosely a village weaver: yellow, dark face, barred wings.
struct BirdLook {
    var scale: CGFloat
    var body: Color, belly: Color, shade: Color
    var wing: Color
    var wingBar: Color?
    var beak = Color(hex: 0xF08A3C)
    var mask: Color?
    var bib: Color?
    var wingLength: CGFloat
    var tail: CGFloat
    var tuft: Int
    var eye: CGFloat
    var shell = false

    static func of(_ stage: BirdStage) -> BirdLook {
        switch stage {
        case .egg, .hatchling:
            BirdLook(scale: 0.74, body: Color(hex: 0xF6D9B8), belly: Color(hex: 0xFFF0DD), shade: Color(hex: 0xE5BD94),
                     wing: Color(hex: 0xEBC49A), beak: Color(hex: 0xF7A14B), wingLength: 34, tail: 0, tuft: 3, eye: 1.12, shell: true)
        case .chick:
            BirdLook(scale: 0.82, body: Color(hex: 0xFFE28A), belly: Color(hex: 0xFFF6D6), shade: Color(hex: 0xF1C658),
                     wing: Color(hex: 0xF3CB62), wingLength: 42, tail: 0.25, tuft: 5, eye: 1.08)
        case .fledgling:
            BirdLook(scale: 0.9, body: Color(hex: 0xFFD250), belly: Color(hex: 0xFFF1BF), shade: Color(hex: 0xE9AE2A),
                     wing: Color(hex: 0x9BA24A), wingBar: Color(hex: 0xE9DD8C), wingLength: 52, tail: 0.6, tuft: 3, eye: 1)
        case .young:
            BirdLook(scale: 0.96, body: Color(hex: 0xFFC93C), belly: Color(hex: 0xFFE99C), shade: Color(hex: 0xE09F1A),
                     wing: Color(hex: 0x6F7F3A), wingBar: Color(hex: 0xFFDF70), mask: Color(hex: 0x8A5A2B),
                     wingLength: 60, tail: 0.85, tuft: 0, eye: 0.96)
        case .adult:
            BirdLook(scale: 1, body: Color(hex: 0xFFC21F), belly: Color(hex: 0xFFDE6B), shade: Color(hex: 0xDB9210),
                     wing: Color(hex: 0x4B4A2C), wingBar: Color(hex: 0xFFD24A), mask: Color(hex: 0x33261F), bib: Color(hex: 0xB9501F),
                     wingLength: 66, tail: 1, tuft: 0, eye: 0.96)
        }
    }
}

/// Where every movable piece is at one instant.
struct BirdPose {
    var breath: CGFloat = 0      // -1...1
    var eyesOpen: CGFloat = 1    // 0 closed ... 1 open
    var smile = false            // happy closed eyes
    var lean: CGFloat = 0        // degrees
    var look = CGPoint.zero      // face shift
    var hop: CGFloat = 0
    var squash: CGFloat = 0
    var wing: CGFloat = 0        // 0 folded ... 1 raised
    var cupEar = false
    var beak: CGFloat = 0

    static func at(_ time: Double, mood: BirdMood) -> BirdPose {
        var p = BirdPose()
        let t = time
        p.breath = CGFloat(sin(t * 2))
        // A blink every few seconds, sometimes a double.
        let blink = t.truncatingRemainder(dividingBy: 4.3)
        if blink < 0.16 || (0.3..<0.44).contains(blink) && Int(t / 4.3).isMultiple(of: 3) { p.eyesOpen = 0.08 }

        func jump(_ rate: Double, _ height: CGFloat) {
            let s = CGFloat(sin(t * rate))
            p.hop = max(0, s) * height
            p.squash = max(0, -s) * 0.06
        }
        switch mood {
        case .idle:
            // Now and then it looks around.
            let phase = t.truncatingRemainder(dividingBy: 9)
            if phase > 5, phase < 7 {
                let e = CGFloat(sin((phase - 5) / 2 * .pi))
                p.lean = 6 * e; p.look = CGPoint(x: 7 * e, y: -2 * e)
            }
            p.wing = 0.02 * (p.breath + 1)
        case .happy:
            jump(8, 12); p.smile = true; p.wing = 0.25 + 0.25 * CGFloat(sin(t * 16))
        case .celebrating:
            jump(7, 26); p.smile = true; p.wing = 0.6 + 0.4 * CGFloat(sin(t * 18)); p.beak = 0.7
        case .listening:
            p.lean = 9 + 1.5 * CGFloat(sin(t * 2.4)); p.look = CGPoint(x: 6, y: -3); p.cupEar = true
            p.eyesOpen = max(p.eyesOpen, 0.08) * 1.08
        case .talking:
            p.beak = CGFloat(abs(sin(t * 9))); p.lean = 2 * CGFloat(sin(t * 3)); p.wing = 0.08
        case .sleeping:
            p.eyesOpen = 0; p.breath = CGFloat(sin(t * 1.1)) * 1.8; p.look = CGPoint(x: 0, y: 6)
        case .encouraging:
            p.lean = -7; p.look = CGPoint(x: -5, y: 2); p.wing = 0.1
        case .flying:
            p.hop = 34 + 8 * CGFloat(sin(t * 3)); p.wing = 0.55 + 0.45 * CGFloat(sin(t * 20)); p.lean = 4 * CGFloat(sin(t * 1.5))
        }
        return p
    }
}
