import Foundation

struct WordTimestamp: Codable, Hashable, Sendable {
    let word: String
    let start: Double
    let end: Double
}

/// One phrase in the curriculum. Generated from content/igbo_phrases.csv by tools/content.py.
struct Phrase: Codable, Hashable, Identifiable, Sendable {
    let phraseTextID: String
    let phraseID: String
    let categorySlug: String
    let categoryName: String
    let english: String
    let igbo: String
    let storageKey: String
    let wordTimestamps: [WordTimestamp]
    let language: String
    let difficulty: Int
    let displayOrder: Int
    /// False when the timings don't line up with the words on screen. Never highlight then.
    let timestampsReliable: Bool
    var pronunciationNote: String?
    var culturalContext: String?
    var dialect: String?

    var id: String { phraseTextID }
    var words: [String] { igbo.split(separator: " ").map(String.init) }

    enum CodingKeys: String, CodingKey {
        case phraseTextID = "phrase_text_id"
        case phraseID = "phrase_id"
        case categorySlug = "category_slug"
        case categoryName = "category_name"
        case english, igbo, language, difficulty, dialect
        case storageKey = "storage_key"
        case wordTimestamps = "word_timestamps"
        case displayOrder = "display_order"
        case timestampsReliable = "timestamps_reliable"
        case pronunciationNote = "pronunciation_note"
        case culturalContext = "cultural_context"
    }
}

struct PhraseCategory: Identifiable, Hashable, Sendable {
    let slug: String
    let name: String
    let phrases: [Phrase]
    var id: String { slug }
}

/// The whole curriculum, in learning order.
struct ContentLibrary: Sendable {
    let phrases: [Phrase]
    let categories: [PhraseCategory]
    private let byID: [String: Phrase]

    init(phrases: [Phrase]) {
        let sorted = phrases.sorted { $0.displayOrder < $1.displayOrder }
        self.phrases = sorted
        byID = Dictionary(sorted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var order: [String] = []
        for p in sorted where !order.contains(p.categorySlug) { order.append(p.categorySlug) }
        categories = order.map { slug in
            let rows = sorted.filter { $0.categorySlug == slug }
            return PhraseCategory(slug: slug, name: rows[0].categoryName, phrases: rows)
        }
    }

    init(json: Data) throws { self.init(phrases: try JSONDecoder().decode([Phrase].self, from: json)) }

    static let empty = ContentLibrary(phrases: [])

    subscript(id: String) -> Phrase? { byID[id] }
    func category(of phrase: Phrase) -> PhraseCategory? { categories.first { $0.slug == phrase.categorySlug } }
}

enum IgboText {
    /// Lowercase letters with tone marks and dots removed. For comparing, never for display.
    static func fold(_ s: String) -> String {
        String(s.decomposedStringWithCanonicalMapping.lowercased().unicodeScalars
            .filter { CharacterSet.lowercaseLetters.contains($0) }.map(Character.init))
    }

    /// 0...1 similarity from edit distance on folded text.
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(fold(a)), y = Array(fold(b))
        guard !x.isEmpty, !y.isEmpty else { return x.isEmpty && y.isEmpty ? 1 : 0 }
        var row = Array(0...y.count)
        for i in 1...x.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...y.count {
                let next = min(row[j] + 1, row[j - 1] + 1, diagonal + (x[i - 1] == y[j - 1] ? 0 : 1))
                diagonal = row[j]
                row[j] = next
            }
        }
        return 1 - Double(row[y.count]) / Double(max(x.count, y.count))
    }

    private static let digraphs: Set<String> = ["ch", "gb", "gh", "gw", "kp", "kw", "nw", "ny", "sh"]

    /// Splits a word into letters of the Igbo alphabet, where pairs like "gb" are one letter.
    static func letters(_ word: String) -> [String] {
        let chars = word.map(String.init)
        var out: [String] = [], i = 0
        while i < chars.count {
            if i + 1 < chars.count, digraphs.contains((chars[i] + chars[i + 1]).lowercased()) {
                out.append(chars[i] + chars[i + 1]); i += 2
            } else { out.append(chars[i]); i += 1 }
        }
        return out
    }
}
