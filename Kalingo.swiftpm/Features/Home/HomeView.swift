import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @State private var reaction: BirdMood?
    @State private var bubble: String?
    @State private var reactionTask: Task<Void, Never>?

    private var part: DayPart { .at(hour: app.now.hour) }
    private var learned: Int { app.state.records.count }

    var body: some View {
        GeometryReader { g in
            let sceneHeight = max(300, min(g.size.height * 0.56, 560))
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    scene.frame(height: sceneHeight)
                    panel
                        .frame(maxWidth: Theme.maxWidth)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: g.size.height - sceneHeight + 52 + g.safeAreaInsets.bottom, alignment: .top)
                        .background(TopRounded(radius: Theme.Radius.l).fill(Theme.panel))
                        .padding(.top, -52)
                }
                .padding(.top, -g.safeAreaInsets.top)
            }
        }
        .background(Theme.panel.ignoresSafeArea(edges: .bottom))
    }

    // MARK: Scene

    private var mood: BirdMood {
        if let reaction { return reaction }
        if player.playing != nil { return .listening }
        return part == .night && app.isTodayDone ? .sleeping : .idle
    }

    private var scene: some View {
        ZStack(alignment: .top) {
            HomeScene(part: part, nest: Milestone.nestProgress(phrases: learned), golden: learned >= Milestone.newHome.rawValue)
            VStack(spacing: 0) {
                HStack {
                    streakPill
                    Spacer()
                }
                Spacer(minLength: 0)
                ZStack(alignment: .bottom) {
                    Button(action: poke) {
                        BirdView(stage: app.state.stage, mood: mood, accessory: app.state.accessory)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(app.state.displayName), \(app.state.stage.name)")
                    .accessibilityHint("Plays with your bird")
                    .frame(maxHeight: 210)
                }
                .overlay(alignment: .top) {
                    if let bubble {
                        SpeechBubble(text: bubble).fixedSize().offset(y: -46).transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 68)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.top, 62)
        }
        .clipped()
    }

    private var streakPill: some View {
        HStack(spacing: 7) {
            IconView(.flame, size: 22, color: app.streak > 0 ? Theme.mango.face : Theme.inkSoft.opacity(0.6))
            Text("\(app.streak)").font(.subheading).foregroundStyle(Theme.ink).monospacedDigit()
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Capsule().fill(Theme.panel))
        .accessibilityElement()
        .accessibilityLabel(app.streak == 1 ? "1 day streak" : "\(app.streak) day streak")
    }

    private func poke() {
        Haptics.bump()
        let stage = app.state.stage
        let options: [(BirdMood, String)] = stage == .egg ? [(.happy, "Something's moving in there!")] : [
            (.happy, "Hee hee!"),
            (.celebrating, "I like it when you visit."),
            (.talking, app.todaysPhrase.flatMap { app.isLearned($0) ? "\($0.igbo)!" : nil } ?? "What will we learn today?"),
            stage >= .young ? (.flying, "Look at me go!") : (.encouraging, "I'm growing!"),
        ]
        let pick = options.filter { $0.1 != bubble }.randomElement() ?? options[0]
        reactionTask?.cancel()
        withAnimation(Theme.Motion.bounce) { reaction = pick.0; bubble = pick.1 }
        reactionTask = Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.Motion.settle) { reaction = nil; bubble = nil }
        }
    }

    // MARK: Panel

    private var panel: some View {
        VStack(spacing: Theme.Space.l) {
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(app.state.displayName).font(.hero).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer()
                    Text("Level \(app.state.level)").font(.subheading).foregroundStyle(Theme.mangoText)
                }
                growth
            }
            today
            WeekStrip(active: app.state.activeDays, today: app.now.day, practiceDays: app.state.reminder.days)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.l)
        .padding(.bottom, Theme.Space.l)
    }

    @ViewBuilder private var growth: some View {
        if let next = Milestone.next(after: learned) {
            let last = Milestone.allCases.last { $0.rawValue <= learned }?.rawValue ?? 0
            let left = next.rawValue - learned
            ProgressTrack(value: Double(learned - last) / Double(next.rawValue - last), tint: Theme.sun.face)
                .accessibilityLabel("Growth")
            HStack {
                Text(app.state.stage.name)
                Spacer()
                Text("\(next.upcoming) in \(left) \(left == 1 ? "phrase" : "phrases")")
            }
            .font(.small).foregroundStyle(Theme.inkSoft)
        } else {
            Text("Every phrase learned. This grove is yours.").font(.small).foregroundStyle(Theme.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var today: some View {
        switch app.today {
        case .lesson(let p):
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Today, learn to say").font(.small).foregroundStyle(Theme.inkSoft)
                    Text(p.english).font(.heading).foregroundStyle(Theme.ink)
                }
                .accessibilityElement(children: .combine)
                Button("Start today's lesson") { app.startToday() }.buttonStyle(ChunkyButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .done(let p):
            VStack(spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            IconView(.check, size: 16, color: Theme.leafText)
                            Text("Learned today").font(.small).foregroundStyle(Theme.leafText)
                        }
                        Text(p.igbo).font(.heading).foregroundStyle(Theme.ink)
                        Text(p.english).font(.bodyRound).foregroundStyle(Theme.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    CircleButton(icon: .speaker, label: "Play \(p.igbo)", swatch: Theme.sun, size: 56) { player.toggle(p) }
                }
                Button("Practice what you know") { app.tab = .practice }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet))
            }
        case .review(let phrases):
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Today's review: \(phrases.count) phrases").font(.heading).foregroundStyle(Theme.ink)
                Button("Start today's review") { app.startToday() }.buttonStyle(ChunkyButtonStyle())
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .reviewDone:
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Review done. See you tomorrow!").font(.heading).foregroundStyle(Theme.ink)
                Button("Keep practicing") { app.tab = .practice }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet))
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct TopRounded: Shape {
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + radius), cornerRadius: radius, style: .continuous)
    }
}
