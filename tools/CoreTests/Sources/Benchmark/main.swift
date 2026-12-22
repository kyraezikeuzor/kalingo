// Pronunciation benchmark: swift run -c release Benchmark <folder made by tools/make_benchmark_audio.py>
// Right phrase = should match. Wrong phrase = the learner said something else. No human speech is included.
import Foundation
@testable import KalingoCore

let audio = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "bench")
let res = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../Kalingo.swiftpm/Resources/Igbo").standardized
let library = try ContentLibrary(json: Data(contentsOf: res.appendingPathComponent("offline_lessons.json")))
let locate: @Sendable (String) -> URL? = { res.appendingPathComponent($0) }
struct Row: Decodable { let i: Int; let key: String }
let rows = try JSONDecoder().decode([Row].self, from: Data(contentsOf: audio.appendingPathComponent("index.json")))
let phrases = rows.map { r in library.phrases.first { $0.storageKey == r.key }! }
let matcher = AcousticMatcher(phrases: library.phrases, locate: locate)
let clock = Date()
matcher.prepare()
print(String(format: "prepare references: %.2fs", Date().timeIntervalSince(clock)))

func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : String(format: "%3.0f%%", 100 * Double(a) / Double(b)) }
func wrongTarget(_ i: Int) -> Phrase {
    var j = (i + 31) % phrases.count
    while LessonPlanner.confusable(phrases[i], phrases[j]) { j = (j + 1) % phrases.count }
    return phrases[j]
}

let voices = ["alice", "monica", "eddyit", "flofi", "luciana", "rockoes"].map { ("voice/\($0)", "voice \($0)") }
let variants = ["slow", "fast", "low", "high", "noise"].map { ("var/\($0)", "same voice, \($0)") }
print("NEW matcher       | right phrase: match unsure unusable | wrong phrase: match unsure")
var leads: [String: ([Float], [Float])] = [:]
// Computer voices start and stop dead. A real recording has a moment before and after speaking.
let pause = [Float](repeating: 0, count: 6400)
// One task per clip, so the whole run takes well under a minute.
var spent: TimeInterval = 0, comparisons = 0
for (path, name) in voices + variants {
    let results = try await withThrowingTaskGroup(of: (Float, Float, TimeInterval)?.self) { group in
        for i in phrases.indices {
            let url = audio.appendingPathComponent(String(format: "%@_%02d.wav", path, i)), target = phrases[i], other = wrongTarget(i)
            group.addTask {
                guard case .success(let s) = AudioFeatures.findSpeech(pause + (try AudioFeatures.load(url)) + pause) else { return nil }
                let start = Date()
                let r = try matcher.evidence(speech: s.samples, target: target).lead, w = try matcher.evidence(speech: s.samples, target: other).lead
                return (r, w, Date().timeIntervalSince(start))
            }
        }
        var all: [(Float, Float, TimeInterval)?] = []
        for try await one in group { all.append(one) }
        return all
    }
    let heard = results.compactMap { $0 }, a = heard.map(\.0), b = heard.map(\.1), t = AcousticMatcher.Tuning()
    spent += heard.map(\.2).reduce(0, +); comparisons += heard.count * 2
    func split(_ x: [Float]) -> [Int] { [x.filter { $0 >= t.matchLead }.count, x.filter { $0 < t.matchLead }.count] }
    let right = split(a) + [results.count - heard.count], wrong = split(b)
    leads[name] = (a, b)
    let n = phrases.count, m = b.count
    print(name.padding(toLength: 22, withPad: " ", startingAt: 0), right.map { pct($0, n) }.joined(separator: " "), " | ", wrong.map { pct($0, m) }.joined(separator: " "))
}
print(String(format: "%.3fs per comparison", spent / Double(comparisons)))
for (name, set) in [("tuning voices", ["voice alice", "voice monica"]), ("held-out voices", ["voice eddyit", "voice flofi", "voice luciana", "voice rockoes"])] {
    let a = set.flatMap { leads[$0]!.0 }, b = set.flatMap { leads[$0]!.1 }
    print(name, "threshold: right kept / wrong let through / right called different at -t:")
    print([0, 0.2, 0.4, 0.6, 0.8, 1, 1.2, 1.4, 1.6, 2].map { (t: Float) in "\(t): \(pct(a.filter { $0 >= t }.count, a.count))/\(pct(b.filter { $0 >= t }.count, b.count))/\(pct(a.filter { $0 < -t }.count, a.count))" }.joined(separator: "  "))
}
var reasons: [String: Int] = [:]
for i in 0..<20 {
    if case .failure(let e) = AudioFeatures.findSpeech(try AudioFeatures.load(audio.appendingPathComponent(String(format: "var/noiseonly_%02d.wav", i)))) { reasons["\(e.problem)", default: 0] += 1 } else { reasons["accepted", default: 0] += 1 }
}
if case .failure(let e) = AudioFeatures.findSpeech(try AudioFeatures.load(audio.appendingPathComponent("var/silence_00.wav"))) { print("silence:", e.problem, " noise only (20):", reasons) }

// The original scorer, called the way the old screen called it: up to 20 same-category rivals.
print("OLD scorer (label Good or Great counts as a match)")
for (path, name) in [voices[0], voices[3], voices[4], variants[0], variants[4]] {
    let results = await withTaskGroup(of: (Int?, Int?).self) { group in
        for i in stride(from: 0, to: phrases.count, by: 3) {
            let user = audio.appendingPathComponent(String(format: "%@_%02d.wav", path, i))
            let targets = [phrases[i], wrongTarget(i)]
            group.addTask {
                let s = targets.map { t in
                    (try? PronunciationScorer.score(referenceURL: locate(t.storageKey)!, userURL: user,
                        impostorURLs: library.phrases.filter { $0.categorySlug == t.categorySlug && $0.id != t.id }.map { locate($0.storageKey)! })).map { LegacyEngine.adjusted($0, target: t, user: user) }
                }
                return (s[0], s[1])
            }
        }
        var all: [(Int?, Int?)] = []
        for await pair in group { all.append(pair) }
        return all
    }
    let r = results.compactMap(\.0), w = results.compactMap(\.1)
    print(name.padding(toLength: 22, withPad: " ", startingAt: 0), "right:", pct(r.filter { $0 >= 60 }.count, r.count), " wrong:", pct(w.filter { $0 >= 60 }.count, w.count))
}
