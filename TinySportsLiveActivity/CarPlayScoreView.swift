import SwiftUI

/// Read-only, glanceable Live Activity content for CarPlay Dashboard and Watch Smart Stack.
struct CarPlayScoreView: View {
    let away: String
    let home: String
    let awayScore: Int
    let homeScore: Int
    let status: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                team(away, score: awayScore)
                Spacer(minLength: 3)
                team(home, score: homeScore)
            }
            Text(status)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(away) \(awayScore), \(home) \(homeScore). \(status)"))
    }

    private func team(_ name: String, score: Int) -> some View {
        HStack(spacing: 3) {
            Text(name).font(.caption.weight(.semibold))
            Text(score, format: .number).font(.headline.monospacedDigit())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }
}
