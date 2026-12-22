import SwiftUI

/// After the daily lesson. The first time, the egg hatches before anything else appears.
struct CelebrationView: View {
    let phrase: Phrase
    let reward: LessonReward
    let close: () -> Void
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @Environment(\.calmMotion) private var calm
    @State private var hatch = 0.0
    @State private var revealed = false

    private var title: String {
        if reward.hatched { return "\(app.state.displayName) hatched!" }
        return reward.milestone?.message(app.state.displayName) ?? "One more phrase is yours"
    }

    var body: some View {
        ZStack {
            HomeScene(part: .morning, nest: reward.hatched ? 0 : Milestone.nestProgress(phrases: app.state.records.count),
                      golden: app.state.records.count >= Milestone.newHome.rawValue, horizon: 0.42).ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Group {
                    if reward.hatched, !calm { HatchView(progress: hatch) }
                    else { BirdView(stage: reward.stageAfter, mood: reward.milestone == .firstFlight ? .flying : .celebrating, accessory: app.state.accessory) }
                }
                .frame(maxHeight: revealed ? 230 : 330)
                .padding(.bottom, Theme.Space.m)
                if revealed { details.transition(.move(edge: .bottom)) } else { Spacer(minLength: 0) }
            }
            if revealed { ConfettiView().ignoresSafeArea() }
        }
        .task { await perform() }
    }

    private func perform() async {
        if reward.hatched, !calm {
            for i in 0..<4 {
                try? await Task.sleep(nanoseconds: i == 0 ? 700_000_000 : 520_000_000)
                Chimes.shared.play(.crack)
                Haptics.bump()
                withAnimation(.easeOut(duration: 0.4)) { hatch = 0.15 + 0.15 * Double(i) }
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
            Chimes.shared.play(.celebrate)
            withAnimation(.easeInOut(duration: 1.3)) { hatch = 1 }
            try? await Task.sleep(nanoseconds: 1_900_000_000)
        }
        Haptics.success()
        withAnimation(Theme.Motion.settle) {
            revealed = true
            if hatch > 0 { hatch = 2 }
        }
    }

    private var details: some View {
        VStack(spacing: Theme.Space.m) {
            Text(title).font(.hero).foregroundStyle(Theme.ink).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            HStack(spacing: 14) {
                CircleButton(icon: .speaker, label: "Play \(phrase.igbo)", swatch: Theme.sun, size: 50) { player.play(phrase) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(phrase.igbo).font(.heading).foregroundStyle(Theme.ink)
                    Text(phrase.english).font(.bodyRound).foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                fact("+\(reward.xp)", "XP", .star, Theme.sun.face)
                fact("\(reward.streak)", "day streak", .flame, Theme.mango.face)
                fact("\(reward.levelAfter)", reward.levelAfter > reward.levelBefore ? "level up!" : "level", .leaf, Theme.leaf.face)
            }
            ForEach(reward.achievements) { a in
                HStack(spacing: 8) { IconView(.star, size: 18, color: Theme.mangoText); Text("Achievement: \(a.title)") }.font(.small).foregroundStyle(Theme.mangoText)
            }
            if let c = reward.finishedCategory { Text("You finished \(c)!").font(.subheading).foregroundStyle(Theme.leafText) }
            if reward.hatched || app.state.records.count.isMultiple(of: 3) {
                Text("Try saying this to someone in your family today.").font(.bodyRound).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
            }
            Button("Take \(app.state.displayName) home", action: close).buttonStyle(ChunkyButtonStyle())
        }
        .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.m)
        .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
        .background(TopRounded(radius: Theme.Radius.l).fill(Theme.panel).ignoresSafeArea())
    }

    private func fact(_ value: String, _ name: String, _ icon: Icon, _ color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) { IconView(icon, size: 22, color: color); Text(value).font(.heading).foregroundStyle(Theme.ink).monospacedDigit() }
            Text(name).font(.tiny).foregroundStyle(Theme.inkSoft)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

struct PracticeDoneView: View {
    let right: Int
    let total: Int
    let xp: Int
    let close: () -> Void
    @EnvironmentObject private var app: AppModel

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Spacer()
            BirdView(stage: app.state.stage, mood: .celebrating, accessory: app.state.accessory).frame(maxHeight: 260)
            VStack(spacing: 8) {
                Text("Good practice!").font(.hero).foregroundStyle(Theme.ink)
                if total > 0 { Text("You remembered \(right) of \(total) first time.").font(.bodyRound).foregroundStyle(Theme.inkSoft) }
                Text(xp > 0 ? "+\(xp) XP" : "You can practice as much as you like.").font(.subheading).foregroundStyle(Theme.mangoText)
            }.multilineTextAlignment(.center)
            Spacer()
            Button("Done", action: close).buttonStyle(ChunkyButtonStyle())
        }
        .padding(Theme.Space.l).frame(maxWidth: Theme.maxWidth)
    }
}
