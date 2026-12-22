import SwiftUI

/// The app's own icon set, drawn on a 24-point grid with soft, heavy strokes.
enum Icon: String, CaseIterable {
    case home, path, practice, person, check, close, speaker, slow, mic, stop, play, flame, star
    case wave, family, heart, chat, book, basket, drum, plane, bell, lock, hint, repeatArrow, arrow, calendar, pencil, leaf, backspace
}

struct IconView: View {
    let icon: Icon
    var size: CGFloat
    var color: Color
    init(_ icon: Icon, size: CGFloat = 24, color: Color = Theme.ink) { self.icon = icon; self.size = size; self.color = color }

    var body: some View {
        Canvas { c, s in
            c.scaleBy(x: s.width / 24, y: s.height / 24)
            draw(&c, .color(color))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(_ c: inout GraphicsContext, _ ink: GraphicsContext.Shading) {
        let pen = StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
        func line(_ points: [(CGFloat, CGFloat)], close: Bool = false, _ style: StrokeStyle? = nil) {
            var p = Path()
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if close { p.closeSubpath() }
            c.stroke(p, with: ink, style: style ?? pen)
        }
        func solid(_ points: [(CGFloat, CGFloat)]) {
            var p = Path()
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
            c.fill(p, with: ink)
            c.stroke(p, with: ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: ink) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) { c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous), with: ink) }
        func outline(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) { c.stroke(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous), with: ink, style: pen) }
        func arc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: Double, _ b: Double) {
            var p = Path()
            p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(a), endAngle: .degrees(b), clockwise: false)
            c.stroke(p, with: ink, style: pen)
        }
        func curve(_ build: (inout Path) -> Void, fill: Bool = true) {
            var p = Path()
            build(&p)
            if fill { c.fill(p, with: ink) } else { c.stroke(p, with: ink, style: pen) }
        }
        func clear(_ draw: (inout GraphicsContext) -> Void) {
            var cut = c
            cut.blendMode = .destinationOut
            draw(&cut)
        }

        switch icon {
        case .home: // a birdhouse
            solid([(12, 3), (22, 11.5), (2, 11.5)])
            box(4.5, 11, 15, 10.5, 3)
            clear { $0.fill(Path(ellipseIn: CGRect(x: 9, y: 11.8, width: 6, height: 6)), with: .color(.black)) }
        case .path:
            curve({ p in
                p.move(to: CGPoint(x: 6, y: 20))
                p.addCurve(to: CGPoint(x: 18, y: 4), control1: CGPoint(x: 26, y: 18), control2: CGPoint(x: -4, y: 7))
            }, fill: false)
            dot(6, 20, 3); dot(18, 4, 3)
        case .practice:
            arc(12, 13, 8, 180, 360)
            box(2, 12, 5.5, 9, 2.6); box(16.5, 12, 5.5, 9, 2.6)
        case .person:
            dot(12, 7.5, 4.8)
            curve { p in
                p.move(to: CGPoint(x: 3, y: 21.5))
                p.addCurve(to: CGPoint(x: 21, y: 21.5), control1: CGPoint(x: 4, y: 11.5), control2: CGPoint(x: 20, y: 11.5))
            }
        case .check: line([(5, 12.5), (10, 17.5), (19.5, 7)], StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        case .close: line([(6, 6), (18, 18)]); line([(18, 6), (6, 18)])
        case .speaker:
            solid([(3.5, 9.5), (7, 9.5), (12, 5), (12, 19), (7, 14.5), (3.5, 14.5)])
            arc(12.5, 12, 4, -45, 45); arc(12.5, 12, 8.5, -42, 42)
        case .slow: // a tortoise
            curve { p in
                p.move(to: CGPoint(x: 2.5, y: 16))
                p.addCurve(to: CGPoint(x: 16.5, y: 16), control1: CGPoint(x: 3, y: 5), control2: CGPoint(x: 16, y: 5))
            }
            box(4, 14.5, 3.4, 5.5, 1.6); box(11.5, 14.5, 3.4, 5.5, 1.6)
            dot(19.3, 12.2, 2.9); line([(16, 15), (18.6, 13.5)])
        case .mic:
            box(8, 2, 8, 12.5, 4)
            arc(12, 11, 7.2, 0, 180); line([(12, 18.4), (12, 21.5)])
        case .stop: box(5.5, 5.5, 13, 13, 3.5)
        case .play: solid([(8, 5.5), (19, 12), (8, 18.5)])
        case .flame:
            curve { p in
                p.move(to: CGPoint(x: 13, y: 1.5))
                p.addCurve(to: CGPoint(x: 20, y: 14.5), control1: CGPoint(x: 13.5, y: 6.5), control2: CGPoint(x: 20, y: 8.5))
                p.addCurve(to: CGPoint(x: 12, y: 22.5), control1: CGPoint(x: 20, y: 19.5), control2: CGPoint(x: 16.5, y: 22.5))
                p.addCurve(to: CGPoint(x: 4, y: 14.5), control1: CGPoint(x: 7.5, y: 22.5), control2: CGPoint(x: 4, y: 19.5))
                p.addCurve(to: CGPoint(x: 7.5, y: 7.5), control1: CGPoint(x: 4, y: 11.5), control2: CGPoint(x: 5.5, y: 9.5))
                p.addCurve(to: CGPoint(x: 13, y: 1.5), control1: CGPoint(x: 9.5, y: 11.5), control2: CGPoint(x: 13.5, y: 6.5))
            }
        case .star:
            solid((0..<10).map { i in
                let r: CGFloat = i.isMultiple(of: 2) ? 9.2 : 4.6, a = CGFloat(i) * .pi / 5 - .pi / 2
                return (12 + r * cos(a), 12.6 + r * sin(a))
            })
        case .wave:
            box(7.2, 10.5, 11.5, 10.5, 5)
            for (x, y) in [(8.6, 6.0), (11.6, 3.6), (14.6, 4.0), (17.3, 6.4)] as [(CGFloat, CGFloat)] { line([(x, y), (x, 13)]) }
            line([(4.2, 12.5), (8.5, 17)])
        case .family:
            dot(7.5, 7, 3.6); dot(17, 9, 2.8)
            curve { p in p.move(to: CGPoint(x: 1, y: 21)); p.addCurve(to: CGPoint(x: 14, y: 21), control1: CGPoint(x: 1.5, y: 10), control2: CGPoint(x: 13.5, y: 10)) }
            curve { p in p.move(to: CGPoint(x: 14.8, y: 21)); p.addCurve(to: CGPoint(x: 23, y: 21), control1: CGPoint(x: 14, y: 11), control2: CGPoint(x: 22.7, y: 11)) }
        case .heart:
            curve { p in
                p.move(to: CGPoint(x: 12, y: 21))
                p.addCurve(to: CGPoint(x: 12, y: 7), control1: CGPoint(x: -4, y: 11), control2: CGPoint(x: 6, y: -1))
                p.addCurve(to: CGPoint(x: 12, y: 21), control1: CGPoint(x: 18, y: -1), control2: CGPoint(x: 28, y: 11))
            }
        case .chat:
            box(2.5, 4, 19, 13, 6); solid([(7, 15), (7, 20.5), (13, 16)])
            clear { g in for x in [8, 12, 16] as [CGFloat] { g.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: 9.2, width: 2.6, height: 2.6)), with: .color(.black)) } }
        case .book:
            solid([(3, 5), (11, 7), (11, 20), (3, 18)]); solid([(21, 5), (13, 7), (13, 20), (21, 18)])
        case .basket:
            arc(12, 11, 7, 180, 360); solid([(3, 11), (21, 11), (18.5, 20.5), (5.5, 20.5)])
        case .drum:
            solid([(4, 6), (20, 6), (15, 14), (17, 21), (7, 21), (9, 14)])
        case .plane:
            solid([(2.5, 13), (21, 4), (14.5, 20.5), (11, 14.5)])
        case .bell:
            curve { p in
                p.move(to: CGPoint(x: 3.5, y: 18))
                p.addCurve(to: CGPoint(x: 12, y: 3), control1: CGPoint(x: 7.5, y: 14), control2: CGPoint(x: 3.5, y: 3))
                p.addCurve(to: CGPoint(x: 20.5, y: 18), control1: CGPoint(x: 20.5, y: 3), control2: CGPoint(x: 16.5, y: 14))
            }
            dot(12, 20, 2.4)
        case .lock: arc(12, 9.5, 4.5, 180, 360); box(4.5, 10, 15, 11.5, 4)
        case .hint:
            dot(12, 9.5, 7); box(8.5, 14, 7, 5, 1.5); line([(10.5, 21.5), (13.5, 21.5)], StrokeStyle(lineWidth: 2, lineCap: .round))
        case .repeatArrow:
            arc(12, 12, 7.5, -30, 250); solid([(16, 9.5), (21.5, 9.5), (20, 4.5)])
        case .arrow: line([(4.5, 12), (19, 12)]); line([(13, 6), (19, 12), (13, 18)])
        case .calendar:
            outline(4, 5.5, 16, 15, 4); line([(4.5, 10.5), (19.5, 10.5)]); line([(8.5, 3), (8.5, 6)]); line([(15.5, 3), (15.5, 6)])
        case .pencil: solid([(4.5, 19.5), (6, 14), (16.5, 3.5), (20.5, 7.5), (10, 18)])
        case .leaf:
            curve { p in
                p.move(to: CGPoint(x: 4, y: 20))
                p.addCurve(to: CGPoint(x: 21, y: 3), control1: CGPoint(x: 1, y: 6), control2: CGPoint(x: 12, y: 3))
                p.addCurve(to: CGPoint(x: 4, y: 20), control1: CGPoint(x: 21, y: 13), control2: CGPoint(x: 16, y: 23))
            }
        case .backspace: line([(10, 6), (4, 12), (10, 18)]); line([(5, 12), (20, 12)])
        }
    }

    static func icon(forCategory slug: String) -> Icon {
        switch slug {
        case "greetings": .wave
        case "family": .family
        case "parents": .heart
        case "everyday_conversations": .chat
        case "school": .book
        case "work": .basket
        case "parties": .drum
        default: .plane
        }
    }
}
