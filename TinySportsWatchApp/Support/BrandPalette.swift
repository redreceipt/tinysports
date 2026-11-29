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

/// The filled bars carry the same information without relying on color.
struct GameExcitementMeter: View {
    let score: Double

    private var level: Double { min(max(score / 5, 0), 1) }

    private var tint: Color {
        if level >= 0.8 { return BrandPalette.live }
        if level >= 0.5 { return BrandPalette.accent }
        return .secondary
    }

    var body: some View {
        Image(systemName: "cellularbars", variableValue: level)
            .foregroundStyle(tint)
            .accessibilityLabel("Excitement")
            .accessibilityValue("\(Int((level * 100).rounded())) percent")
    }
}

struct GameCardNotes: View {
    let game: GameSummary
    let league: League

    var body: some View {
        let context = game.cardContext(for: league)
        let broadcast = game.broadcastOnCard
        if context != nil || broadcast != nil {
            HStack(spacing: 6) {
                if let context {
                    Text(context)
                }
                if context != nil, broadcast != nil {
                    Spacer(minLength: 0)
                }
                if let broadcast {
                    Text(broadcast)
                        .layoutPriority(1)
                        .accessibilityLabel("Broadcast: \(broadcast)")
                }
            }
            .lineLimit(1)
        }
    }
}
