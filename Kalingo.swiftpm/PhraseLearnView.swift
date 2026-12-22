//
//  PhraseLearnView.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import SwiftUI
import AVFoundation

private func resourceBaseURL() -> URL? {
    #if SWIFT_PACKAGE
    return Bundle.module.resourceURL
    #else
    return Bundle.main.resourceURL
    #endif
}

struct PhraseLearnView: View {
    let lesson: Lesson
    let impostorLessons: [Lesson]

    @StateObject private var audio = AudioPlayerController()
    @StateObject private var recorder = PronunciationRecorder()

    @State private var score: PronunciationScore?
    @State private var isScoring = false
    @State private var scoreError: String?

    private var activeWordIndex: Int? {
        lesson.wordTimestamps.firstIndex {
            audio.currentTime >= $0.start && audio.currentTime < $0.end
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            //ProgressView(value: 0.33).tint(.blue)

            Text("Learn this phrase")
                .font(.title2.bold())

            HStack(alignment: .top, spacing: 14) {
                Button {
                    audio.togglePlay(storageKey: lesson.storageKey)
                } label: {
                    Image(systemName: audio.isPlaying ? "stop.fill" : "speaker.wave.2.fill")
                        .font(.title2)
                        .foregroundStyle(.blue)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(lesson.igbo).font(.title3.weight(.semibold))
                    Text(lesson.english)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.gray.opacity(0.35), lineWidth: 1)
            )

            Text("Word timing").font(.headline)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(lesson.wordTimestamps.enumerated()), id: \.offset) { i, w in
                        Text(w.word)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(i == activeWordIndex ? Color.blue.opacity(0.22) : Color.gray.opacity(0.15))
                            )
                    }
                }
            }

            Divider().padding(.vertical, 8)

            Text("Practice saying it").font(.headline)

            Button(recorder.isRecording ? "Stop Recording" : "Record Attempt") {
                Task { await handleRecordTap() }
            }
            .buttonStyle(.borderedProminent)
            .tint(recorder.isRecording ? .red : .blue)

            if isScoring {
                ProgressView("Scoring...")
            }

            if let s = score {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your Score: \(Band.from(s.overall).rawValue)")

                    Text("Timing: \(s.timing)%   Rhythm: \(s.rhythm)%   Clarity: \(s.clarity)%")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(FeedbackEngine.feedback(for: s))
                        .font(.subheadline)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.gray.opacity(0.12)))
            }

            if let e = scoreError ?? recorder.lastError {
                Text(e).foregroundStyle(.red).font(.footnote)
            }

            Spacer()
        }
        .padding(16)
        .navigationTitle("Phrase")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onDisappear {
            audio.stop()
            _ = recorder.stop()
        }
    }

    private func handleRecordTap() async {
        if recorder.isRecording {
            guard let userURL = recorder.stop() else { return }
            guard let refURL = referenceAudioURL() else {
                scoreError = "Missing reference audio in bundle."
                return
            }

            let impostorURLs = makeImpostorURLs(limit: 20)
            if impostorURLs.isEmpty {
                scoreError = "No comparison audios available."
                return
            }

            let userDur = duration(userURL)
            if userDur < 0.25 {   // was 0.45 — too strict for short Igbo words
                scoreError = "Recording too short. Try again."
                return
            }

            isScoring = true
            scoreError = nil
            defer { isScoring = false }

            do {
                var result = try await Task.detached(priority: .userInitiated) {
                    try PronunciationScorer.score(
                        referenceURL: refURL,
                        userURL: userURL,
                        impostorURLs: impostorURLs
                    )
                }.value

                // Cap bad scores — loosened margin from 0.08 → 0.04
                // (0.08 was punishing legitimate attempts with mic/environment variance)
                if result.margin < 0.04 || result.targetDistance >= result.bestImpostorDistance {
                    result = PronunciationScore(
                        overall: min(result.overall, 35),
                        timing: result.timing,
                        rhythm: result.rhythm,
                        clarity: result.clarity,
                        weakestSegment: result.weakestSegment,
                        margin: result.margin,
                        targetDistance: result.targetDistance,
                        bestImpostorDistance: result.bestImpostorDistance
                    )
                }

                // Boost short lessons (≤2 words) based on duration match
                let isShort = lesson.wordTimestamps.count <= 2
                if isShort {
                    let rDur = duration(refURL)
                    let uDur = duration(userURL)
                    let ratio = min(rDur, uDur) / max(rDur, uDur)

                    var overall = result.overall
                    if ratio >= 0.65 && ratio <= 1.60 { overall = max(overall, 60) }
                    if result.margin > 0.03              { overall = max(overall, 70) }

                    result = PronunciationScore(
                        overall: min(overall, 90),
                        timing: result.timing,
                        rhythm: result.rhythm,
                        clarity: result.clarity,
                        weakestSegment: result.weakestSegment,
                        margin: result.margin,
                        targetDistance: result.targetDistance,
                        bestImpostorDistance: result.bestImpostorDistance
                    )
                }

                // ✅ Single assignment after ALL adjustments are done
                score = result

            } catch {
                scoreError = "Scoring failed: \(error.localizedDescription)"
            }
        } else {
            await recorder.start()
        }
    }

    private func duration(_ url: URL) -> Double {
        CMTimeGetSeconds(AVURLAsset(url: url).duration)
    }


    private enum Band: String {
        case bad = "Bad"
        case okay = "Okay"
        case good = "Good"
        case great = "Great"

        static func from(_ s: Int) -> Band {
            switch s {
            case ..<40: .bad
            case 40...59: .okay
            case 60...79: .good
            default: .great
            }
        }
    }



    private func referenceAudioURL() -> URL? {
        return resourceBaseURL()?
            .appendingPathComponent("Igbo")
            .appendingPathComponent(lesson.storageKey)
    }
    
    private func makeImpostorURLs(limit: Int = 20) -> [URL] {
        Array(impostorLessons.shuffled().prefix(limit)).compactMap { bundleURL(for: $0.storageKey) }
    }
    
    private func bundleURL(for storageKey: String) -> URL? {
        return resourceBaseURL()?
            .appendingPathComponent("Igbo")
            .appendingPathComponent(storageKey)
    }

}

