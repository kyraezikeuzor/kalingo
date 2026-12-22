import AVFoundation
import Combine

/// Plays one recording at a time: a lesson phrase, or the learner's own attempt.
@MainActor
final class SpeechPlayer: NSObject, ObservableObject {
    @Published private(set) var playing: URL?
    @Published private(set) var isSlow = false
    /// 0...1 through the recording.
    @Published private(set) var progress = 0.0
    @Published private(set) var time: TimeInterval = 0

    private var player: AVAudioPlayer?
    private var ticker: Timer?
    private var bag = Set<AnyCancellable>()

    override init() {
        super.init()
        // A phone call or unplugged headphones should stop playback, not leave the screen stuck.
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification] {
            NotificationCenter.default.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] _ in self?.stop() }.store(in: &bag)
        }
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main).sink { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.stop() }
        }.store(in: &bag)
    }

    func play(_ phrase: Phrase, slow: Bool = false) {
        guard let url = ContentBundle.url(for: phrase.storageKey) else { return }
        play(url, slow: slow)
    }

    func toggle(_ phrase: Phrase, slow: Bool = false) {
        if isPlaying(phrase), isSlow == slow { stop() } else { play(phrase, slow: slow) }
    }

    func isPlaying(_ phrase: Phrase) -> Bool { playing != nil && playing == ContentBundle.url(for: phrase.storageKey) }

    func play(_ url: URL, slow: Bool = false) {
        stop()
        // Playback works with the silent switch on: the learner asked to hear this.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.enableRate = true
        p.rate = slow ? 0.65 : 1
        p.delegate = self
        guard p.play() else { return }
        player = p
        playing = url
        isSlow = slow
        ticker = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.player else { return }
                self.time = p.currentTime
                self.progress = p.duration > 0 ? p.currentTime / p.duration : 0
            }
        }
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        player?.stop()
        player = nil
        playing = nil
        progress = 0
        time = 0
    }
}

extension SpeechPlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in if let p = self.player, ObjectIdentifier(p) == finished { self.stop() } }
    }
}
