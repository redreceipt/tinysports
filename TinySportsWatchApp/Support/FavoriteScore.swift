import Foundation

struct FavoriteScore {
    let date: Date
    var league: League?
    var teamID: String?
    var game: GameSummary?
    var updatedAt: Date?
    var isOffline = false

    var emptyMessage: String {
        if teamID == nil { return "Choose a favorite in TinySports" }
        return isOffline ? "Scores unavailable" : "No game today"
    }
}

enum FavoriteScoreData {
    static let widgetKind = "FavoriteScore"
    static let defaults = UserDefaults(suiteName: "group.com.redreceipt.tinysports")!

    // Only the app calls this: the extension cannot read the app's old sandbox.
    static func migratedDefaults(
        from legacy: UserDefaults = .standard, to shared: UserDefaults = defaults
    ) -> UserDefaults {
        let keys = League.allCases.map { "favorites.\($0.rawValue)" } + ["favorites.names"]
        if !shared.bool(forKey: "favorites.migrated") {
            for key in keys where shared.object(forKey: key) == nil {
                if let value = legacy.object(forKey: key) { shared.set(value, forKey: key) }
            }
            shared.set(true, forKey: "favorites.migrated")
        }
        return shared
    }

    static func load(
        service: ScoresFetching,
        defaults: UserDefaults = defaults,
        now: Date = Date()
    ) async -> FavoriteScore {
        // ponytail: one deterministic favorite keeps each reload to one request.
        // Add a configurable team only when multiple complication selections are needed.
        guard let league = League.allCases.first(where: {
            !(defaults.stringArray(forKey: "favorites.\($0.rawValue)") ?? []).isEmpty
        }), let teamID = defaults.stringArray(forKey: "favorites.\(league.rawValue)")?.sorted().first else {
            return FavoriteScore(date: now)
        }

        var entry = FavoriteScore(date: now, league: league, teamID: teamID)
        let cacheKey = "complication.scores.\(league.rawValue)"
        let board: ScoreboardResponse
        do {
            board = try await service.fetchScores(for: league, dayOffset: 0)
            if let data = try? JSONEncoder.scoresAPI.encode(board) { defaults.set(data, forKey: cacheKey) }
        } catch {
            entry.isOffline = true
            guard let data = defaults.data(forKey: cacheKey),
                  let cached = try? JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data),
                  Calendar.scoreboard.isDate(cached.updatedAt, inSameDayAs: now) else {
                return entry
            }
            board = cached
        }
        entry.updatedAt = board.updatedAt
        entry.game = preferredGame(in: board.games, teamID: teamID)
        return entry
    }

    static func preferredGame(in games: [GameSummary], teamID: String) -> GameSummary? {
        let priority: [GameStatus: Int] = [.live: 0, .scheduled: 1, .final: 2]
        return games.filter { $0.homeTeam.id == teamID || $0.awayTeam.id == teamID }.sorted {
            if $0.status != $1.status { return priority[$0.status, default: 3] < priority[$1.status, default: 3] }
            if $0.startTime != $1.startTime {
                return $0.status == .final ? $0.startTime > $1.startTime : $0.startTime < $1.startTime
            }
            return $0.id < $1.id
        }.first
    }
}
