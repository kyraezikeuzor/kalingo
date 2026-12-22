import SwiftUI

@main
struct KalingoApp: App {
    @StateObject private var app = AppModel()
    @StateObject private var player = SpeechPlayer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.reminders)
                .environmentObject(player)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            if app.contentProblem {
                ContentMissingView()
            } else if app.state.onboardingDone {
                MainView()
            } else {
                OnboardingView()
            }
        }
        .fullScreenCover(item: $app.session) { LessonView(session: $0) .modifier(Calm()) }
        .modifier(Calm())
        .tint(Theme.leafText)
    }

    private struct Calm: ViewModifier {
        @EnvironmentObject private var app: AppModel
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        func body(content: Content) -> some View { content.environment(\.calmMotion, reduceMotion || app.state.calmMotion) }
    }
}

private struct ContentMissingView: View {
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            BirdView(stage: .chick, mood: .encouraging).frame(height: 180)
            Text("The lessons didn't load").font(.heading).foregroundStyle(Theme.ink)
            Text("Reinstalling Kalingo should bring them back. Your progress is still saved.")
                .font(.bodyRound).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
        }.padding(Theme.Space.xl)
    }
}

struct MainView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            switch app.tab {
            case .home: HomeView()
            case .learn: LearnView()
            case .practice: PracticeView()
            case .profile: ProfileView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { TabBar(tab: $app.tab) }
    }
}

struct TabBar: View {
    @Binding var tab: AppTab
    private let items: [(AppTab, Icon, String)] = [(.home, .home, "Home"), (.learn, .path, "Learn"), (.practice, .practice, "Practice"), (.profile, .person, "Profile")]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.0) { item, icon, name in
                let on = tab == item
                Button { withAnimation(Theme.Motion.settle) { tab = item } } label: {
                    VStack(spacing: 3) {
                        IconView(icon, size: 25, color: on ? Theme.leafText : Theme.inkSoft)
                        Text(name).font(.tiny).foregroundStyle(on ? Theme.leafText : Theme.inkSoft)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(Capsule().fill(on ? Theme.leaf.face.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(6)
        .background(Capsule().fill(Theme.panel).shadow(color: .black.opacity(0.14), radius: 14, y: 5))
        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
        .frame(maxWidth: 460)
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, 4)
    }
}
