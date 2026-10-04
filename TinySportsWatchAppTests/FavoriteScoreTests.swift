import XCTest
@testable import TinySports

final class FavoriteScoreTests: XCTestCase {
    func testMigrationKeepsExistingSharedFavoritesAndDoesNotRestoreRemovedOnes() {
        let legacy = makeDefaults()
        let shared = makeDefaults()
        legacy.set(["BUF"], forKey: "favorites.nfl")
        legacy.set(["BOS"], forKey: "favorites.nba")
        legacy.set(["ufc:123": "Fighter"], forKey: "favorites.names")
        shared.set(["NE"], forKey: "favorites.nfl")
        _ = FavoriteScoreData.migratedDefaults(from: legacy, to: shared)
        XCTAssertEqual(shared.stringArray(forKey: "favorites.nfl"), ["NE"])
        XCTAssertEqual(shared.stringArray(forKey: "favorites.nba"), ["BOS"])
        XCTAssertEqual(shared.dictionary(forKey: "favorites.names") as? [String: String], ["ufc:123": "Fighter"])
        shared.set([], forKey: "favorites.nba")
        _ = FavoriteScoreData.migratedDefaults(from: legacy, to: shared)
        XCTAssertEqual(shared.stringArray(forKey: "favorites.nba"), [])
    }

    func testFavoriteTimelineFetchCacheFailureAndRemoval() async {
        let defaults = makeDefaults()
        let board = MockData.scoreboard(for: .nfl, dayOffset: 0)
        let service = ComplicationScoresService(board: board)
        let now = board.updatedAt
        let empty = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertNil(empty.teamID)
        XCTAssertEqual(service.requests, 0)

        defaults.set(["NE", "BUF"], forKey: "favorites.nfl")
        defaults.set(["BOS"], forKey: "favorites.nba")
        let loaded = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertEqual(loaded.league, .nfl)
        XCTAssertEqual(loaded.teamID, "BUF")
        XCTAssertEqual(loaded.game?.awayTeam.score, 17)
        XCTAssertEqual(loaded.updatedAt, now)
        XCTAssertFalse(loaded.isOffline)
        XCTAssertEqual(service.requests, 1)

        service.fails = true
        let cached = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertEqual(cached.game, loaded.game)
        XCTAssertTrue(cached.isOffline)
        let tomorrow = Calendar.scoreboard.autoupdatingDate(forOffset: 1, from: now)
        let expired = await FavoriteScoreData.load(service: service, defaults: defaults, now: tomorrow)
        XCTAssertNil(expired.game)
        XCTAssertEqual(expired.emptyMessage, "Scores unavailable")

        defaults.set(["DAL"], forKey: "favorites.nfl")
        let changed = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertEqual(changed.game?.homeTeam.id, "DAL")
        defaults.set(["UNKNOWN"], forKey: "favorites.nfl")
        service.fails = false
        let noGame = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertNil(noGame.game)
        XCTAssertEqual(noGame.emptyMessage, "No game today")

        defaults.set([], forKey: "favorites.nfl")
        defaults.set([], forKey: "favorites.nba")
        let requestCount = service.requests
        let removed = await FavoriteScoreData.load(service: service, defaults: defaults, now: now)
        XCTAssertNil(removed.game)
        XCTAssertNil(removed.teamID)
        XCTAssertEqual(service.requests, requestCount)
    }

    func testMultipleGamesPreferLiveThenNextScheduledThenLatestFinal() {
        let sample = MockData.scoreboard(for: .nfl, dayOffset: 0).games[0]
        func game(_ id: String, _ status: GameStatus, _ time: TimeInterval) -> GameSummary {
            GameSummary(id: id, status: status, startTime: Date(timeIntervalSince1970: time),
                        displayClock: "", homeTeam: sample.homeTeam, awayTeam: sample.awayTeam)
        }
        let live = game("live", .live, 10)
        let soon = game("soon", .scheduled, 20)
        let later = game("later", .scheduled, 30)
        let final = game("final", .final, 5)
        let oldFinal = game("oldFinal", .final, 0)
        XCTAssertEqual(FavoriteScoreData.preferredGame(in: [soon, final, live], teamID: "BUF"), live)
        XCTAssertEqual(FavoriteScoreData.preferredGame(in: [later, final, soon], teamID: "BUF"), soon)
        XCTAssertEqual(FavoriteScoreData.preferredGame(in: [oldFinal, final], teamID: "BUF"), final)
        XCTAssertNil(FavoriteScoreData.preferredGame(in: [live], teamID: "OTHER"))
    }

    private func makeDefaults() -> UserDefaults {
        let name = "FavoriteScoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }
}

private final class ComplicationScoresService: ScoresFetching {
    let board: ScoreboardResponse
    var requests = 0
    var fails = false

    init(board: ScoreboardResponse) { self.board = board }

    func fetchScores(for league: League) async throws -> ScoreboardResponse {
        XCTFail("Complications must request today explicitly")
        return board
    }

    func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
        requests += 1
        XCTAssertEqual(league, .nfl)
        XCTAssertEqual(dayOffset, 0)
        if fails { throw URLError(.notConnectedToInternet) }
        return board
    }
}
