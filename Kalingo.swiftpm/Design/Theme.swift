import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    /// A color that changes with light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }
}

/// Every color, size and motion value the app uses.
enum Theme {
    // Surfaces
    static let cream = Color(light: 0xFFF8EA, dark: 0x1D1A17)
    static let panel = Color(light: 0xFFFFFF, dark: 0x2A2622)
    static let sunken = Color(light: 0xF4EAD6, dark: 0x3A342E)
    static let line = Color(light: 0xEBDFC8, dark: 0x453E36)

    // Text
    static let ink = Color(light: 0x3B2F2A, dark: 0xFBF3E4)
    static let inkSoft = Color(light: 0x75665B, dark: 0xC3B5A4)

    // Accents. Each has a darker edge for the pressed-button look.
    static let sun = Swatch(face: Color(hex: 0xFFC93C), edge: Color(hex: 0xDE9F14), text: Color(hex: 0x3B2F2A))
    static let mango = Swatch(face: Color(hex: 0xFF9A3D), edge: Color(hex: 0xD9731A), text: Color(hex: 0x3B2F2A))
    static let leaf = Swatch(face: Color(hex: 0x2F8F5B), edge: Color(hex: 0x1F6B42), text: .white)
    static let sky = Swatch(face: Color(hex: 0x7CC4E8), edge: Color(hex: 0x4E9CC4), text: Color(hex: 0x24323A))
    static let clay = Swatch(face: Color(hex: 0xC4552F), edge: Color(hex: 0x993D1E), text: .white)
    static let quiet = Swatch(face: panel, edge: line, text: ink)
    static let off = Swatch(face: sunken, edge: line, text: inkSoft)

    /// Small colored text needs more contrast than the button faces give.
    static let leafText = Color(light: 0x1F6B42, dark: 0x86D3A8)
    static let mangoText = Color(light: 0xA04E08, dark: 0xFFB673)

    static func swatch(forCategory slug: String) -> Swatch {
        switch slug {
        case "greetings": sun
        case "family": clay
        case "parents": mango
        case "everyday_conversations": sky
        case "school": leaf
        case "work": Swatch(face: Color(hex: 0x8C6BB1), edge: Color(hex: 0x6A4C8D), text: .white)
        case "parties": Swatch(face: Color(hex: 0xE66A86), edge: Color(hex: 0xBC4862), text: Color(hex: 0x3B1720))
        default: Swatch(face: Color(hex: 0x3BA99C), edge: Color(hex: 0x277F74), text: Color(hex: 0x0E2B27))
        }
    }

    enum Space {
        static let xs: CGFloat = 6, s: CGFloat = 10, m: CGFloat = 16, l: CGFloat = 24, xl: CGFloat = 36
    }
    enum Radius {
        static let s: CGFloat = 14, m: CGFloat = 20, l: CGFloat = 32
    }
    enum Motion {
        static let press = Animation.spring(response: 0.2, dampingFraction: 0.7)
        static let settle = Animation.spring(response: 0.45, dampingFraction: 0.8)
        static let bounce = Animation.spring(response: 0.5, dampingFraction: 0.55)
    }
    /// Keeps lines readable on iPad.
    static let maxWidth: CGFloat = 560
}

struct Swatch: Hashable {
    let face: Color
    let edge: Color
    let text: Color
}

/// Rounded system type. SF Rounded has every Igbo letter, and these styles follow Dynamic Type.
extension Font {
    static let hero = Font.system(.largeTitle, design: .rounded).weight(.heavy)
    static let heading = Font.system(.title2, design: .rounded).weight(.bold)
    static let subheading = Font.system(.headline, design: .rounded).weight(.bold)
    static let bodyRound = Font.system(.body, design: .rounded).weight(.medium)
    static let small = Font.system(.subheadline, design: .rounded).weight(.medium)
    static let tiny = Font.system(.caption, design: .rounded).weight(.semibold)
}

private struct CalmMotionKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True when the system's Reduce Motion or the app's own setting asks for stillness.
    var calmMotion: Bool {
        get { self[CalmMotionKey.self] }
        set { self[CalmMotionKey.self] = newValue }
    }
}
