import SwiftUI

/// One question per screen. Every answer is saved as it is given, so closing the app loses nothing.
struct OnboardingView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var reminders: Reminders
    @State private var name = ""
    @State private var time = Date()
    @State private var forward = true
    @FocusState private var naming: Bool

    private enum Step: Int, CaseIterable { case welcome, reason, experience, origin, days, time, name, reminders, begin }
    private var step: Step { Step(rawValue: app.state.onboardingStep) ?? .welcome }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome { topBar }
            ZStack {
                content
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.m)
                .frame(maxWidth: Theme.maxWidth)
        }
        .background {
            if step == .welcome { HomeScene(part: .morning, horizon: 0.5, flowers: false).ignoresSafeArea() }
        }
        .onAppear {
            name = app.state.birdName.isEmpty ? "Kal" : app.state.birdName
            time = Calendar.current.date(bySettingHour: app.state.reminder.hour, minute: app.state.reminder.minute, second: 0, of: Date()) ?? Date()
        }
    }

    private func go(_ delta: Int) {
        forward = delta > 0
        naming = false
        withAnimation(Theme.Motion.settle) { app.update { $0.onboardingStep = max(0, min($0.onboardingStep + delta, Step.allCases.count - 1)) } }
    }

    private var topBar: some View {
        HStack(spacing: Theme.Space.m) {
            Button { go(-1) } label: { IconView(.arrow, size: 26, color: Theme.inkSoft).rotationEffect(.degrees(180)).frame(width: 44, height: 44) }
                .accessibilityLabel("Back")
            ProgressTrack(value: Double(step.rawValue) / Double(Step.allCases.count - 1)).accessibilityLabel("Setup progress")
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.top, 4)
        .frame(maxWidth: Theme.maxWidth)
    }

    // MARK: Screens

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text("Kalingo").font(.system(size: 54, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x3B2F2A))
                    Text("One phrase a day.").font(.heading).foregroundStyle(Color(hex: 0x5A4A3F))
                }
                .padding(.top, 48)
                Spacer(minLength: 20)
                BirdView(stage: .egg).frame(maxHeight: 280)
                Text("Learn Igbo a little at a time,\nand raise a small bird along the way.")
                    .font(.subheading).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.top, Theme.Space.l)
                    .shadow(color: .black.opacity(0.35), radius: 6)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, Theme.Space.l)
        case .reason:
            question("Why do you want to learn Igbo?") {
                ForEach(LearningReason.allCases, id: \.self) { r in
                    ChoiceRow(text: r.rawValue, icon: icon(r), selected: app.state.reason == r) { app.update { $0.reason = r } }
                }
            }
        case .experience:
            question("How much Igbo do you know?") {
                ForEach(IgboExperience.allCases, id: \.self) { e in
                    ChoiceRow(text: e.rawValue, selected: app.state.experience == e) { app.update { $0.experience = e } }
                }
            }
        case .origin:
            question("Where is your family from?", detail: "Igbo sounds a little different from place to place. This stays on your phone.") {
                FlowLayout(spacing: 10) {
                    ForEach(["Abia", "Anambra", "Delta", "Ebonyi", "Enugu", "Imo", "Rivers", "Somewhere else"], id: \.self) { place in
                        let on = app.state.origin == place
                        Button(place) { app.update { $0.origin = on ? "" : place } }
                            .buttonStyle(ChunkyButtonStyle(swatch: on ? Theme.sun : Theme.quiet, depth: 4, fullWidth: false))
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        case .days:
            question("Which days will you practice?", detail: "Days off never break your streak.") { DayPicker() }
        case .time:
            question("When should we meet?", detail: "Pick a time that's usually calm. It takes about three minutes.") {
                Toggle("Remind me", isOn: Binding(get: { app.state.reminder.enabled }, set: { on in app.update { $0.reminder.enabled = on } }))
                    .font(.subheading).foregroundStyle(Theme.ink).tint(Theme.leaf.face)
                    .padding(Theme.Space.m)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.panel))
                DatePicker("Reminder time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                    .opacity(app.state.reminder.enabled ? 1 : 0.35)
                    .disabled(!app.state.reminder.enabled)
                    .onChange(of: time) { app.setReminderTime($0) }
            }
        case .name:
            question("Who's in there?", detail: "Give your bird a name. You can change it later.") {
                BirdView(stage: .egg, mood: naming ? .happy : .idle).frame(height: 200).frame(maxWidth: .infinity)
                TextField("Bird's name", text: $name)
                    .font(.heading).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                    .focused($naming).submitLabel(.done).autocorrectionDisabled()
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).strokeBorder(naming ? Theme.leaf.face : Theme.line, lineWidth: 2))
                    .onChange(of: name) { if $0.count > 16 { name = String($0.prefix(16)) } }
            }
        case .reminders:
            question(app.state.reminder.enabled ? "Can \(app.state.displayName) call you?" : "No reminders, no problem",
                     detail: app.state.reminder.enabled
                        ? "You'll get one short note at \(timeText) on your practice days, and none once you've learned that day's phrase."
                        : "You can switch them on any time from your profile.") {
                if app.state.reminder.enabled {
                    HStack(alignment: .top, spacing: 12) {
                        BirdView(stage: .egg, shadow: false).frame(width: 46, height: 50)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.state.displayName).font(.subheading).foregroundStyle(Theme.ink)
                            Text("I've got a new phrase for us today!").font(.bodyRound).foregroundStyle(Theme.ink)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(Theme.Space.m)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.panel).shadow(color: .black.opacity(0.08), radius: 10, y: 4))
                    if reminders.status == .denied {
                        Text("Notifications are off for Kalingo in iOS Settings. You can still learn every day without them.")
                            .font(.small).foregroundStyle(Theme.inkSoft)
                    }
                }
            }
        case .begin:
            question("Let's learn your first phrase", detail: "\(app.state.displayName) can hear you from inside the shell. Finish the lesson to help it hatch.") {
                BirdView(stage: .egg, mood: .happy).frame(height: 260).frame(maxWidth: .infinity)
            }
        }
    }

    private func question<C: View>(_ title: String, detail: String? = nil, @ViewBuilder _ body: () -> C) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.hero).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let detail { Text(detail).font(.bodyRound).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true) }
                Spacer().frame(height: 8)
                body()
            }
            .frame(maxWidth: Theme.maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.l)
            .padding(.bottom, Theme.Space.m)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Buttons

    @ViewBuilder private var footer: some View {
        switch step {
        case .welcome: next("Get started", swatch: Theme.sun)
        case .reason: next("Continue", ready: app.state.reason != nil)
        case .experience: next("Continue", ready: app.state.experience != nil)
        case .origin: next(app.state.origin.isEmpty ? "Skip" : "Continue", swatch: app.state.origin.isEmpty ? Theme.quiet : Theme.leaf)
        case .days, .time: next("Continue")
        case .name:
            let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            Button("That's the one") { app.update { $0.birdName = clean }; go(1) }.buttonStyle(ChunkyButtonStyle()).disabled(clean.isEmpty)
        case .reminders:
            if app.state.reminder.enabled, reminders.status == .notDetermined {
                VStack(spacing: 4) {
                    Button("Turn on reminders") { Task { _ = await reminders.askPermission(); go(1) } }.buttonStyle(ChunkyButtonStyle())
                    Button("Not now") { app.update { $0.reminder.enabled = false }; go(1) }
                        .font(.subheading).foregroundStyle(Theme.inkSoft).frame(minHeight: 44)
                }
            } else { next("Continue") }
        case .begin:
            Button("Start my first lesson") {
                app.update { $0.onboardingDone = true }
                app.refresh()
                app.startToday()
            }.buttonStyle(ChunkyButtonStyle())
        }
    }

    private func next(_ title: String, ready: Bool = true, swatch: Swatch = Theme.leaf) -> some View {
        Button(title) { go(1) }.buttonStyle(ChunkyButtonStyle(swatch: swatch)).disabled(!ready)
    }

    private var timeText: String { time.formatted(date: .omitted, time: .shortened) }

    private func icon(_ r: LearningReason) -> Icon {
        switch r {
        case .family: .chat
        case .culture: .drum
        case .trip: .plane
        case .children: .family
        case .fun: .star
        }
    }
}

extension AppModel {
    func setReminderTime(_ date: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        update { $0.reminder.hour = c.hour ?? 18; $0.reminder.minute = c.minute ?? 0 }
    }
}

struct ChoiceRow: View {
    let text: String
    var icon: Icon?
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon { IconView(icon, size: 26, color: selected ? Theme.sun.text : Theme.leafText) }
                Text(text).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected { IconView(.check, size: 20, color: Theme.sun.text) }
            }
        }
        .buttonStyle(ChunkyButtonStyle(swatch: selected ? Theme.sun : Theme.quiet, depth: 4))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct DayPicker: View {
    @EnvironmentObject private var app: AppModel
    var body: some View {
        let first = Calendar.current.firstWeekday
        let days = (0..<7).map { ($0 + first - 1) % 7 + 1 }
        VStack(spacing: 10) {
            ForEach(days, id: \.self) { d in
                let on = app.state.reminder.days.contains(d)
                ChoiceRow(text: Calendar.current.standaloneWeekdaySymbols[d - 1], selected: on) {
                    app.update { s in
                        // At least one day always stays on.
                        if on, s.reminder.days.count > 1 { s.reminder.days.remove(d) } else { s.reminder.days.insert(d) }
                    }
                }
            }
        }
    }
}
