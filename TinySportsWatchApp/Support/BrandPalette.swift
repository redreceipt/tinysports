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

/// Color is supplemental: the filled bars and label differentiate levels without it.
struct GameExcitementMeter: View {
    let score: Double
    var compact = false

    private var level: Double { min(max(score / 5, 0), 1) }

    private var tier: String {
        if level >= 0.8 { return "Thriller" }
        if level >= 0.5 { return "Heating up" }
        return "Low"
    }

    private var tint: Color {
        if level >= 0.8 { return BrandPalette.live }
        if level >= 0.5 { return BrandPalette.accent }
        return .secondary
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cellularbars", variableValue: level)
            if !compact || level >= 0.8 {
                Text(tier)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Excitement")
        .accessibilityValue("\(tier), \(Int((level * 100).rounded())) percent")
    }
}

struct GameCardNotes: View {
    let game: GameSummary
    let league: League
    var compact = false

    var body: some View {
        if let context = game.cardContext(for: league) {
            Text(context)
                .lineLimit(compact ? 1 : 2)
                .fontWeight(game.details?.redZone == true ? .semibold : .regular)
        }
        if let network = game.broadcastOnCard {
            Label(network, systemImage: "tv")
                .lineLimit(compact ? 1 : 2)
                .accessibilityLabel("Broadcast: \(network)")
        }
    }
}
