import SwiftUI
import UIKit

struct ProfileView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var reminders: Reminders
    @Environment(\.openURL) private var openURL
    @State private var renaming = false
    @State private var newName = ""
    @State private var time = Date()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                header
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    stats
                    wardrobe
                    categories
                    achievements
                    reminderSettings
                    settings
                    about
                }.padding(.horizontal, Theme.Space.l)
            }
            .frame(maxWidth: Theme.maxWidth).frame(maxWidth: .infinity)
            .padding(.bottom, Theme.Space.l)
        }
        .clockBackdrop(Theme.cream)
        .onAppear { time = Calendar.current.date(bySettingHour: app.state.reminder.hour, minute: app.state.reminder.minute, second: 0, of: Date()) ?? Date() }
        .alert("Rename your bird", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let clean = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
                if !clean.isEmpty { app.update { $0.birdName = clean } }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func heading(_ t: String) -> some View { Text(t).font(.heading).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader) }

    private var header: some View {
        VStack(spacing: 6) {
            BirdView(stage: app.state.stage, mood: .idle, accessory: app.state.accessory).frame(height: 190)
            Button { newName = app.state.birdName; renaming = true } label: {
                HStack(spacing: 8) { Text(app.state.displayName).font(.hero).foregroundStyle(Theme.ink); IconView(.pencil, size: 20, color: Theme.inkSoft) }
            }.buttonStyle(.plain).accessibilityHint("Renames your bird")
            Text("\(app.state.stage.name), level \(app.state.level)").font(.bodyRound).foregroundStyle(Theme.inkSoft)
            let level = app.state.level, low = GameConfig.xpNeeded(forLevel: level), high = GameConfig.xpNeeded(forLevel: level + 1)
            ProgressTrack(value: Double(app.state.xp - low) / Double(high - low), tint: Theme.sun.face).frame(width: 220).padding(.top, 4)
            Text("\(high - app.state.xp) XP to level \(level + 1)").font(.tiny).foregroundStyle(Theme.inkSoft)
        }.frame(maxWidth: .infinity).padding(.top, Theme.Space.l)
    }

    private var stats: some View {
        HStack(alignment: .top) {
            stat("\(app.streak)", "current streak", .flame, Theme.mango.face)
            stat("\(app.state.bestStreak)", "longest streak", .star, Theme.sun.face)
            stat("\(app.state.records.count)", "phrases learned", .chat, Theme.leaf.face)
        }
    }

    private func stat(_ value: String, _ name: String, _ icon: Icon, _ color: Color) -> some View {
        VStack(spacing: 4) {
            IconView(icon, size: 28, color: color)
            Text(value).font(.hero).foregroundStyle(Theme.ink).monospacedDigit()
            Text(name).font(.tiny).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }

    private var wardrobe: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Things to wear")
            HStack(alignment: .top, spacing: 10) {
                ForEach(Accessory.allCases) { a in
                    let open = app.state.records.count >= a.phrasesNeeded, on = app.state.accessory == a
                    Button {
                        Haptics.bump()
                        withAnimation(Theme.Motion.bounce) { app.update { $0.accessory = on ? nil : a } }
                    } label: {
                        VStack(spacing: 5) {
                            BirdView(stage: max(app.state.stage, .chick), accessory: a, shadow: false)
                                .saturation(open ? 1 : 0).opacity(open ? 1 : 0.4).padding(6)
                                .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(on ? Theme.sun.face.opacity(0.45) : Theme.sunken))
                                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(on ? Theme.sun.edge : .clear, lineWidth: 2.5))
                            Text(open ? a.name : "At \(a.phrasesNeeded) phrases").font(.tiny).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                        }
                    }
                    .buttonStyle(.plain).disabled(!open).frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(open ? a.name : "\(a.name), unlocks at \(a.phrasesNeeded) phrases")
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private var categories: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Your phrases")
            ForEach(app.library.categories) { c in
                let n = app.learnedCount(in: c), look = Theme.swatch(forCategory: c.slug)
                HStack(spacing: 12) {
                    IconView(IconView.icon(forCategory: c.slug), size: 24, color: n > 0 ? look.edge : Theme.inkSoft.opacity(0.6))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(c.name).font(.small).foregroundStyle(Theme.ink); Spacer(); Text("\(n) of \(c.phrases.count)").font(.tiny).foregroundStyle(Theme.inkSoft) }
                        ProgressTrack(value: Double(n) / Double(c.phrases.count), tint: n > 0 ? look.face : .clear, height: 10)
                    }
                }.accessibilityElement().accessibilityLabel("\(c.name), \(n) of \(c.phrases.count) learned")
            }
        }
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Achievements")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)], spacing: 18) {
                ForEach(Achievement.allCases) { a in
                    let got = app.state.achievements[a] != nil
                    VStack(spacing: 8) {
                        ZStack {
                            Circle().fill(got ? Theme.sun.edge : Theme.line).offset(y: 5)
                            Circle().fill(got ? Theme.sun.face : Theme.sunken)
                            IconView(icon(a), size: 32, color: got ? Theme.sun.text : Theme.inkSoft.opacity(0.5))
                        }.frame(width: 68, height: 68)
                        Text(a.title).font(.tiny).foregroundStyle(got ? Theme.ink : Theme.inkSoft).multilineTextAlignment(.center)
                    }
                    .accessibilityElement().accessibilityLabel("\(a.title), \(got ? "earned" : "not yet earned")")
                }
            }
        }
    }

    private func icon(_ a: Achievement) -> Icon {
        switch a {
        case .firstWords: .chat
        case .threeDays, .oneWeek: .flame
        case .ten, .twentyFive, .fifty: .leaf
        case .firstCategory: .book
        case .allPhrases: .home
        }
    }

    // MARK: Settings

    private func toggle(_ title: String, _ key: WritableKeyPath<ProgressState, Bool>, after: @escaping (Bool) -> Void = { _ in }) -> some View {
        Toggle(title, isOn: Binding(get: { app.state[keyPath: key] }, set: { v in app.update { $0[keyPath: key] = v }; after(v) }))
            .font(.bodyRound).foregroundStyle(Theme.ink).tint(Theme.leaf.face).padding(.vertical, 5)
    }

    private var reminderSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Reminders")
            toggle("Daily reminder", \.reminder.enabled) { on in
                if on, reminders.status == .notDetermined { Task { _ = await reminders.askPermission(); app.scheduleReminders() } }
            }
            if app.state.reminder.enabled {
                if reminders.status == .denied {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notifications are turned off for Kalingo in iOS Settings, so reminders can't appear.").font(.small).foregroundStyle(Theme.inkSoft)
                        Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet, depth: 4, fullWidth: false))
                    }
                }
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute).font(.bodyRound).foregroundStyle(Theme.ink)
                    .onChange(of: time) { app.setReminderTime($0) }
            }
            Text("Practice days").font(.bodyRound).foregroundStyle(Theme.ink)
            HStack(spacing: 6) {
                ForEach((0..<7).map { ($0 + Calendar.current.firstWeekday - 1) % 7 + 1 }, id: \.self) { d in
                    let on = app.state.reminder.days.contains(d)
                    Button {
                        Haptics.tap()
                        app.update { s in if on, s.reminder.days.count > 1 { s.reminder.days.remove(d) } else { s.reminder.days.insert(d) } }
                    } label: {
                        Text(Calendar.current.veryShortStandaloneWeekdaySymbols[d - 1]).font(.subheading).foregroundStyle(on ? Theme.sun.text : Theme.inkSoft)
                            .frame(maxWidth: .infinity, minHeight: 44).background(Circle().fill(on ? Theme.sun.face : Theme.sunken))
                    }
                    .buttonStyle(.plain).accessibilityLabel(Calendar.current.standaloneWeekdaySymbols[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
                }
            }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Sound and motion")
            toggle("Sound effects", \.soundOn)
            toggle("Vibration", \.hapticsOn)
            toggle("Play new phrases automatically", \.autoplay)
            toggle("Calmer animations", \.calmMotion)
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Your privacy")
            Text("Everything stays on this phone. Kalingo has no account, sends nothing over the internet, and deletes each voice recording as soon as you move on.")
            heading("About the voice").padding(.top, 10)
            Text("The phrases are spoken by a computer-made Igbo voice, so tones and dialect may differ from how your family speaks. When they do, trust your family.")
        }.font(.bodyRound).foregroundStyle(Theme.inkSoft)
    }
}
