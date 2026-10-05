import SwiftUI
import WidgetKit

struct FollowedGameEntry: TimelineEntry {
    let date: Date
    let followed: FollowedGame?
    var unavailable = false

    var isStale: Bool {
        unavailable || followed.map { date >= $0.staleDate } == true
    }
}

struct FollowedGameProvider: TimelineProvider {
    private let storage = FollowedGameStorage.shared

    func placeholder(in context: Context) -> FollowedGameEntry {
        FollowedGameEntry(date: Date(), followed: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (FollowedGameEntry) -> Void) {
        completion(FollowedGameEntry(date: Date(), followed: storage.cachedGame))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FollowedGameEntry>) -> Void) {
        Task {
            let entry: FollowedGameEntry
            do {
                let service = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
                let game = try await storage.refresh(using: service)
                entry = FollowedGameEntry(date: Date(), followed: game)
            } catch {
                entry = FollowedGameEntry(date: Date(), followed: storage.cachedGame, unavailable: true)
            }
            guard let followed = entry.followed else {
                completion(Timeline(entries: [entry], policy: .never))
                return
            }
            var entries = [entry]
            if !entry.isStale {
                // The warning still appears if WidgetKit postpones our next fetch.
                entries.append(FollowedGameEntry(date: followed.staleDate, followed: followed))
            }
            let next = RefreshPolicy.nextRefreshDate(
                from: entry.date, games: [followed.game], dayOffset: followed.dayOffset(from: entry.date)
            )
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}

@main
struct FollowedGameWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: FollowedGameStorage.widgetKind, provider: FollowedGameProvider()) { entry in
            FollowedGameWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Followed Game")
        .description("Scores for the game you follow in TinySports. Updates are scheduled by iOS.")
        .supportedFamilies([.systemSmall])
    }
}

private struct FollowedGameWidgetView: View {
    let entry: FollowedGameEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let followed = entry.followed {
                Text("\(followed.league.title) · \(followed.game.statusText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                ForEach([followed.game.awayTeam, followed.game.homeTeam]) { team in
                    HStack {
                        Text(followed.league == .ufc ? team.name : team.abbreviation)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        if followed.league == .ufc {
                            if followed.game.status == .final, team.winner == true {
                                Image(systemName: "checkmark").accessibilityLabel("Winner")
                            }
                        } else if followed.game.status != .scheduled {
                            Text(team.score, format: .number).monospacedDigit()
                        }
                    }
                    .font(.headline)
                }
                Spacer(minLength: 0)
                if entry.isStale {
                    Text("May be out of date").font(.caption2)
                }
                Text("Updated \(followed.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Label("TinySports", systemImage: "sportscourt").font(.headline)
                Text("No followed game").font(.caption)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
