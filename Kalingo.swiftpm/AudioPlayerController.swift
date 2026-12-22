//
//  AudioPlayerController.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation
import AVFoundation
import Combine

private func resourceBaseURL() -> URL? {
    #if SWIFT_PACKAGE
    return Bundle.module.resourceURL
    #else
    return Bundle.main.resourceURL
    #endif
}

@MainActor
final class AudioPlayerController: NSObject, ObservableObject {
    @Published var isPlaying: Bool = false
    @Published var currentTime: TimeInterval = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func togglePlay(storageKey: String) {
        if isPlaying { stop() } else { play(storageKey: storageKey) }
    }

    func stop() {
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        isPlaying = false
        currentTime = 0
    }

    private func play(storageKey: String) {
        guard let base = resourceBaseURL() else { return }
        guard let url = AppResources.url(forStorageKey: storageKey) else {
            print("Missing audio for storage_key:", storageKey)
            return
        }

        guard FileManager.default.fileExists(atPath: url.path) else {
            print("Missing audio:", url.path)
            return
        }

        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
            isPlaying = true

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.currentTime = self?.player?.currentTime ?? 0
                }
            }
        } catch {
            print("Audio error:", error)
        }
    }
}

// AVAudioPlayerDelegate must not inherit @MainActor isolation. Conform in a nonisolated extension.
nonisolated extension AudioPlayerController: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // Hop back to the main actor to mutate @Published properties safely
        Task { @MainActor in
            self.stop()
        }
    }
}
