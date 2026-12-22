import SwiftUI
import UIKit

struct SpeakStep: View {
    let phrase: Phrase
    let answered: (Bool) -> Void
    let next: () -> Void
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: SpeechPlayer
    @StateObject private var recorder = VoiceRecorder()
    @State private var report: PronunciationReport?
    @State private var checking = false
    @State private var silentPractice = false
    @Environment(\.openURL) private var openURL

    /// A recording was good enough to compare, so the result card needs the room.
    private var hasResult: Bool { report.map { if case .unusable = $0.verdict { false } else { true } } ?? false }

    private var mood: BirdMood {
        if recorder.isRecording { return .listening }
        if player.isPlaying(phrase) { return .talking }
        switch report?.verdict {
        case .matches: return .happy
        case .unsure, .unusable: return .encouraging
        case nil: return .idle
        }
    }

    var body: some View {
        ExerciseFrame(title: silentPractice ? "Say it in your head" : "Say it out loud") {
            BirdView(stage: app.state.stage, mood: mood, accessory: app.state.accessory).frame(height: hasResult ? 70 : 140)
            VStack(spacing: 6) {
                PhraseText(phrase: phrase)
                Text(phrase.english).font(.bodyRound).foregroundStyle(Theme.inkSoft)
            }
            if silentPractice { quietView } else { voiceView }
        } footer: { footer }
        .onAppear { recorder.onAutoStop = { evaluate() } }
        .onDisappear { recorder.discard() }
    }

    // MARK: Speaking

    @ViewBuilder private var voiceView: some View {
        if let failure = recorder.failure {
            message(failure == .denied ? "Kalingo can't use the microphone" : "The microphone isn't available",
                    failure == .denied ? "You can allow it in Settings, or keep learning without it." : "Another app may be using it. Try again in a moment.")
            if failure == .denied {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet))
            }
        }
        if let report { ReportCard(report: report, phrase: phrase, recording: recorder.recording) }
        if recorder.isRecording {
            LevelBars(levels: recorder.levels).frame(height: 54)
        } else if checking {
            ProgressView().frame(height: 54).accessibilityLabel("Comparing your recording")
        }
        HStack(alignment: .center, spacing: Theme.Space.l) {
            CircleButton(icon: .speaker, label: "Hear the phrase", swatch: Theme.sun, size: 58) { player.play(phrase) }.disabled(recorder.isRecording)
            CircleButton(icon: recorder.isRecording ? .stop : .mic, label: recorder.isRecording ? "Stop recording" : report == nil ? "Record yourself" : "Record again",
                         swatch: recorder.isRecording ? Theme.clay : Theme.leaf, size: hasResult ? 74 : 98, action: toggle).disabled(checking)
            CircleButton(icon: .slow, label: "Hear it slowly", swatch: Theme.sky, size: 58) { player.play(phrase, slow: true) }.disabled(recorder.isRecording)
        }
        if !hasResult {
            Text(recorder.isRecording ? "I'm listening. Tap when you're done." : report == nil ? "Tap the microphone and say it." : "Tap to try again, as often as you like.")
                .font(.small).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
        }
    }

    private var quietView: some View {
        VStack(spacing: Theme.Space.m) {
            message("That's fine", "Listen, then say it quietly to yourself. You can record it another time from Practice.")
            HStack(spacing: Theme.Space.l) {
                CircleButton(icon: .speaker, label: "Hear the phrase", swatch: Theme.sun, size: 84) { player.play(phrase) }
                CircleButton(icon: .slow, label: "Hear it slowly", swatch: Theme.sky, size: 62) { player.play(phrase, slow: true) }
            }
        }
    }

    private func message(_ title: String, _ body: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.subheading).foregroundStyle(Theme.ink)
            Text(body).font(.small).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: 4) {
            if hasResult || silentPractice {
                Button("Continue") { if report?.verdict == .matches { answered(true) }; next() }.buttonStyle(ChunkyButtonStyle())
            } else {
                Button("I can't speak right now") {
                    recorder.discard()
                    withAnimation(Theme.Motion.settle) { silentPractice = true }
                    player.play(phrase)
                }
                .font(.subheading).foregroundStyle(Theme.inkSoft).frame(minHeight: 48).disabled(recorder.isRecording || checking)
            }
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(maxWidth: Theme.maxWidth)
    }

    private func toggle() {
        if recorder.isRecording {
            recorder.finish()
            evaluate()
        } else {
            player.stop()
            report = nil
            Task { await recorder.start() }
        }
    }

    private func evaluate() {
        guard let url = recorder.recording else { return }
        checking = true
        Task {
            let result = await app.pronunciation.evaluate(recording: url, target: phrase)
            checking = false
            guard recorder.recording == url else { return }
            withAnimation(Theme.Motion.settle) { report = result }
            if result.verdict == .matches { Chimes.shared.play(.correct); Haptics.success() }
        }
    }
}

/// Says only what the matcher can back up, then lets the learner compare for themselves.
struct ReportCard: View {
    let report: PronunciationReport
    let phrase: Phrase
    let recording: URL?
    @EnvironmentObject private var player: SpeechPlayer

    private var words: (String, String) {
        switch report.verdict {
        case .matches: ("That sounds close to the recording!", paceNote ?? "Listen to both and see if you agree.")
        case .unsure: ("Good, you said it.", "I can't tell how close that was. Listen to both and compare.")
        case .unusable(.silent): ("I couldn't hear you", "Hold the phone a little closer and try again.")
        case .unusable(.tooShort): ("That was very quick", "Tap the microphone, say the whole phrase, then tap again.")
        case .unusable(.tooNoisy): ("It's a bit noisy here", "Try somewhere quieter, or closer to the phone.")
        }
    }
    private var paceNote: String? {
        guard let pace = report.pace else { return nil }
        if pace > 1.6 { return "You took longer than the recording. That's fine while you're learning." }
        if pace < 0.55 { return "You were quicker than the recording. Try stretching it out." }
        return nil
    }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            VStack(spacing: 4) {
                Text(words.0).font(.subheading).foregroundStyle(report.verdict == .matches ? Theme.leafText : Theme.ink)
                Text(words.1).font(.small).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
            }.accessibilityElement(children: .combine)
            if let recording, !isUnusable {
                if report.yourMelody.count > 7, report.referenceMelody.count > 7 {
                    VStack(spacing: 4) {
                        MelodyChart(yours: report.yourMelody, reference: report.referenceMelody).frame(height: 64)
                        Text("How each voice rises and falls").font(.tiny).foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                    }
                }
                HStack(spacing: 12) {
                    Button { player.play(phrase) } label: { label("Lesson", Theme.leaf.face) }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet, depth: 4)).accessibilityLabel("Play the lesson recording")
                    Button { player.play(recording) } label: { label("You", Theme.mango.face) }.buttonStyle(ChunkyButtonStyle(swatch: Theme.quiet, depth: 4)).accessibilityLabel("Play your voice")
                }
            }
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.panel))
    }

    private var isUnusable: Bool { if case .unusable = report.verdict { return true } else { return false } }
    private func label(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 8) { Circle().fill(color).frame(width: 12, height: 12); Text(text); IconView(.play, size: 16, color: Theme.ink) }
    }
}

/// How each voice rises and falls. Igbo is tonal, so the shape is worth hearing. Not graded.
struct MelodyChart: View {
    let yours: [MelodyPoint]
    let reference: [MelodyPoint]
    var body: some View {
        Canvas { c, s in
            for (points, color) in [(reference, Theme.leaf.face), (yours, Theme.mango.face)] {
                var path = Path(), last: MelodyPoint?
                for p in points {
                    let at = CGPoint(x: p.position * (s.width - 8) + 4, y: s.height / 2 - p.semitones / 10 * s.height / 2)
                    if let last, p.position - last.position < 0.035, abs(p.semitones - last.semitones) < 3 { path.addLine(to: at) } else { path.move(to: at) }
                    last = p
                }
                c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityLabel("Rise and fall of the recording and your voice")
    }
}

struct LevelBars: View {
    let levels: [CGFloat]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<28, id: \.self) { i in
                let k = i - (28 - levels.count)
                Capsule().fill(Theme.clay.face).frame(width: 6, height: 7 + 46 * (k >= 0 ? levels[k] : 0))
            }
        }
        .animation(.linear(duration: 0.06), value: levels)
        .accessibilityHidden(true)
    }
}
