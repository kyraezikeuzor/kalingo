import SwiftUI

/// A solid shape sitting on a darker edge. Pressing pushes it down onto the edge.
struct ChunkyButtonStyle: ButtonStyle {
    var swatch: Swatch = Theme.leaf
    var radius: CGFloat = Theme.Radius.m
    var depth: CGFloat = 5
    var fullWidth = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let look = enabled ? swatch : Theme.off
        let down = configuration.isPressed && enabled
        configuration.label
            .font(.subheading)
            .multilineTextAlignment(.center)
            .foregroundStyle(look.text)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, 15)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(look.face))
            .overlay {
                if swatch == Theme.quiet || !enabled {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line, lineWidth: 2)
                }
            }
            .offset(y: down ? depth : 0)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(look.edge).offset(y: depth))
            .padding(.bottom, depth)
            .contentShape(Rectangle())
            .animation(Theme.Motion.press, value: down)
            .onChange(of: configuration.isPressed) { if $0 { Haptics.tap() } }
    }
}

struct CircleButton: View {
    let icon: Icon
    let label: String
    var swatch = Theme.leaf
    var size: CGFloat = 64
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            IconView(icon, size: size * 0.44, color: swatch.text)
        }
        .buttonStyle(RoundKeyStyle(swatch: swatch, size: size))
        .accessibilityLabel(label)
    }
}

struct RoundKeyStyle: ButtonStyle {
    let swatch: Swatch
    let size: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        let depth = size * 0.09
        configuration.label
            .frame(width: size, height: size)
            .background(Circle().fill(swatch.face))
            .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: size * 0.05).padding(size * 0.07))
            .offset(y: configuration.isPressed ? depth : 0)
            .background(Circle().fill(swatch.edge).offset(y: depth))
            .padding(.bottom, depth)
            .contentShape(Circle())
            .animation(Theme.Motion.press, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { if $0 { Haptics.tap() } }
    }
}

struct ProgressTrack: View {
    let value: Double
    var tint = Theme.leaf.face
    var height: CGFloat = 14
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.sunken)
                Capsule().fill(tint)
                    .overlay(alignment: .top) {
                        Capsule().fill(.white.opacity(0.3)).frame(height: height * 0.22).padding(.horizontal, height * 0.5).padding(.top, height * 0.2)
                    }
                    .frame(width: max(height, g.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
        .animation(Theme.Motion.settle, value: value)
        .accessibilityElement()
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
    }
}

/// Seven dots for the current week, Sunday first or as the region prefers.
struct WeekStrip: View {
    let active: Set<Day>
    let today: Day
    var practiceDays: Set<Int> = Set(1...7)

    private var days: [Day] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { today + ($0 - (today.weekday - first + 7) % 7) }
    }

    private var practiced: Int { days.filter(active.contains).count }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let done = active.contains(day)
                VStack(spacing: 5) {
                    Text(Calendar.current.veryShortStandaloneWeekdaySymbols[day.weekday - 1])
                        .font(.tiny)
                        .foregroundStyle(day == today ? Theme.ink : Theme.inkSoft)
                    ZStack {
                        Circle().fill(done ? Theme.sun.face : Theme.sunken)
                        if done { IconView(.check, size: 13, color: Theme.sun.text) }
                        if day == today && !done { Circle().strokeBorder(Theme.mango.face, lineWidth: 2.5) }
                    }
                    .frame(width: 28, height: 28)
                    .opacity(practiceDays.contains(day.weekday) || done ? 1 : 0.45)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement()
        .accessibilityLabel(practiced == 1 ? "1 day practiced this week" : "\(practiced) days practiced this week")
    }
}

struct SpeechBubble: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheading)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(BubbleShape().fill(Theme.panel).shadow(color: .black.opacity(0.08), radius: 0, y: 3))
            .padding(.bottom, 10)
    }
}

private struct BubbleShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: r, cornerRadius: 18, style: .continuous)
        p.move(to: CGPoint(x: r.midX - 10, y: r.maxY - 1))
        p.addQuadCurve(to: CGPoint(x: r.midX + 2, y: r.maxY + 11), control: CGPoint(x: r.midX - 2, y: r.maxY + 4))
        p.addQuadCurve(to: CGPoint(x: r.midX + 12, y: r.maxY - 1), control: CGPoint(x: r.midX + 10, y: r.maxY + 6))
        return p
    }
}

/// Lays children out left to right, wrapping and centering each row.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.midX - row.width / 2
            for i in row.items {
                let s = size(subviews[i], bounds.width)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - s.height) / 2), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + spacing
        }
    }
    private func size(_ v: LayoutSubview, _ width: CGFloat) -> CGSize {
        let ideal = v.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : v.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }
    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var out: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for i in subviews.indices {
            let s = size(subviews[i], width)
            if let last = out.last, last.width + spacing + s.width <= width {
                out[out.count - 1] = (last.items + [i], last.width + spacing + s.width, max(last.height, s.height))
            } else { out.append(([i], s.width, s.height)) }
        }
        return out
    }
}

/// Falling petals and seeds for celebrations.
struct ConfettiView: View {
    @Environment(\.calmMotion) private var calm
    @State private var start = Date()
    private let colors = [Theme.sun.face, Theme.mango.face, Theme.leaf.face, Theme.sky.face, Theme.clay.face]

    var body: some View {
        if !calm {
            TimelineView(.animation) { t in
                Canvas { c, size in
                    let time = t.date.timeIntervalSince(start)
                    guard time < 5 else { return }
                    for i in 0..<60 {
                        var r = SeededRandom("petal\(i)")
                        let x = Double.random(in: 0...1, using: &r), delay = Double.random(in: 0...1.2, using: &r)
                        let speed = Double.random(in: 0.28...0.5, using: &r), spin = Double.random(in: 1...4, using: &r)
                        let y = (time - delay) * speed
                        guard y > 0, y < 1.1 else { continue }
                        var p = c
                        p.translateBy(x: x * size.width + sin(time * 2 + Double(i)) * 18, y: y * size.height)
                        p.rotate(by: .radians(time * spin))
                        p.opacity = min(1, (5 - time) * 1.5)
                        p.fill(Path(ellipseIn: CGRect(x: -7, y: -4, width: 14, height: 8)), with: .color(colors[i % colors.count]))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Keeps scrolling content from sliding under the clock.
    func clockBackdrop(_ color: Color) -> some View {
        overlay(alignment: .top) { Color.clear.frame(height: 0).background(color.ignoresSafeArea(edges: .top)) }
    }
}
