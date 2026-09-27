import SwiftUI

enum BrandPalette {
    // TinySports Brand Guide 3.0 — scoreboard system.
    static let background = Color.black // OLED Black #000000
    static let panel = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255) // Dark Gray #1C1C1E
    static let line = Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255) // Mid Gray #8E8E93
    static let accent = Color(red: 1.0, green: 0xB0 / 255, blue: 0.0) // Scoreboard Amber #FFB000
    static let favorite = Color(red: 1.0, green: 0xB0 / 255, blue: 0.0) // Scoreboard Amber #FFB000
    static let live = Color(red: 0x32 / 255, green: 0xD7 / 255, blue: 0x4B / 255) // Success Green #32D74B
    static let alert = Color(red: 1.0, green: 0x3B / 255, blue: 0x30 / 255) // Alert Red #FF3B30
}
