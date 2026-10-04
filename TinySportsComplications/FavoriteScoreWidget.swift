import OSLog
import SwiftUI
import WidgetKit

extension FavoriteScore: TimelineEntry {}

struct FavoriteScoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> FavoriteScore {
        FavoriteScore(
            date: Date(), league: .nfl, teamID: "BUF",
            game: MockData.scoreboard(for: .nfl, dayOffset: 0).games.first, updatedAt: Date()
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (FavoriteScore) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            Task { completion(await load()) }
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FavoriteScore>) -> Void) {
        Task {
            let entry = await load()
            let next = RefreshPolicy.nextRefreshDate(
                from: entry.date, games: entry.game.map { [$0] } ?? [], dayOffset: 0
            )
            let policy: TimelineReloadPolicy = entry.teamID == nil ? .never : .after(next)
            let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "complication")
            logger.info("Timeline: game=\(entry.game?.id ?? "none", privacy: .public), offline=\(entry.isOffline)")
            completion(Timeline(entries: [entry], policy: policy))
        }
    }

    private func load() async -> FavoriteScore {
        // Bound network time to fit the extension's short execution window.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        return await FavoriteScoreData.load(service: RemoteScoresService(
            baseURL: AppConfiguration.apiBaseURL, session: session
        ))
    }
}

struct FavoriteScoreView: View {
    let entry: FavoriteScore

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let game = entry.game {
                HStack {
                    Text(game.awayTeam.abbreviation)
                    Spacer(minLength: 4)
                    Text(result(for: game.awayTeam, game: game))
                }
                HStack {
                    Text(game.homeTeam.abbreviation)
                    Spacer(minLength: 4)
                    Text(result(for: game.homeTeam, game: game))
                }
                Text(entry.isOffline ? "Offline · \(game.statusText)" : game.statusText)
                    .font(.caption2)
                if let updatedAt = entry.updatedAt {
                    (Text("As of ") + Text(updatedAt, style: .time)).font(.caption2)
                }
            } else {
                Text(entry.teamID ?? "TinySports").bold()
                Text(entry.emptyMessage).font(.caption2)
            }
        }
        .font(.headline.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .containerBackground(for: .widget) { Color.black }
        .accessibilityElement(children: .combine)
    }

    private func result(for team: TeamScore, game: GameSummary) -> String {
        if game.status == .scheduled { return "–" }
        if entry.league == .ufc { return team.winner == true ? "Win" : "–" }
        return String(team.score)
    }
}

@main
struct FavoriteScoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: FavoriteScoreData.widgetKind, provider: FavoriteScoreProvider()) {
            FavoriteScoreView(entry: $0)
        }
        .configurationDisplayName("Favorite Score")
        .description("Today's score for your first favorite in TinySports. Open the app for live updates.")
        .supportedFamilies([.accessoryRectangular])
    }
}
