import SwiftUI

enum DayPart: String, CaseIterable {
    case morning, afternoon, sunset, night
    static func at(hour: Int) -> DayPart {
        switch hour {
        case 5..<11: .morning
        case 11..<17: .afternoon
        case 17..<20: .sunset
        default: .night
        }
    }
}

/// The bird's home: sky, hills, a big shade tree and, later, a woven nest.
struct HomeScene: View {
    let part: DayPart
    var nest: Double = 0
    var golden = false
    /// Where the ground starts, as a fraction of the height.
    var horizon: CGFloat = 0.62
    /// Off where text sits on the grass.
    var flowers = true
    /// Leaves out the sun, moon, clouds and shade tree where a headline sits in the sky.
    var clearSky = false
    @Environment(\.calmMotion) private var calm

    private struct Palette { let sky: [UInt32]; let far: UInt32, mid: UInt32, near: UInt32, front: UInt32, trunk: UInt32, leaf: UInt32, leafLit: UInt32, cloud: UInt32; let cloudOpacity: Double }

    private var colors: Palette {
        if golden {
            switch part {
            case .night: return Palette(sky: [0x2B2350, 0x5A3F72], far: 0x4A3A66, mid: 0x5E4660, near: 0x6B5140, front: 0x54402F, trunk: 0x3A2A28, leaf: 0x7A5A30, leafLit: 0x94713A, cloud: 0x7C6A9C, cloudOpacity: 0.4)
            default: return Palette(sky: [0xFFD98A, 0xFFF1CF], far: 0xF2C979, mid: 0xE8AE4C, near: 0xD9953A, front: 0xBE7C2B, trunk: 0x7A4E30, leaf: 0xE59A2E, leafLit: 0xF7BA4A, cloud: 0xFFFFFF, cloudOpacity: 0.85)
            }
        }
        switch part {
        case .morning: return Palette(sky: [0x9ED9F0, 0xFFF0CF], far: 0xB9DDB4, mid: 0x8CCB8C, near: 0x5FB06E, front: 0x43955A, trunk: 0x8A5A3A, leaf: 0x3E9A5E, leafLit: 0x67B872, cloud: 0xFFFFFF, cloudOpacity: 0.95)
        case .afternoon: return Palette(sky: [0x62BDEB, 0xCDEEF7], far: 0xA5D8A8, mid: 0x74C07A, near: 0x4CA663, front: 0x358A50, trunk: 0x855536, leaf: 0x2F8F5B, leafLit: 0x55AE6C, cloud: 0xFFFFFF, cloudOpacity: 1)
        case .sunset: return Palette(sky: [0xF58C66, 0xFFD694], far: 0xD99A7C, mid: 0xA98A5C, near: 0x6F7F4A, front: 0x55683C, trunk: 0x6A4030, leaf: 0x5E6F3C, leafLit: 0x8A8A48, cloud: 0xFFE3C4, cloudOpacity: 0.85)
        case .night: return Palette(sky: [0x1B2A4E, 0x4A5F8C], far: 0x3C5676, mid: 0x2F4C5E, near: 0x254548, front: 0x1C373A, trunk: 0x2C2A33, leaf: 0x24504A, leafLit: 0x336259, cloud: 0x8FA3C9, cloudOpacity: 0.35)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm)) { t in
            Canvas { c, size in
                paint(&c, size, calm ? 40 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000))
            }
        }
        .accessibilityHidden(true)
    }

    private func paint(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let p = colors, w = s.width, h = s.height, ground = h * horizon
        // Trees keep their size on tall screens instead of growing over the text.
        let u = min(h, w * 1.2)
        func shade(_ hex: UInt32) -> GraphicsContext.Shading { .color(Color(hex: hex)) }

        c.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: p.sky.map { Color(hex: $0) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: ground)))

        if part == .night {
            for i in 0..<34 {
                var r = SeededRandom("star\(i)")
                let x = CGFloat.random(in: 0...w, using: &r), y = CGFloat.random(in: 0...ground * 0.75, using: &r), d = CGFloat.random(in: 1.5...3.4, using: &r)
                c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(0.55 + 0.35 * sin(t * 1.3 + Double(i)))))
            }
            if !clearSky {
                let m = CGRect(x: w * 0.4, y: h * 0.15, width: 48, height: 48)
                var moon = Path(ellipseIn: m)
                c.fill(Path(ellipseIn: m.insetBy(dx: -16, dy: -16)), with: .color(Color(hex: 0xFFF3CF).opacity(0.1)))
                moon = moon.subtractingCompat(CGRect(x: m.minX + 17, y: m.minY - 6, width: 48, height: 48))
                c.fill(moon, with: shade(0xFFF3CF), style: FillStyle(eoFill: false))
            }
        } else if !clearSky {
            let y = part == .sunset ? ground * 0.66 : part == .morning ? u * 0.24 : u * 0.2
            // On tall welcome screens the title sits in the middle, so the sun moves aside.
            let tall = h > w * 1.6, sun = CGPoint(x: w * (tall ? 0.16 : 0.42), y: tall ? h * 0.27 : y)
            for (r, o) in [(62.0, 0.18), (46, 0.3), (32, 1)] {
                c.fill(Path(ellipseIn: CGRect(x: sun.x - r, y: sun.y - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: part == .sunset ? 0xFFE08A : 0xFFDF6B).opacity(o)))
            }
        }

        if !clearSky { for (i, (y, k, speed)) in [(0.17, 1.0, 5.0), (0.3, 0.7, 3.2), (0.1, 0.6, 2.4)].enumerated() {
            let span = Double(w) + 200, x = CGFloat((t * speed + Double(i) * span * 0.41).truncatingRemainder(dividingBy: span)) - 100
            cloud(&c, CGPoint(x: x, y: h * y), k, Color(hex: p.cloud).opacity(p.cloudOpacity))
        } }

        hill(&c, s, ground - h * 0.10, h * 0.055, 0.6, shade(p.far))
        for (x, k) in [(0.36, 0.5), (0.45, 0.62), (0.57, 0.48)] { roundTree(&c, CGPoint(x: w * x, y: ground - h * 0.07), u * 0.11 * k, p) }
        hill(&c, s, ground - h * 0.035, h * 0.04, 2.4, shade(p.mid))
        palm(&c, CGPoint(x: w * 0.09, y: ground + h * 0.04), u * 0.32, t, p)
        hill(&c, s, ground + h * 0.03, h * 0.02, 4.1, shade(p.near))
        if !clearSky { bigTree(&c, CGSize(width: w, height: h), ground, u, t, p) }

        // Foreground grass and flowers, leaning in the breeze.
        for i in 0..<Int(w / 13) {
            var r = SeededRandom("grass\(i)")
            let x = CGFloat(i) * 13 + CGFloat.random(in: -4...4, using: &r), y = h * CGFloat.random(in: horizon + 0.07...1, using: &r)
            let l = CGFloat.random(in: 9...19, using: &r), lean = CGFloat(sin(t * 1.4 + Double(x) * 0.03)) * 3
            c.stroke(Path { g in g.move(to: CGPoint(x: x, y: y)); g.addQuadCurve(to: CGPoint(x: x + lean + 2, y: y - l), control: CGPoint(x: x, y: y - l * 0.5)) }, with: shade(p.front), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            if flowers, i % 5 == 1 {
                let f = CGPoint(x: x + 5 + lean, y: y - l * 0.6), petal: UInt32 = [0xFFF3D6, 0xFF9A6B, 0xFFD24A][i % 3]
                for a in 0..<5 {
                    let q = Double(a) * 1.2566
                    c.fill(Path(ellipseIn: CGRect(x: f.x + 4 * cos(q) - 3, y: f.y + 4 * sin(q) - 3, width: 6, height: 6)), with: .color(Color(hex: petal).opacity(part == .night ? 0.55 : 1)))
                }
                c.fill(Path(ellipseIn: CGRect(x: f.x - 2, y: f.y - 2, width: 4, height: 4)), with: shade(0xC4552F))
            }
        }

        if part == .night {
            for i in 0..<9 {
                let q = Double(i) * 1.7, x = w * (0.5 + 0.44 * sin(t * 0.17 + q)), y = h * (horizon + 0.1 * sin(t * 0.31 + q * 2))
                let glow = 0.4 + 0.6 * abs(sin(t * 0.9 + q))
                c.fill(Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12)), with: .color(Color(hex: 0xFFE27A).opacity(0.18 * glow)))
                c.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(Color(hex: 0xFFE27A).opacity(glow)))
            }
        }
    }

    private func hill(_ c: inout GraphicsContext, _ s: CGSize, _ y: CGFloat, _ height: CGFloat, _ phase: Double, _ fill: GraphicsContext.Shading) {
        c.fill(Path { p in
            p.move(to: CGPoint(x: 0, y: s.height))
            for x in stride(from: 0.0, through: s.width + 8, by: 8) {
                p.addLine(to: CGPoint(x: x, y: y + height * CGFloat(sin(Double(x) / Double(s.width) * 4.6 + phase))))
            }
            p.addLine(to: CGPoint(x: s.width, y: s.height))
        }, with: fill)
    }

    private func cloud(_ c: inout GraphicsContext, _ at: CGPoint, _ k: CGFloat, _ color: Color) {
        c.fill(Path { p in
            for (x, y, r) in [(0.0, 0.0, 17.0), (22, -9, 22), (48, -3, 18), (66, 4, 12)] as [(CGFloat, CGFloat, CGFloat)] {
                p.addEllipse(in: CGRect(x: at.x + (x - r) * k, y: at.y + (y - r) * k, width: 2 * r * k, height: 2 * r * k))
            }
            p.addRoundedRect(in: CGRect(x: at.x - 14 * k, y: at.y, width: 92 * k, height: 17 * k), cornerSize: CGSize(width: 8 * k, height: 8 * k))
        }, with: .color(color))
    }

    private func roundTree(_ c: inout GraphicsContext, _ at: CGPoint, _ k: CGFloat, _ p: Palette) {
        c.fill(Path(roundedRect: CGRect(x: at.x - k * 0.09, y: at.y - k * 0.7, width: k * 0.18, height: k * 0.8), cornerRadius: 2), with: .color(Color(hex: p.trunk).opacity(0.7)))
        c.fill(Path(ellipseIn: CGRect(x: at.x - k * 0.62, y: at.y - k * 1.35, width: k * 1.24, height: k * 0.85)), with: .color(Color(hex: p.leaf).opacity(0.75)))
    }

    private func palm(_ c: inout GraphicsContext, _ at: CGPoint, _ height: CGFloat, _ t: Double, _ p: Palette) {
        let sway = CGFloat(sin(t * 0.8)) * 4, top = CGPoint(x: at.x + height * 0.14 + sway, y: at.y - height)
        c.stroke(Path { q in q.move(to: at); q.addQuadCurve(to: top, control: CGPoint(x: at.x - height * 0.06, y: at.y - height * 0.5)) },
                 with: .color(Color(hex: p.trunk)), style: StrokeStyle(lineWidth: height * 0.055, lineCap: .round))
        for (i, a) in [-168.0, -140, -100, -62, -28, 2].enumerated() {
            var f = c
            f.translateBy(x: top.x, y: top.y)
            f.rotate(by: .degrees(a + Double(sway) * 0.7 + 1.5 * sin(t * 1.7 + Double(i))))
            let l = height * 0.4
            f.fill(Path { q in
                q.move(to: .zero)
                q.addQuadCurve(to: CGPoint(x: l, y: l * 0.24), control: CGPoint(x: l * 0.55, y: -l * 0.22))
                q.addQuadCurve(to: .zero, control: CGPoint(x: l * 0.45, y: l * 0.12))
            }, with: .color(Color(hex: i.isMultiple(of: 2) ? p.leaf : p.leafLit)))
        }
        for x in [-0.03, 0.03] as [CGFloat] { c.fill(Path(ellipseIn: CGRect(x: top.x + height * x - 4, y: top.y + 1, width: 9, height: 9)), with: .color(Color(hex: p.trunk))) }
    }

    /// Leans in from the right. The nest hangs from its long branch.
    private func bigTree(_ c: inout GraphicsContext, _ s: CGSize, _ ground: CGFloat, _ h: CGFloat, _ t: Double, _ p: Palette) {
        let w = s.width, trunk = GraphicsContext.Shading.color(Color(hex: p.trunk))
        c.fill(Path { q in
            q.move(to: CGPoint(x: w * 0.9, y: ground + h * 0.07))
            q.addCurve(to: CGPoint(x: w * 0.95, y: h * 0.1), control1: CGPoint(x: w * 0.99, y: ground - h * 0.12), control2: CGPoint(x: w * 0.93, y: h * 0.28))
            q.addLine(to: CGPoint(x: w * 1.05, y: h * 0.1))
            q.addLine(to: CGPoint(x: w * 1.08, y: ground + h * 0.08))
        }, with: trunk)
        let tip = CGPoint(x: w * 0.72, y: h * 0.215)
        c.stroke(Path { q in q.move(to: CGPoint(x: w * 0.97, y: h * 0.3)); q.addQuadCurve(to: tip, control: CGPoint(x: w * 0.86, y: h * 0.2)) }, with: trunk, style: StrokeStyle(lineWidth: 9, lineCap: .round))
        if nest > 0 { drawNest(&c, CGPoint(x: w * 0.8, y: h * 0.228), h * 0.15, t) }
        let sway = CGFloat(sin(t * 0.7)) * 2
        for (x, y, r, lit) in [(0.98, 0.05, 0.13, false), (0.86, 0.09, 0.09, false), (1.0, 0.17, 0.1, false), (0.92, 0.04, 0.085, true), (0.78, 0.13, 0.055, false), (0.995, 0.11, 0.075, true), (0.83, 0.1, 0.045, true)] as [(CGFloat, CGFloat, CGFloat, Bool)] {
            c.fill(Path(ellipseIn: CGRect(x: w * x - h * r + sway, y: h * (y - r * 0.8), width: 2 * h * r, height: 1.6 * h * r)), with: .color(Color(hex: lit ? p.leafLit : p.leaf)))
        }
    }

    private func drawNest(_ c: inout GraphicsContext, _ top: CGPoint, _ size: CGFloat, _ t: Double) {
        var n = c
        n.translateBy(x: top.x, y: top.y)
        n.rotate(by: .degrees(sin(t * 1.1) * 2.5))
        let k = size / 100
        n.scaleBy(x: k, y: k)
        let straw = Color(hex: 0xD9A441), dark = Color(hex: 0xA87428)
        n.stroke(Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 0, y: 24)) }, with: .color(dark), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        let shape = Path { p in
            p.move(to: CGPoint(x: 0, y: 14))
            p.addCurve(to: CGPoint(x: 0, y: 100), control1: CGPoint(x: 52, y: 32), control2: CGPoint(x: 44, y: 100))
            p.addCurve(to: CGPoint(x: 0, y: 14), control1: CGPoint(x: -44, y: 100), control2: CGPoint(x: -52, y: 32))
        }
        n.clip(to: shape)
        // Weaving starts at the top and works down.
        let line = 14 + 86 * nest
        n.fill(Path(CGRect(x: -50, y: 0, width: 100, height: line)), with: .color(straw))
        for i in 0..<14 {
            let y = 12 + CGFloat(i) * 8
            guard y < line else { break }
            n.stroke(Path { p in p.move(to: CGPoint(x: -45, y: y)); p.addQuadCurve(to: CGPoint(x: 45, y: y + (i.isMultiple(of: 2) ? 8 : -5)), control: CGPoint(x: 0, y: y + 13)) }, with: .color(dark.opacity(0.75)), lineWidth: 2.6)
        }
        if nest > 0.6 { n.fill(Path(ellipseIn: CGRect(x: -13, y: 54, width: 27, height: 25)), with: .color(Color(hex: 0x4A3120))) }
    }
}

private extension Path {
    /// A crescent: this circle with another circle's overlap removed (Path.subtracting needs iOS 17).
    func subtractingCompat(_ cut: CGRect) -> Path {
        Path(cgPath.subtracting(CGPath(ellipseIn: cut, transform: nil)))
    }
}
