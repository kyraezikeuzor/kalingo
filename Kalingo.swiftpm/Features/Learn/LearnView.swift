import SwiftUI

/// The winding path through all phrases.
struct LearnView: View {
    @EnvironmentObject private var app: AppModel
    @State private var selected: Phrase?

    private var currentID: String? {
        if case .lesson(let p) = app.today { return p.id }
        return app.library.phrases.first { !app.isLearned($0) }?.id
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(Array(app.library.categories.enumerated()), id: \.element.id) { n, category in
                        Section {
                            CategoryPath(category: category, unit: n, currentID: currentID, select: { selected = $0 }).id(category.slug)
                        } header: {
                            CategoryHeader(category: category, unit: n + 1, learned: app.learnedCount(in: category))
                        }
                    }
                    ending
                }
                .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
            }
            .task {
                guard let currentID, let slug = app.library[currentID]?.categorySlug else { return }
                // Rows don't exist until their category is on screen, so go there first.
                scroll.scrollTo(slug, anchor: .top)
                for _ in 0..<2 {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                    scroll.scrollTo(currentID, anchor: .center)
                }
            }
        }
        .clockBackdrop(Theme.cream)
        .sheet(item: $selected) { PhraseSheet(phrase: $0, isCurrent: $0.id == currentID).presentationDetents([.medium]).presentationDragIndicator(.visible) }
    }

    private var ending: some View {
        VStack(spacing: Theme.Space.s) {
            BirdView(stage: .adult, mood: app.state.records.count == app.library.phrases.count ? .celebrating : .idle).frame(height: 150)
            Text("\(app.library.phrases.count) phrases to carry home").font(.subheading).foregroundStyle(Theme.inkSoft)
        }.padding(.vertical, Theme.Space.xl)
    }
}

private struct CategoryHeader: View {
    let category: PhraseCategory
    let unit: Int
    let learned: Int
    var body: some View {
        let look = Theme.swatch(forCategory: category.slug)
        HStack(spacing: 14) {
            IconView(IconView.icon(forCategory: category.slug), size: 34, color: look.text)
            VStack(alignment: .leading, spacing: 5) {
                Text(category.name).font(.heading).foregroundStyle(look.text)
                HStack(spacing: 8) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(look.text.opacity(0.22))
                            Capsule().fill(look.text).frame(width: g.size.width * CGFloat(learned) / CGFloat(category.phrases.count))
                        }
                    }.frame(height: 7)
                    Text("\(learned)/\(category.phrases.count)").font(.tiny).foregroundStyle(look.text).monospacedDigit()
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(look.face))
        .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(look.edge).offset(y: 5))
        .padding(.horizontal, Theme.Space.m).padding(.top, 6).padding(.bottom, 11)
        .background(LinearGradient(colors: [Theme.cream, Theme.cream, Theme.cream.opacity(0)], startPoint: .top, endPoint: .bottom))
        .accessibilityElement()
        .accessibilityLabel("\(category.name), \(learned) of \(category.phrases.count) learned")
        .accessibilityAddTraits(.isHeader)
    }
}

private struct CategoryPath: View {
    let category: PhraseCategory
    let unit: Int
    let currentID: String?
    let select: (Phrase) -> Void
    @EnvironmentObject private var app: AppModel

    /// A review stop falls in the middle of each category.
    private var middle: Int { category.phrases.count / 2 }

    var body: some View {
        VStack(spacing: 20) {
            ForEach(Array(category.phrases.enumerated()), id: \.element.id) { i, p in
                row(i, p).id(p.id)
                if i + 1 == middle { checkpoint(upTo: middle, final: false, at: i) }
            }
            checkpoint(upTo: category.phrases.count, final: true, at: category.phrases.count)
        }
        .padding(.top, 34).padding(.bottom, 40)
    }

    private func shift(_ i: Int) -> CGFloat { CGFloat(sin(Double(i + unit * 2) * 0.85)) * 82 }

    private func row(_ i: Int, _ p: Phrase) -> some View {
        let x = shift(i), isCurrent = p.id == currentID, learned = app.isLearned(p)
        return ZStack {
            if isCurrent {
                BirdView(stage: app.state.stage, accessory: app.state.accessory).frame(width: 104, height: 114).offset(x: x > 0 ? x - 132 : x + 132, y: -8)
            } else if i % 4 == 2 {
                PathDecoration(kind: (i + unit) % 3).frame(width: 78, height: 78).offset(x: x > 0 ? x - 150 : x + 150).opacity(learned ? 1 : 0.55)
            }
            VStack(spacing: 6) {
                Button { select(p) } label: {
                    IconView(learned ? .check : isCurrent ? .star : .leaf, size: 32, color: learned || isCurrent ? Theme.swatch(forCategory: category.slug).text : Theme.inkSoft.opacity(0.7))
                }
                .buttonStyle(RoundKeyStyle(swatch: learned || isCurrent ? Theme.swatch(forCategory: category.slug) : Theme.off, size: 72))
                .background { if isCurrent { Circle().stroke(Theme.swatch(forCategory: category.slug).face.opacity(0.35), lineWidth: 8).frame(width: 92, height: 92).offset(y: -2) } }
                .accessibilityLabel("\(p.english). \(learned ? "Learned" : isCurrent ? "Next phrase" : "Not yet learned")")
                if learned || isCurrent {
                    Text(learned ? p.igbo : p.english).font(.small).foregroundStyle(learned ? Theme.inkSoft : Theme.ink)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(width: 150).padding(.top, isCurrent ? 8 : 0).accessibilityHidden(true)
                }
            }.offset(x: x)
        }
        .frame(maxWidth: .infinity)
    }

    private func checkpoint(upTo n: Int, final: Bool, at i: Int) -> some View {
        let open = category.phrases.prefix(n).allSatisfy(app.isLearned)
        return VStack(spacing: 6) {
            Button { app.startPractice(.category(category.slug)) } label: {
                IconView(final ? .star : .repeatArrow, size: final ? 40 : 28, color: open ? Theme.sun.text : Theme.inkSoft.opacity(0.7))
            }
            .buttonStyle(RoundKeyStyle(swatch: open ? Theme.sun : Theme.off, size: final ? 88 : 62))
            .disabled(!open)
            .accessibilityLabel(final ? "\(category.name) finished" : "Review stop")
            .accessibilityHint(open ? "Reviews this category" : "Opens when the phrases before it are learned")
            Text(final ? (open ? "\(category.name) complete" : "Finish \(category.name)") : "Review stop").font(.small).foregroundStyle(Theme.inkSoft)
        }
        .offset(x: final ? 0 : shift(i) * 0.4)
    }
}

/// Small drawings beside the path.
struct PathDecoration: View {
    let kind: Int
    var body: some View {
        Canvas { c, s in
            c.scaleBy(x: s.width / 80, y: s.height / 80)
            func fill(_ p: Path, _ hex: UInt32) { c.fill(p, with: .color(Color(hex: hex))) }
            c.fill(Path(ellipseIn: CGRect(x: 10, y: 66, width: 60, height: 9)), with: .color(.black.opacity(0.08)))
            switch kind {
            case 0: // shade tree
                fill(Path(roundedRect: CGRect(x: 36, y: 40, width: 9, height: 31), cornerRadius: 4), 0x8A5A3A)
                for (x, y, r) in [(40.0, 26.0, 20.0), (24, 34, 14), (57, 34, 14)] { fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r * 0.9)), 0x3E9A5E) }
                fill(Path(ellipseIn: CGRect(x: 32, y: 14, width: 20, height: 12)), 0x67B872)
            case 1: // clay pot with flowers
                for (x, y, h) in [(28.0, 22.0, 0xE66A86), (41, 13, 0xFFC93C), (54, 23, 0xFF9A3D)] as [(Double, Double, UInt32)] {
                    c.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: 41, y: 44)) }, with: .color(Color(hex: 0x2F8F5B)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    for a in 0..<5 { let q = Double(a) * 1.2566; fill(Path(ellipseIn: CGRect(x: x + 6 * cos(q) - 5, y: y + 6 * sin(q) - 5, width: 10, height: 10)), h) }
                    fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)), 0x7A3B1E)
                }
                fill(Path { $0.move(to: CGPoint(x: 24, y: 42)); $0.addLine(to: CGPoint(x: 58, y: 42)); $0.addQuadCurve(to: CGPoint(x: 51, y: 71), control: CGPoint(x: 62, y: 62)); $0.addLine(to: CGPoint(x: 31, y: 71)); $0.addQuadCurve(to: CGPoint(x: 24, y: 42), control: CGPoint(x: 20, y: 62)) }, 0xC4552F)
                fill(Path(roundedRect: CGRect(x: 25, y: 51, width: 32, height: 4), cornerRadius: 2), 0xFFD9A0)
            default: // small house
                fill(Path(roundedRect: CGRect(x: 18, y: 38, width: 45, height: 33), cornerRadius: 4), 0xF1C99A)
                fill(Path { $0.move(to: CGPoint(x: 8, y: 41)); $0.addLine(to: CGPoint(x: 40, y: 13)); $0.addLine(to: CGPoint(x: 73, y: 41)); $0.closeSubpath() }, 0xA8652F)
                fill(Path(roundedRect: CGRect(x: 34, y: 50, width: 14, height: 21), cornerRadius: 6), 0x7A4326)
            }
        }.accessibilityHidden(true)
    }
}

struct PhraseSheet: View {
    let phrase: Phrase
    let isCurrent: Bool
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let learned = app.isLearned(phrase)
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                if learned {
                    Text(phrase.igbo).font(.hero).foregroundStyle(Theme.ink)
                    Text(phrase.english).font(.heading).fontWeight(.medium).foregroundStyle(Theme.inkSoft)
                    HStack(spacing: Theme.Space.l) {
                        CircleButton(icon: .speaker, label: "Play", swatch: Theme.sun, size: 72) { player.play(phrase) }
                        CircleButton(icon: .slow, label: "Play slowly", swatch: Theme.sky, size: 58) { player.play(phrase, slow: true) }
                    }.padding(.vertical, 6)
                    Button("Practice this phrase") { open { app.startPractice(.single(phrase.id)) } }.buttonStyle(ChunkyButtonStyle())
                } else if isCurrent {
                    Text(phrase.english).font(.hero).foregroundStyle(Theme.ink)
                    if app.isTodayDone {
                        Text("This one is for tomorrow. Today's phrase is already yours.").font(.bodyRound).foregroundStyle(Theme.inkSoft)
                        Button("Practice what you know") { open { app.tab = .practice } }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet))
                    } else {
                        Text("Your phrase for today").font(.bodyRound).foregroundStyle(Theme.inkSoft)
                        Button("Start today's lesson") { open { app.startToday() } }.buttonStyle(ChunkyButtonStyle())
                    }
                } else {
                    Text(phrase.english).font(.hero).foregroundStyle(Theme.ink)
                    Text("You'll reach this one soon. There's one new phrase each day, and missing a day never loses your place.").font(.bodyRound).foregroundStyle(Theme.inkSoft)
                }
            }
            .multilineTextAlignment(.center)
            .padding(Theme.Space.l).padding(.top, Theme.Space.m)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.panel.ignoresSafeArea())
        .onDisappear { player.stop() }
    }

    /// A full-screen lesson can't open until this sheet has gone.
    private func open(_ action: @escaping @MainActor () -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            action()
        }
    }
}
