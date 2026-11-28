import ActivityKit
import SwiftUI

@MainActor
final class GameActivityController: ObservableObject {
    @Published private(set) var trackedKey: String?
    @Published private(set) var notice: String?

    private var tracked: Activity<GameActivityAttributes>?
    private var automaticallyStarted = Set<String>()

    init() {
        tracked = Activity<GameActivityAttributes>.activities.first
        trackedKey = tracked?.attributes.key
    }

    var trackedLeague: League? {
        tracked.flatMap { League(rawValue: $0.attributes.league) }
    }

    func clearNotice() { notice = nil }

    func toggle(_ entry: ScoresStore.LiveGame) async {
        if trackedKey == entry.id {
            // Do not immediately restart an activity the user explicitly ended.
            await stop()
        } else {
            await start(entry)
        }
    }

    func stop() async {
        guard let current = tracked else { return }
        automaticallyStarted.insert(current.attributes.key)
        tracked = nil
        trackedKey = nil
        await current.end(nil, dismissalPolicy: .immediate)
    }

    func reconcile(boards: [ScoreboardResponse], candidates: [ScoresStore.LiveGame], automatic: Bool) async {
        if let current = tracked {
            guard current.activityState == .active || current.activityState == .stale else {
                automaticallyStarted.insert(current.attributes.key)
                tracked = nil
                trackedKey = nil
                return
            }

            let match = boards.filter { $0.league.rawValue == current.attributes.league }
                .sorted { $0.updatedAt > $1.updatedAt }
                .lazy.compactMap { board in
                    board.games.first { $0.id == current.attributes.gameID }.map { (board.league, $0, board.updatedAt) }
                }.first
            if let (league, game, updated) = match {
                let content = activityContent(for: game, league: league, updated: updated)
                if game.status == .final {
                    tracked = nil
                    trackedKey = nil
                    await current.end(content, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60)))
                } else if game.status == .live,
                          current.content.state != content.state || current.content.staleDate != content.staleDate {
                    await current.update(content)
                }
            }
            return
        }

        if automatic, let next = candidates.first(where: { !automaticallyStarted.contains($0.id) }) {
            automaticallyStarted.insert(next.id)
            await start(next)
        }
    }

    @discardableResult
    private func start(_ entry: ScoresStore.LiveGame) async -> Bool {
        guard entry.game.status == .live else { return false }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            notice = "Live Activities are off for TinySports in Settings."
            return false
        }

        notice = nil
        await stop()
        let game = entry.game
        let attributes = GameActivityAttributes(
            key: entry.id, league: entry.league.rawValue, gameID: game.id,
            away: entry.league == .ufc ? game.awayTeam.name : game.awayTeam.abbreviation,
            home: entry.league == .ufc ? game.homeTeam.name : game.homeTeam.abbreviation
        )
        do {
            let activity = try Activity.request(
                attributes: attributes, content: activityContent(for: game, league: entry.league, updated: Date()),
                pushType: nil
            )
            tracked = activity
            trackedKey = entry.id
            return true
        } catch {
            notice = "Couldn’t start the Live Activity. Try again from the game."
            return false
        }
    }

    private func activityContent(
        for game: GameSummary, league: League, updated: Date
    ) -> ActivityContent<GameActivityAttributes.ContentState> {
        let isFight = league == .ufc
        return ActivityContent(
            state: GameActivityAttributes.ContentState(
                awayScore: isFight ? nil : game.awayTeam.score,
                homeScore: isFight ? nil : game.homeTeam.score,
                status: isFight ? (game.details?.result ?? game.statusText) : game.statusText
            ),
            staleDate: game.status == .final ? nil : updated.addingTimeInterval(100)
        )
    }
}
