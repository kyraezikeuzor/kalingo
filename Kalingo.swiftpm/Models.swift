//
//  Models.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation

struct WordTimestamp: Codable, Hashable {
    let word: String
    let start: Double
    let end: Double
}

struct Lesson: Codable, Hashable, Identifiable {
    let phraseTextID: String
    let phraseID: String
    let categorySlug: String
    let categoryName: String
    let english: String
    let igbo: String
    let storageKey: String
    let wordTimestamps: [WordTimestamp]

    var id: String { phraseTextID }

    enum CodingKeys: String, CodingKey {
        case phraseTextID = "phrase_text_id"
        case phraseID = "phrase_id"
        case categorySlug = "category_slug"
        case categoryName = "category_name"
        case english
        case igbo
        case storageKey = "storage_key"
        case wordTimestamps = "word_timestamps"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phraseTextID = try c.decode(String.self, forKey: .phraseTextID)
        phraseID = try c.decode(String.self, forKey: .phraseID)
        categorySlug = try c.decode(String.self, forKey: .categorySlug)
        categoryName = try c.decode(String.self, forKey: .categoryName)
        english = try c.decode(String.self, forKey: .english)
        igbo = try c.decode(String.self, forKey: .igbo)
        storageKey = try c.decode(String.self, forKey: .storageKey)
        wordTimestamps = try c.decodeIfPresent([WordTimestamp].self, forKey: .wordTimestamps) ?? []
    }
}

struct CategorySummary: Identifiable, Hashable {
    let slug: String
    let name: String
    let count: Int
    var id: String { slug }
}
