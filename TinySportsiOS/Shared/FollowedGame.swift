import Foundation

struct FollowedGame: Codable, Equatable, Identifiable {
    let league: League
    let game: GameSummary
    let scoreboardDay: Date
    let updatedAt: Date

    var id: String { "\(league.rawValue):\(game.id)" }

    func dayOffset(from date: Date = Date()) -> Int {
        let calendar = Calendar.scoreboard
        return calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: scoreboardDay)
        ).day ?? 0
    }

    var staleDate: Date {
        RefreshPolicy.nextRefreshDate(from: updatedAt, games: [game], dayOffset: dayOffset(from: updatedAt))
    }

    func refreshed(using service: any ScoresFetching, now: Date = Date()) async throws -> FollowedGame {
        let response = try await service.fetchScores(for: league, dayOffset: dayOffset(from: now))
        try Task.checkCancellation()
        guard response.league == league,
              let game = response.games.first(where: { $0.id == self.game.id }) else {
            throw ScoresServiceError.invalidResponse
        }
        return FollowedGame(league: league, game: game, scoreboardDay: scoreboardDay, updatedAt: response.updatedAt)
    }
}

/// The app owns selection; the widget owns its last fetched snapshot. Keeping
/// separate keys prevents an in-flight widget request from undoing an unfollow.
struct FollowedGameStorage {
    static let widgetKind = "FollowedGame"
    static let shared = FollowedGameStorage(
        defaults: UserDefaults(suiteName: "group.com.redreceipt.tinysports.ios")!
    )
    let defaults: UserDefaults

    var selection: FollowedGame? { read("followedGame") }

    var cachedGame: FollowedGame? {
        guard let selected = selection else { return nil }
        guard let cached = read("widgetSnapshot"), cached.id == selected.id,
              cached.scoreboardDay == selected.scoreboardDay, cached.updatedAt > selected.updatedAt else {
            return selected
        }
        return cached
    }

    func select(_ game: FollowedGame?) throws {
        if let game {
            defaults.set(try JSONEncoder().encode(game), forKey: "followedGame")
        } else {
            defaults.removeObject(forKey: "followedGame")
        }
    }

    @MainActor
    func refresh(using service: any ScoresFetching, now: Date = Date()) async throws -> FollowedGame? {
        guard let selected = selection else { return nil }
        let updated = try await selected.refreshed(using: service, now: now)
        // Selection may change while the widget is fetching.
        guard selection == selected else { return cachedGame }
        if let cached = cachedGame, cached.updatedAt > updated.updatedAt { return cached }
        defaults.set(try JSONEncoder().encode(updated), forKey: "widgetSnapshot")
        return updated
    }

    private func read(_ key: String) -> FollowedGame? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(FollowedGame.self, from: data)
    }
}
