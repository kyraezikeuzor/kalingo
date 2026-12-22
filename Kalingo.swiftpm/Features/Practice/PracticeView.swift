import SwiftUI

struct PracticeView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer

    private func count(_ mode: PracticeMode) -> Int { app.planner.phrases(for: mode, state: app.state, on: app.now.day).count }

    var body: some View {
        if app.state.records.isEmpty { empty } else { content }
    }

    private var empty: some View {
        VStack(spacing: Theme.Space.m) {
            Spacer()
            BirdView(stage: app.state.stage).frame(maxHeight: 220)
            Text("Nothing to practice yet").font(.hero).foregroundStyle(Theme.ink)
            Text("Learn your first phrase and it will be here whenever you want it.").font(.bodyRound).foregroundStyle(Theme.inkSoft)
            Button("Start today's lesson") { app.startToday() }.buttonStyle(ChunkyButtonStyle()).padding(.top, Theme.Space.s)
            Spacer()
        }
        .multilineTextAlignment(.center).padding(Theme.Space.l).frame(maxWidth: Theme.maxWidth, alignment: .leading)
    }

    private var content: some View {
        let due = ReviewScheduler.dueCount(app.state, on: app.now.day)
        return ScrollView(showsIndicators: false) {
            VStack(spacing: Theme.Space.l) {
                VStack(spacing: Theme.Space.m) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(due > 0 ? "\(due) \(due == 1 ? "phrase" : "phrases") to refresh" : "All fresh in your mind").font(.hero).foregroundStyle(Theme.sky.text).fixedSize(horizontal: false, vertical: true)
                            Text(due > 0 ? "A quick review keeps them close." : "You can still practice any time.").font(.bodyRound).foregroundStyle(Theme.sky.text)
                        }
                        Spacer(minLength: 0)
                        BirdView(stage: app.state.stage, mood: .listening, accessory: app.state.accessory, shadow: false).frame(width: 104, height: 114)
                    }
                    Button(due > 0 ? "Start review" : "Mixed practice") { app.startPractice(.mixed) }.buttonStyle(ChunkyButtonStyle(swatch: Swatch(face: .white, edge: Theme.sky.edge, text: Theme.sky.text)))
                }
                .padding(Theme.Space.l).padding(.top, 60)
                .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous).fill(Theme.sky.face))
                .padding(.top, -60)

                VStack(spacing: 0) {
                    row(.listenRepeat, .speaker, "Listen and repeat", "Hear it, then say it")
                    row(.translate, .chat, "Translation", "English to Igbo")
                    row(.speaking, .mic, "Speaking", "Record and compare")
                    row(.weekly, .calendar, "This week", "\(count(.weekly)) learned in seven days")
                    row(.needsPractice, .hint, "Needs more practice", count(.needsPractice) == 0 ? "Nothing here right now" : "\(count(.needsPractice)) to look at again")
                }.padding(.horizontal, Theme.Space.l).frame(maxWidth: Theme.maxWidth, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Recently learned").font(.heading).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                    ForEach(app.planner.phrases(for: .recent, state: app.state, on: app.now.day).prefix(5)) { p in
                        Button { player.toggle(p) } label: {
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.igbo).font(.subheading).foregroundStyle(Theme.ink)
                                    Text(p.english).font(.small).foregroundStyle(Theme.inkSoft)
                                }.multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                IconView(player.isPlaying(p) ? .stop : .speaker, size: 24, color: Theme.mangoText)
                            }.padding(.vertical, 11).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint("Plays the phrase")
                    }
                }.padding(.horizontal, Theme.Space.l).frame(maxWidth: Theme.maxWidth, alignment: .leading)

                VStack(alignment: .leading, spacing: 12) {
                    Text("By category").font(.heading).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                    FlowLayout(spacing: 10) {
                        ForEach(app.library.categories.filter { app.learnedCount(in: $0) > 0 }) { c in
                            let look = Theme.swatch(forCategory: c.slug)
                            Button { app.startPractice(.category(c.slug)) } label: {
                                HStack(spacing: 9) { IconView(IconView.icon(forCategory: c.slug), size: 22, color: look.text); Text(c.name) }
                            }.buttonStyle(ChunkyButtonStyle(swatch: look, depth: 4, fullWidth: false))
                        }
                    }
                }.padding(.horizontal, Theme.Space.l).frame(maxWidth: Theme.maxWidth, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, Theme.Space.l)
        }
        .clockBackdrop(Theme.sky.face)
        .background(alignment: .top) { Theme.sky.face.frame(height: 120).ignoresSafeArea(edges: .top) }
    }

    private func row(_ mode: PracticeMode, _ icon: Icon, _ title: String, _ detail: String) -> some View {
        let empty = count(mode) == 0
        return Button { app.startPractice(mode) } label: {
            HStack(spacing: 16) {
                IconView(icon, size: 28, color: empty ? Theme.inkSoft.opacity(0.5) : Theme.leafText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheading).foregroundStyle(empty ? Theme.inkSoft : Theme.ink)
                    Text(detail).font(.small).foregroundStyle(Theme.inkSoft)
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !empty { IconView(.arrow, size: 20, color: Theme.inkSoft) }
            }.padding(.vertical, 13).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(empty)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1.5) }
    }
}
