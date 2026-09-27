import SwiftUI

/// TinySports Brand Guide 3.0 — "tiny, modern scoreboard for your wrist".
/// OLED black base, scoreboard amber primary, white for winners,
/// red for alerts, green sparingly (live / winning indicators).
enum BrandPalette {
    static let background = Color(red: 0.0, green: 0.0, blue: 0.0) // #000000 OLED Black
    static let panel = Color(red: 0.11, green: 0.11, blue: 0.118) // #1C1C1E Dark Gray
    static let line = Color(red: 0.557, green: 0.557, blue: 0.576) // #8E8E93 Mid Gray
    static let accent = Color(red: 1.0, green: 0.69, blue: 0.0) // #FFB000 Scoreboard Amber
    static let favorite = Color(red: 1.0, green: 0.69, blue: 0.0) // #FFB000 Scoreboard Amber
    static let primaryText = Color.white // #FFFFFF Bright White
    static let alert = Color(red: 1.0, green: 0.231, blue: 0.188) // #FF3B30 Alert Red
    static let success = Color(red: 0.196, green: 0.843, blue: 0.294) // #32D74B Success Green
}
