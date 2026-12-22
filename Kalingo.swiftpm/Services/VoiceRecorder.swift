import AVFoundation
import Combine
import UIKit

/// Records one attempt to a temporary file. The file never leaves the phone and is deleted
/// when the learner tries again, moves on, or next opens the app.
@MainActor
final class VoiceRecorder: NSObject, ObservableObject {
    enum Failure { case denied, unavailable }

    @Published private(set) var isRecording = false
    @Published private(set) var levels: [CGFloat] = []
    @Published private(set) var recording: URL?
    @Published var failure: Failure?

    static let maxSeconds: TimeInterval = 8
    private static let prefix = "kalingo-attempt-"
    private var recorder: AVAudioRecorder?
    private var ticker: Timer?
    private var bag = Set<AnyCancellable>()
    /// Called when recording ends by itself, at the time limit.
    var onAutoStop: (() -> Void)?

    override init() {
        super.init()
        // A call, or leaving the app, ends the attempt. Nothing half-recorded is kept.
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification))
            .receive(on: RunLoop.main).sink { [weak self] _ in
                guard let self, self.isRecording else { return }
                self.finish()
                self.discard()
            }.store(in: &bag)
    }

    func start() async {
        discard()
        failure = nil
        guard await Self.askPermission() else { failure = .denied; return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(Self.prefix)\(UUID().uuidString).wav")
            let r = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ])
            r.isMeteringEnabled = true
            guard r.record() else { failure = .unavailable; return }
            recorder = r
            recording = url
            levels = []
            isRecording = true
            ticker = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch { failure = .unavailable }
    }

    private func tick() {
        guard let r = recorder else { return }
        r.updateMeters()
        levels.append(CGFloat(max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 45))))
        if levels.count > 28 { levels.removeFirst() }
        if r.currentTime >= Self.maxSeconds {
            finish()
            onAutoStop?()
        }
    }

    @discardableResult
    func finish() -> URL? {
        ticker?.invalidate()
        ticker = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        #if DEBUG
        if let recording, let voice = UserDefaults.standard.string(forKey: "demoVoice"), let data = FileManager.default.contents(atPath: voice) { try? data.write(to: recording) }
        #endif
        return recording
    }

    func discard() {
        if isRecording { finish() }
        if let recording { try? FileManager.default.removeItem(at: recording) }
        recording = nil
    }

    /// Removes anything left behind if the app was closed mid-recording.
    static func removeLeftovers() {
        let dir = FileManager.default.temporaryDirectory
        for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where name.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }

    private static func askPermission() async -> Bool {
        if #available(iOS 17, *) { return await AVAudioApplication.requestRecordPermission() }
        return await withCheckedContinuation { done in
            AVAudioSession.sharedInstance().requestRecordPermission { done.resume(returning: $0) }
        }
    }
}
