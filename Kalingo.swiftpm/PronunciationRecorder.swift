//
//  PronunciationRecorder.swift.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation
import AVFoundation
import Combine

@MainActor
final class PronunciationRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var isRecording = false
    @Published var lastRecordingURL: URL?
    @Published var lastError: String?

    private var recorder: AVAudioRecorder?

    func toggle() async {
        if isRecording {
            _ = stop()
        } else {
            await start()
        }
    }

    func start() async {
        do {
            let granted = await requestMicPermission()
            guard granted else {
                lastError = "Microphone permission denied."
                return
            }

            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            #endif

            let out = FileManager.default.temporaryDirectory
                .appendingPathComponent("attempt_\(UUID().uuidString).m4a")

            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]

            let r = try AVAudioRecorder(url: out, settings: settings)
            r.delegate = self
            r.isMeteringEnabled = true
            r.prepareToRecord()
            r.record()

            recorder = r
            lastRecordingURL = out
            isRecording = true
            lastError = nil
        } catch {
            lastError = "Failed to start recording: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func stop() -> URL? {
        recorder?.stop()
        recorder = nil
        isRecording = false
        return lastRecordingURL
    }

    private func requestMicPermission() async -> Bool {
        #if os(iOS)
        return await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { ok in
                cont.resume(returning: ok)
            }
        }
        #else
        return false
        #endif
    }
}
