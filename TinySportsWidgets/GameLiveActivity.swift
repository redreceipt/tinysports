import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TinySportsWidgets: WidgetBundle {
    var body: some Widget {
        FollowedGameWidget()
        if #available(iOSApplicationExtension 18.0, *) {
            GameLiveActivity()
        }
    }
}

@available(iOSApplicationExtension 18.0, *)
struct GameLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameActivityAttributes.self) { context in
            GameActivityView(context: context)
                .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    GameActivityView(context: context)
                }
            } compactLeading: {
                Text(context.state.game.awayTeam.abbreviation).font(.caption2)
            } compactTrailing: {
                Text(context.isStale || context.state.unavailable ? "!" : compactScore(context))
                    .monospacedDigit()
                    .accessibilityLabel(context.isStale || context.state.unavailable
                        ? "Scores may be out of date" : compactScore(context))
            } minimal: {
                Image(systemName: context.isStale || context.state.unavailable
                    ? "exclamationmark.triangle" : "sportscourt")
            }
        }
        .supplementalActivityFamilies([.small, .medium])
    }

    private func compactScore(_ context: ActivityViewContext<GameActivityAttributes>) -> String {
        let game = context.state.game
        return context.attributes.league == .ufc || game.status == .scheduled
            ? game.status.label : "\(game.awayTeam.score)–\(game.homeTeam.score)"
    }
}

private struct GameActivityView: View {
    let context: ActivityViewContext<GameActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(context.attributes.league.title) · \(context.state.game.statusText)")
                .font(.caption)
                .lineLimit(1)
            ForEach([context.state.game.awayTeam, context.state.game.homeTeam]) { team in
                HStack {
                    Text(context.attributes.league == .ufc ? team.name : team.abbreviation)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    if context.attributes.league == .ufc {
                        if team.winner == true {
                            Image(systemName: "checkmark").accessibilityLabel("Winner")
                        }
                    } else if context.state.game.status != .scheduled {
                        Text(team.score, format: .number).monospacedDigit()
                    }
                }
                .font(.headline)
            }
            Text(context.isStale || context.state.unavailable ? "May be out of date" : "Updates while app is open")
                .font(.caption2)
            Text("Updated \(context.state.updatedAt, style: .time)").font(.caption2)
        }
        .accessibilityElement(children: .combine)
    }
}
