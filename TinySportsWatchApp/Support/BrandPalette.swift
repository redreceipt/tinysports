import SwiftUI

/// TinySports Brand Guide 3.0 (#76). Amber is also the app tint (AccentColor), so titles,
/// toggles, and checkmarks follow it; grays and row tiles use the native watchOS styles.
enum BrandPalette {
    static let accent = Color(red: 1, green: 0xB0 / 255, blue: 0) // Scoreboard Amber #FFB000
    static let live = Color(red: 1, green: 0x3B / 255, blue: 0x30 / 255) // Alert Red #FF3B30
    static let win = Color(red: 0x32 / 255, green: 0xD7 / 255, blue: 0x4B / 255) // Success Green #32D74B, sparingly
}

extension Font {
    /// Condensed bold numerals: the guide's scoreboard digits without a novelty font.
    static func scoreboard(_ style: Font.TextStyle) -> Font {
        .system(style, weight: .bold).width(.condensed).monospacedDigit()
    }

    static func scoreboard(size: CGFloat) -> Font {
        .system(size: size, weight: .bold).width(.condensed).monospacedDigit()
    }
}
