//
//  FeedbackEngine.swift.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import Foundation

enum FeedbackEngine {
    static func feedback(for s: PronunciationScore) -> String {
        let level: String
        switch s.overall {
        case 85...100: level = "Excellent pronunciation."
        case 70...84: level = "Good attempt."
        case 55...69: level = "Nice progress."
        default: level = "Keep practicing."
        }

        let weakTip: String
        switch s.weakestSegment {
        case .start: weakTip = "Focus on the beginning of the phrase."
        case .middle: weakTip = "Focus on the middle sounds and pace."
        case .end: weakTip = "Focus on the ending sounds."
        }

        let timingTip = s.timing < 65 ? "Try matching the rhythm and speaking speed." : "Timing is improving."
        return "\(level) \(weakTip) \(timingTip)"
    }
}
