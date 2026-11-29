import ActivityKit
import SwiftUI

@MainActor
final class GameActivityController: ObservableObject {
    private typealias ScoreActivity = Activity<GameActivityAttributes>
    private static let maximumActivities = 3
    private static let freshness: TimeInterval = 100

    private var tracked: [String: ScoreActivity] = [:]
    private var suppressedGames: Set<String> = []

    init() {
        for activity in ScoreActivity.activities {
            tracked[activity.attributes.key] = activity
        }
    }

    var trackedLeagues: Set<League> {
        Set(tracked.values.compactMap { League(rawValue: $0.attributes.league) })
    }

    func reconcile(
        boards: [ScoreboardResponse],
        candidates: [ScoresStore.LiveGame],
        pinnedIDs: Set<String>,
        favorites: [League: Set<String>]
    ) async {
        let latest = boards.sorted { $0.updatedAt > $1.updatedAt }
        await updateTracked(from: latest, pinnedIDs: pinnedIDs, favorites: favorites)
        await startEligible(candidates, boards: latest, pinnedIDs: pinnedIDs)
    }

    private func updateTracked(
        from latest: [ScoreboardResponse], pinnedIDs: Set<String>, favorites: [League: Set<String>]
    ) async {
        for (id, activity) in tracked {
            guard !Task.isCancelled else { return }
            guard activity.activityState == .active || activity.activityState == .stale else {
                tracked[id] = nil
                // If the user dismissed it on the Lock Screen, don't immediately put it back.
                suppressedGames.insert(id)
                continue
            }

            let attributes = activity.attributes
            let match = latest.lazy.filter { $0.league.rawValue == attributes.league }
                .compactMap { board in
                    board.games.first { $0.id == attributes.gameID }.map { (board.league, $0, board.updatedAt) }
                }.first
            if let (league, game, updated) = match, game.status == .final {
                tracked[id] = nil
                suppressedGames.insert(id)
                await activity.end(
                    content(for: game, league: league, updatedAt: updated),
                    dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))
                )
                continue
            }

            let followed = League(rawValue: attributes.league).flatMap { favorites[$0] } ?? []
            let teamIDs = [
                attributes.awayID ?? match?.1.awayTeam.id,
                attributes.homeID ?? match?.1.homeTeam.id
            ].compactMap { $0 }
            guard pinnedIDs.contains(id) || !followed.isDisjoint(with: teamIDs) else {
                await stop(id)
                continue
            }

            if let (league, game, updated) = match, game.status == .live {
                let next = content(for: game, league: league, updatedAt: updated)
                if next.state != activity.content.state || next.staleDate != activity.content.staleDate {
                    await activity.update(next)
                }
            }
        }
    }

    private func startEligible(
        _ candidates: [ScoresStore.LiveGame], boards latest: [ScoreboardResponse], pinnedIDs: Set<String>
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        for entry in candidates where tracked[entry.id] == nil && !suppressedGames.contains(entry.id) {
            guard !Task.isCancelled else { return }
            guard let board = latest.first(where: { response in
                response.league == entry.league && response.games.contains { $0.id == entry.game.id }
            }), let game = board.games.first(where: { $0.id == entry.game.id }), game.status == .live,
                board.updatedAt.addingTimeInterval(Self.freshness) > Date() else { continue }

            if tracked.count == Self.maximumActivities {
                // An explicit pin gets a space without jostling the existing favorites every refresh.
                guard pinnedIDs.contains(entry.id),
                      let favorite = tracked.keys.sorted().first(where: { !pinnedIDs.contains($0) }) else { break }
                await stop(favorite)
                guard !Task.isCancelled else { return }
            }
            start(game, league: entry.league, updatedAt: board.updatedAt, key: entry.id)
        }
    }

    private func stop(_ id: String) async {
        if let activity = tracked.removeValue(forKey: id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func start(_ game: GameSummary, league: League, updatedAt: Date, key: String) {
        let attributes = GameActivityAttributes(
            key: key, league: league.rawValue, gameID: game.id,
            away: league == .ufc ? game.awayTeam.name : game.awayTeam.abbreviation,
            home: league == .ufc ? game.homeTeam.name : game.homeTeam.abbreviation,
            awayID: game.awayTeam.id, homeID: game.homeTeam.id
        )
        // ActivityKit may limit the number of active cards. Keep the Scores view usable regardless.
        tracked[key] = try? ScoreActivity.request(
            attributes: attributes, content: content(for: game, league: league, updatedAt: updatedAt), pushType: nil
        )
    }

    private func content(
        for game: GameSummary, league: League, updatedAt: Date
    ) -> ActivityContent<GameActivityAttributes.ContentState> {
        let isFight = league == .ufc
        return ActivityContent(
            state: .init(
                awayScore: isFight ? nil : game.awayTeam.score,
                homeScore: isFight ? nil : game.homeTeam.score,
                status: isFight ? (game.details?.result ?? game.statusText) : game.statusText
            ),
            staleDate: game.status == .final ? nil : updatedAt.addingTimeInterval(Self.freshness)
        )
    }
}
