import SwiftUI
import UIKit

/// The companion. Give it a stage and a mood; it keeps itself moving.
struct BirdView: View {
    let stage: BirdStage
    var mood: BirdMood = .idle
    var accessory: Accessory?
    var shadow = true
    @Environment(\.calmMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: calm)) { t in
            Canvas { c, size in
                let time = calm ? 1.2 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                let k = min(size.width / 200, size.height / 220)
                c.translateBy(x: (size.width - 200 * k) / 2, y: size.height - 220 * k)
                c.scaleBy(x: k, y: k)
                if stage == .egg {
                    BirdPainter.egg(&c, wobble: calm ? 0 : mood == .idle ? BirdPainter.idleWobble(time) : 7 * sin(time * 14), crack: 0, shadow: shadow)
                } else {
                    var pose = BirdPose.at(time, mood: mood)
                    if calm { pose.hop = 0; pose.squash = 0; if mood != .sleeping { pose.eyesOpen = 1 } }
                    BirdPainter.bird(&c, stage: stage, pose: pose, accessory: accessory, shadow: shadow)
                }
            }
        }
        .aspectRatio(200 / 220, contentMode: .fit)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(stage == .egg ? "A speckled blue egg" : "Your weaverbird, \(stage.name)")
    }
}

/// The egg cracking and the hatchling popping out. `progress` runs 0...1, then 1...2 as it
/// hops out of the shell and celebrates.
struct HatchView: View, Animatable {
    var progress: Double
    nonisolated var animatableData: Double { get { progress } set { progress = newValue } }

    var body: some View {
        TimelineView(.animation) { t in
            Canvas { c, size in
                let time = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                let k = min(size.width / 200, size.height / 220)
                c.translateBy(x: (size.width - 200 * k) / 2, y: size.height - 220 * k)
                c.scaleBy(x: k, y: k)
                if progress < 0.62 {
                    let shake = progress <= 0 ? 0 : sin(time * 26) * (2 + progress * 14) * max(0, sin(progress * 28))
                    BirdPainter.egg(&c, wobble: shake, crack: max(0, (progress - 0.1) / 0.5), shadow: true)
                } else {
                    let open = min(1, (progress - 0.62) / 0.38), out = max(0, min(1, progress - 1))
                    var glow = c
                    glow.opacity = 1 - open
                    glow.fill(Path(ellipseIn: CGRect(x: 10, y: 40, width: 180, height: 180)), with: .radialGradient(
                        Gradient(colors: [.white, Color(hex: 0xFFE9A8).opacity(0)]), center: CGPoint(x: 100, y: 130), startRadius: 0, endRadius: 95))
                    var pose = BirdPose.at(time, mood: out > 0 ? .celebrating : open > 0.4 && open < 1 ? .happy : .idle)
                    if out == 0 {
                        pose.smile = false
                        pose.hop = CGFloat(sin(open * .pi)) * 22
                    }
                    // Folded small inside the shell, then out to full width.
                    let squeeze = min(1, 0.8 + 0.5 * open)
                    var b = c
                    b.translateBy(x: 100 * (1 - squeeze), y: 0)
                    b.scaleBy(x: squeeze, y: 1)
                    if out == 0 {
                        // Feet stay hidden until it hops out.
                        c.fill(Path(ellipseIn: CGRect(x: 56, y: 198, width: 88, height: 14)), with: .color(.black.opacity(0.16)))
                        b.clip(to: Path(CGRect(x: -100, y: -200, width: 400, height: 396)))
                    }
                    BirdPainter.bird(&b, stage: .hatchling, pose: pose, accessory: nil, shadow: out > 0)
                    BirdPainter.brokenShell(&c, open: open, out: out, lift: pose.hop)
                }
            }
        }
        .aspectRatio(200 / 220, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(progress < 0.62 ? "The egg is cracking" : "Your bird has hatched")
    }
}

/// Draws the bird part by part on a 200 x 220 grid with the ground at y = 206.
enum BirdPainter {
    typealias Ctx = GraphicsContext

    static func bird(_ c: inout Ctx, stage: BirdStage, pose: BirdPose, accessory: Accessory?, shadow: Bool, parts: [BirdPart] = BirdPart.allCases) {
        let look = BirdLook.of(stage)
        if shadow {
            let w = 104 * look.scale * (1 - pose.hop / 120)
            c.fill(Path(ellipseIn: CGRect(x: 100 - w / 2, y: 198, width: w, height: 14)), with: .color(.black.opacity(0.16)))
        }
        var b = c
        b.translateBy(x: 100, y: 206 - pose.hop)
        b.scaleBy(x: look.scale * (1 + pose.squash), y: look.scale * (1 - pose.squash))
        b.rotate(by: .degrees(pose.lean))
        b.translateBy(x: -100, y: -206)
        for part in parts {
            if let image = artwork(stage, part) {
                b.draw(Image(uiImage: image), in: CGRect(x: 0, y: 0, width: 200, height: 220))
            } else {
                draw(part, &b, look, pose)
            }
            if part == .beak, let accessory, accessory != .sunHat, accessory != .flower { draw(accessory, &b, pose) }
        }
        if let accessory, accessory == .sunHat || accessory == .flower { draw(accessory, &b, pose) }
        if mood(isAsleep: pose) { sleepMarks(&b, pose) }
    }

    private static func mood(isAsleep p: BirdPose) -> Bool { p.eyesOpen == 0 && !p.smile }

    // Asset lookup is slow, so remember the answer for every part.
    private static let art: [String: UIImage] = {
        var found: [String: UIImage] = [:]
        for s in BirdStage.allCases { for p in BirdPart.allCases {
            let name = "bird-\(s)-\(p.rawValue)"
            if let i = UIImage(named: name) { found[name] = i }
        } }
        return found
    }()
    private static func artwork(_ s: BirdStage, _ p: BirdPart) -> UIImage? { art.isEmpty ? nil : art["bird-\(s)-\(p.rawValue)"] }

    // MARK: Parts

    private static func silhouette(_ breath: CGFloat) -> Path {
        let b = breath * 1.4
        var p = Path()
        p.move(to: CGPoint(x: 100, y: 36))
        p.addCurve(to: CGPoint(x: 162 + b, y: 134), control1: CGPoint(x: 148, y: 36), control2: CGPoint(x: 154, y: 88))
        p.addCurve(to: CGPoint(x: 100, y: 197), control1: CGPoint(x: 170 + b, y: 178), control2: CGPoint(x: 140, y: 197))
        p.addCurve(to: CGPoint(x: 38 - b, y: 134), control1: CGPoint(x: 60, y: 197), control2: CGPoint(x: 30 - b, y: 178))
        p.addCurve(to: CGPoint(x: 100, y: 36), control1: CGPoint(x: 46, y: 88), control2: CGPoint(x: 52, y: 36))
        return p
    }

    private static func draw(_ part: BirdPart, _ c: inout Ctx, _ look: BirdLook, _ pose: BirdPose) {
        let face = pose.look
        switch part {
        case .tail:
            guard look.tail > 0 else { return }
            for (angle, length) in [(52.0, 62.0), (38, 70), (24, 62)] {
                var f = c
                f.translateBy(x: 138, y: 168)
                f.rotate(by: .degrees(-angle + Double(pose.wing) * 6))
                let l = CGFloat(length) * look.tail
                f.fill(Path(roundedRect: CGRect(x: 0, y: -8, width: l, height: 16), cornerRadius: 8), with: .color(angle == 38 ? look.wing : look.wing.opacity(0.88)))
                if let bar = look.wingBar { f.fill(Path(roundedRect: CGRect(x: 8, y: 2.5, width: l - 16, height: 3), cornerRadius: 1.5), with: .color(bar.opacity(0.7))) }
            }
        case .feet:
            for x in [80.0, 120.0] {
                var toes = Path()
                let y = 205.0 + (pose.hop > 4 ? 3 : 0)
                toes.move(to: CGPoint(x: x, y: 188)); toes.addLine(to: CGPoint(x: x, y: y - 3))
                for dx in [-10.0, 0, 10] { toes.move(to: CGPoint(x: x, y: y - 4)); toes.addLine(to: CGPoint(x: x + dx, y: y)) }
                c.stroke(toes, with: .color(Color(hex: 0xD9731A)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            }
        case .body:
            for i in 0..<look.tuft {
                var f = c
                f.translateBy(x: 100, y: 42)
                f.rotate(by: .degrees(Double(i) * 24 - Double(look.tuft - 1) * 12 + Double(pose.breath) * 2))
                f.fill(Path(ellipseIn: CGRect(x: -4, y: -19, width: 8, height: 24)), with: .color(look.body))
            }
            let shape = silhouette(pose.breath)
            c.fill(shape, with: .color(look.body))
            var inside = c
            inside.clip(to: shape)
            inside.fill(Path { p in
                p.addRect(CGRect(x: -20, y: 0, width: 240, height: 230))
                p.addEllipse(in: CGRect(x: 14, y: 12, width: 146, height: 180))
            }, with: .color(look.shade.opacity(0.55)), style: FillStyle(eoFill: true))
            inside.fill(Path(ellipseIn: CGRect(x: 58, y: 126, width: 84, height: 82)), with: .color(look.belly))
            if let bib = look.bib {
                inside.fill(Path(ellipseIn: CGRect(x: 60 + face.x * 0.5, y: 100, width: 80, height: 42)), with: .color(bib.opacity(0.85)))
            }
            if look.mask == nil {
                for i in 0..<3 {
                    inside.stroke(Path { p in
                        let y = 150 + CGFloat(i % 2) * 12, x = 82 + CGFloat(i) * 12
                        p.move(to: CGPoint(x: x, y: y)); p.addQuadCurve(to: CGPoint(x: x + 9, y: y), control: CGPoint(x: x + 4.5, y: y + 6))
                    }, with: .color(look.shade.opacity(0.5)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
            }
        case .mask:
            if let mask = look.mask {
                var p = Path()
                let x = face.x, y = face.y
                p.move(to: CGPoint(x: 100 + x, y: 72 + y))
                p.addCurve(to: CGPoint(x: 149 + x, y: 92 + y), control1: CGPoint(x: 122 + x, y: 56 + y), control2: CGPoint(x: 148 + x, y: 66 + y))
                p.addCurve(to: CGPoint(x: 100 + x, y: 130 + y), control1: CGPoint(x: 150 + x, y: 114 + y), control2: CGPoint(x: 122 + x, y: 130 + y))
                p.addCurve(to: CGPoint(x: 51 + x, y: 92 + y), control1: CGPoint(x: 78 + x, y: 130 + y), control2: CGPoint(x: 50 + x, y: 114 + y))
                p.addCurve(to: CGPoint(x: 100 + x, y: 72 + y), control1: CGPoint(x: 52 + x, y: 66 + y), control2: CGPoint(x: 78 + x, y: 56 + y))
                var m = c
                m.clip(to: silhouette(pose.breath))
                m.fill(p, with: .color(mask))
            }
            let blush = look.mask == nil ? Color(hex: 0xF58A6B).opacity(0.55) : Color(hex: 0xF58A6B).opacity(0.75)
            for x in [58.0, 142.0] {
                c.fill(Path(ellipseIn: CGRect(x: x - 9 + face.x, y: 106 + face.y, width: 18, height: 11)), with: .color(blush))
            }
        case .eyes:
            let dark = Color(hex: 0x2B1F1A), line = look.mask == nil ? dark : Color(hex: 0xFFF3D6)
            for x in [74.0, 126.0] {
                let center = CGPoint(x: x + face.x, y: 92 + face.y)
                let r = 10.5 * look.eye
                if pose.smile || pose.eyesOpen < 0.3 {
                    let up: CGFloat = pose.smile ? -9 : 7
                    c.stroke(Path { p in
                        p.move(to: CGPoint(x: center.x - 9, y: center.y + (pose.smile ? 3 : 0)))
                        p.addQuadCurve(to: CGPoint(x: center.x + 9, y: center.y + (pose.smile ? 3 : 0)), control: CGPoint(x: center.x, y: center.y + up))
                    }, with: .color(line), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    continue
                }
                let h = r * 1.18 * min(pose.eyesOpen, 1.1)
                if look.mask != nil {
                    c.fill(Path(ellipseIn: CGRect(x: center.x - r - 3.5, y: center.y - h - 3.5, width: 2 * r + 7, height: 2 * h + 7)), with: .color(Color(hex: 0xFFF3D6)))
                }
                c.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - h, width: 2 * r, height: 2 * h)), with: .color(dark))
                c.fill(Path(ellipseIn: CGRect(x: center.x - 1 + face.x * 0.2, y: center.y - h * 0.68, width: 7.5, height: 7.5)), with: .color(.white))
                c.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y + h * 0.25, width: 3.6, height: 3.6)), with: .color(.white.opacity(0.75)))
            }
        case .beak:
            let x = 100 + face.x * 1.3, y = 103 + face.y * 1.2, open = pose.beak * 9
            if open > 1 {
                c.fill(Path { p in
                    p.move(to: CGPoint(x: x - 10, y: y + 3)); p.addQuadCurve(to: CGPoint(x: x + 10, y: y + 3), control: CGPoint(x: x, y: y + 14 + open * 1.6))
                }, with: .color(Color(hex: 0xC4552F)))
            }
            c.fill(Path { p in
                p.move(to: CGPoint(x: x - 13, y: y))
                p.addQuadCurve(to: CGPoint(x: x + 13, y: y), control: CGPoint(x: x, y: y - 16))
                p.addQuadCurve(to: CGPoint(x: x, y: y + 13 - open * 0.7), control: CGPoint(x: x + 9, y: y + 9 - open * 0.5))
                p.addQuadCurve(to: CGPoint(x: x - 13, y: y), control: CGPoint(x: x - 9, y: y + 9 - open * 0.5))
            }, with: .color(look.beak))
            c.fill(Path(ellipseIn: CGRect(x: x - 6, y: y - 5.5, width: 9, height: 3.5)), with: .color(.white.opacity(0.4)))
        case .wing:
            for side in [-1.0, 1.0] {
                var w = c
                w.translateBy(x: 100 + side * 55, y: 122)
                w.scaleBy(x: side, y: 1)
                let raised = pose.cupEar && side > 0
                w.rotate(by: .degrees(raised ? -128 : -8 - Double(pose.wing) * 112))
                let l = look.wingLength
                let feather = Path { p in
                    p.move(to: CGPoint(x: -9, y: -8))
                    p.addCurve(to: CGPoint(x: 7, y: l), control1: CGPoint(x: 26, y: -10), control2: CGPoint(x: 28, y: l * 0.7))
                    p.addCurve(to: CGPoint(x: -9, y: -8), control1: CGPoint(x: -10, y: l * 0.9), control2: CGPoint(x: -17, y: l * 0.3))
                }
                w.fill(feather, with: .color(look.wing))
                if let bar = look.wingBar {
                    var inside = w
                    inside.clip(to: feather)
                    for y in [0.36, 0.62] {
                        inside.stroke(Path { p in
                            p.move(to: CGPoint(x: -20, y: l * y)); p.addQuadCurve(to: CGPoint(x: 30, y: l * y - 4), control: CGPoint(x: 6, y: l * y + 10))
                        }, with: .color(bar), lineWidth: 4)
                    }
                }
            }
        case .shell:
            guard look.shell else { return }
            var s = c
            s.translateBy(x: face.x * 0.4, y: 4 + pose.breath)
            s.fill(Path { p in
                p.move(to: CGPoint(x: 62, y: 60))
                p.addCurve(to: CGPoint(x: 138, y: 60), control1: CGPoint(x: 66, y: 12), control2: CGPoint(x: 134, y: 12))
                for (i, x) in stride(from: 128.0, through: 72, by: -11).enumerated() { p.addLine(to: CGPoint(x: x, y: i.isMultiple(of: 2) ? 69 : 57)) }
                p.closeSubpath()
            }, with: .color(eggColor))
            for (x, y, r) in [(86.0, 38.0, 3.0), (112, 32, 2.2), (120, 48, 3.4), (98, 50, 2)] {
                s.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(speckle))
            }
        }
    }

    // MARK: Accessories

    private static func draw(_ a: Accessory, _ c: inout Ctx, _ pose: BirdPose) {
        switch a {
        case .flower:
            var f = c
            f.translateBy(x: 143 + pose.look.x, y: 56 + pose.look.y)
            for i in 0..<5 {
                var petal = f
                petal.rotate(by: .degrees(Double(i) * 72))
                petal.fill(Path(ellipseIn: CGRect(x: -8, y: -20, width: 16, height: 20)), with: .color(Color(hex: 0xE4486A)))
            }
            f.fill(Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10)), with: .color(Color(hex: 0xFFD24A)))
        case .beads:
            for i in 0...12 {
                let u = CGFloat(i) / 12, x = 50 + 100 * u, y = 128 + 24 * 4 * u * (1 - u)
                let r: CGFloat = i == 6 ? 7 : 5.4
                c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: i == 6 ? 0xFFD24A : 0xE2512F)))
                c.fill(Path(ellipseIn: CGRect(x: x - r * 0.4, y: y - r * 0.6, width: r * 0.6, height: r * 0.6)), with: .color(.white.opacity(0.6)))
            }
        case .scarf:
            let band = Path { p in
                p.move(to: CGPoint(x: 44, y: 124)); p.addQuadCurve(to: CGPoint(x: 156, y: 124), control: CGPoint(x: 100, y: 160))
                p.addLine(to: CGPoint(x: 159, y: 139)); p.addQuadCurve(to: CGPoint(x: 41, y: 139), control: CGPoint(x: 100, y: 180)); p.closeSubpath()
            }
            let end = Path(roundedRect: CGRect(x: 116, y: 146, width: 21, height: 40), cornerRadius: 5)
            for shape in [end, band] {
                c.fill(shape, with: .color(Color(hex: 0x2E6FA8)))
                var s = c
                s.clip(to: shape)
                for x in stride(from: 36.0, to: 170, by: 13) { s.fill(Path(CGRect(x: x, y: 115, width: 4, height: 80)), with: .color(Color(hex: 0xFFC93C))) }
                for y in stride(from: 132.0, to: 190, by: 14) { s.fill(Path(CGRect(x: 30, y: y, width: 140, height: 2.5)), with: .color(Color(hex: 0xE66A3C))) }
            }
        case .sunHat:
            var h = c
            h.translateBy(x: pose.look.x * 0.5, y: 0)
            h.fill(Path(ellipseIn: CGRect(x: 34, y: 42, width: 132, height: 26)), with: .color(Color(hex: 0xD9A95B)))
            h.fill(Path { p in
                p.move(to: CGPoint(x: 62, y: 54)); p.addCurve(to: CGPoint(x: 138, y: 54), control1: CGPoint(x: 66, y: 4), control2: CGPoint(x: 134, y: 4))
                p.addQuadCurve(to: CGPoint(x: 62, y: 54), control: CGPoint(x: 100, y: 66))
            }, with: .color(Color(hex: 0xEBC27A)))
            h.stroke(Path { p in p.move(to: CGPoint(x: 64, y: 49)); p.addQuadCurve(to: CGPoint(x: 136, y: 49), control: CGPoint(x: 100, y: 61)) }, with: .color(Color(hex: 0xC4552F)), lineWidth: 8)
        }
    }

    private static func sleepMarks(_ c: inout Ctx, _ pose: BirdPose) {
        for i in 0..<3 {
            let k = CGFloat(i)
            c.draw(Text("z").font(.system(size: 14 + 5 * k, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(0.85)),
                   at: CGPoint(x: 150 + 13 * k, y: 50 - 17 * k + pose.breath * 2))
        }
    }

    // MARK: Egg

    static let eggColor = Color(hex: 0x9ED8D3)
    static let speckle = Color(hex: 0x8A6348).opacity(0.75)

    static func idleWobble(_ t: Double) -> Double {
        let phase = t.truncatingRemainder(dividingBy: 4)
        return phase < 1 ? sin(phase * .pi * 6) * 5 * (1 - phase) : 0
    }

    private static var eggShape: Path {
        Path { p in
            p.move(to: CGPoint(x: 100, y: 62))
            p.addCurve(to: CGPoint(x: 153, y: 148), control1: CGPoint(x: 130, y: 62), control2: CGPoint(x: 153, y: 112))
            p.addCurve(to: CGPoint(x: 100, y: 204), control1: CGPoint(x: 153, y: 184), control2: CGPoint(x: 130, y: 204))
            p.addCurve(to: CGPoint(x: 47, y: 148), control1: CGPoint(x: 70, y: 204), control2: CGPoint(x: 47, y: 184))
            p.addCurve(to: CGPoint(x: 100, y: 62), control1: CGPoint(x: 47, y: 112), control2: CGPoint(x: 70, y: 62))
        }
    }

    static func egg(_ c: inout Ctx, wobble: Double, crack: Double, shadow: Bool) {
        if shadow { c.fill(Path(ellipseIn: CGRect(x: 52, y: 197, width: 96, height: 14)), with: .color(.black.opacity(0.16))) }
        var e = c
        e.translateBy(x: 100, y: 204); e.rotate(by: .degrees(wobble)); e.translateBy(x: -100, y: -204)
        paintEgg(&e)
        guard crack > 0 else { return }
        let points = zigzag
        let shown = max(2, Int(Double(points.count) * min(1, crack)))
        e.stroke(Path { $0.addLines(Array(points.prefix(shown))) }, with: .color(Color(hex: 0x4A3A30)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
        if crack > 0.5 {
            e.stroke(Path { $0.addLines([CGPoint(x: 92, y: 142), CGPoint(x: 86, y: 160), CGPoint(x: 95, y: 172)]) }, with: .color(Color(hex: 0x4A3A30)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }

    private static let zigzag: [CGPoint] = (0...8).map { CGPoint(x: 48 + 13 * Double($0), y: $0.isMultiple(of: 2) ? 128 : 142) }

    private static func paintEgg(_ e: inout Ctx) {
        let shape = eggShape
        e.fill(shape, with: .color(eggColor))
        e.clip(to: shape)
        e.fill(Path { p in
            p.addRect(CGRect(x: 0, y: 0, width: 200, height: 220)); p.addEllipse(in: CGRect(x: 34, y: 46, width: 110, height: 146))
        }, with: .color(Color(hex: 0x6FB7B4).opacity(0.6)), style: FillStyle(eoFill: true))
        e.fill(Path(ellipseIn: CGRect(x: 70, y: 82, width: 20, height: 34)), with: .color(.white.opacity(0.45)))
        for (x, y, r) in [(120.0, 88.0, 3.0), (98, 104, 2), (128, 116, 4.5), (72, 134, 3.5), (106, 134, 2.5), (138, 146, 3), (88, 158, 4.5), (120, 166, 3.5), (64, 164, 2.5), (100, 184, 3), (136, 176, 2), (110, 74, 2)] {
            e.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.85, width: 2 * r, height: 1.7 * r)), with: .color(speckle))
        }
    }

    /// The bottom half settles in front of the hatchling, then drops away. The top half slides up
    /// off the face until only the little cap the hatchling wears is left.
    static func brokenShell(_ c: inout Ctx, open: Double, out: Double, lift: Double) {
        var bottom = c
        bottom.opacity = 1 - out
        bottom.translateBy(x: 0, y: 6 * open + 30 * out)
        bottom.clip(to: Path { p in p.addLines([CGPoint(x: 0, y: 220), CGPoint(x: 0, y: 160)] + (0...8).map { CGPoint(x: 48 + 13 * Double($0), y: $0.isMultiple(of: 2) ? 164 : 176) } + [CGPoint(x: 200, y: 164), CGPoint(x: 200, y: 220)]); p.closeSubpath() })
        paintEgg(&bottom)
        guard open < 1 else { return }
        let rise = min(1, open * 1.25), narrow = 1 - 0.26 * rise
        var top = c
        top.opacity = min(1, (1 - open) * 6)
        top.translateBy(x: 100 * (1 - narrow), y: 8 * rise - lift)
        top.scaleBy(x: narrow, y: 1)
        top.clip(to: Path { p in
            p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 130 - 36 * rise)] + zigzag.map { CGPoint(x: $0.x, y: $0.y - 36 * rise) } + [CGPoint(x: 200, y: 128 - 36 * rise), CGPoint(x: 200, y: 0)])
            p.closeSubpath()
        })
        paintEgg(&top)
    }
}
