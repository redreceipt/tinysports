import ActivityKit
import SwiftUI
import WidgetKit

@main
enum TinySportsActivityExtension {
    @MainActor
    static func main() {
        if #available(iOS 18.0, *) {
            CompactTinySportsActivity.main()
        } else {
            LegacyTinySportsActivity.main()
        }
    }
}

@available(iOS 18.0, *)
private struct CompactTinySportsActivity: Widget {
    var body: some WidgetConfiguration {
        GameActivityConfiguration().activity.supplementalActivityFamilies([.small])
    }
}

private struct LegacyTinySportsActivity: Widget {
    var body: some WidgetConfiguration {
        GameActivityConfiguration().activity
    }
}

@MainActor
private struct GameActivityConfiguration {
    var activity: some WidgetConfiguration {
        ActivityConfiguration(for: GameActivityAttributes.self) { context in
            GameActivityBanner(context: context)
                .activityBackgroundTint(Color.black.opacity(0.8))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    team(context.attributes.away, score: context.state.awayScore)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    team(context.attributes.home, score: context.state.homeScore)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? "May be out of date" : context.state.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } compactLeading: {
                team(context.attributes.away, score: context.state.awayScore)
            } compactTrailing: {
                team(context.attributes.home, score: context.state.homeScore)
            } minimal: {
                Image(systemName: "sportscourt")
                    .accessibilityLabel("TinySports score")
            }
        }
    }

    private func team(_ label: String, score: Int?) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption2.weight(.semibold))
            if let score {
                Text(score, format: .number).font(.caption.weight(.bold).monospacedDigit())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

private struct GameActivityBanner: View {
    let context: ActivityViewContext<GameActivityAttributes>

    var body: some View {
        if #available(iOS 18.0, *) {
            SizedGameActivityBanner(context: context)
        } else {
            compactScore(context)
        }
    }
}

@available(iOS 18.0, *)
private struct SizedGameActivityBanner: View {
    @Environment(\.activityFamily) private var family
    let context: ActivityViewContext<GameActivityAttributes>

    var body: some View {
        switch family {
        case .small, .medium:
            compactScore(context)
        @unknown default:
            compactScore(context)
        }
    }
}

private func compactScore(_ context: ActivityViewContext<GameActivityAttributes>) -> some View {
    let status = context.isStale ? "May be out of date" : context.state.status
    return Group {
        if let away = context.state.awayScore, let home = context.state.homeScore {
            CarPlayScoreView(away: context.attributes.away, home: context.attributes.home,
                             awayScore: away, homeScore: home, status: status)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(context.attributes.away) vs \(context.attributes.home)")
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                Text(status).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(10)
            .accessibilityElement(children: .combine)
        }
    }
}
