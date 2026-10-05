import XCTest
@testable import TinySportsiOS

@MainActor
final class FollowedGameTests: XCTestCase {
    private final class Service: ScoresFetching {
        var response = MockData.scoreboard(for: .nfl, dayOffset: 0)
        var beforeResponse: (() throws -> Void)?
        var dayOffset: Int?

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            XCTFail("Must request the followed game's original scoreboard day")
            return response
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            self.dayOffset = dayOffset
            try beforeResponse?()
            return response
        }
    }

    func testActivityContentFreshnessAndEncoding() throws {
        let now = Date()
        let teams = MockData.scoreboard(for: .nfl, dayOffset: 0).games[0]
        for status in [GameStatus.scheduled, .live, .final] {
            let game = GameSummary(
                id: teams.id, status: status, startTime: now.addingTimeInterval(60),
                displayClock: "", homeTeam: teams.homeTeam, awayTeam: teams.awayTeam
            )
            let followed = FollowedGame(league: .nfl, game: game, scoreboardDay: now, updatedAt: now)
            let content = GameActivityAttributes.content(for: followed)
            XCTAssertEqual(content.state.game, game)
            XCTAssertFalse(content.state.unavailable)
            if status == .final {
                XCTAssertNil(content.staleDate)
            } else {
                XCTAssertEqual(content.staleDate?.timeIntervalSince(now), status == .live ? 20 : 60)
            }
            let data = try JSONEncoder().encode(content.state)
            XCTAssertLessThan(data.count, 4096)
            let decoded = try JSONDecoder().decode(GameActivityAttributes.ContentState.self, from: data)
            XCTAssertEqual(decoded, content.state)
        }
    }

    func testActivityDoesNotPollWithoutSelectionOrWhileInactive() async {
        let service = Service()
        let store = GameLiveActivityStore()
        store.isRequested = true
        await store.run(selected: nil, active: true, service: service)
        XCTAssertFalse(store.isRequested)
        let followed = FollowedGame(
            league: .nfl, game: service.response.games[0], scoreboardDay: Date(), updatedAt: Date()
        )
        store.isRequested = true
        await store.run(selected: followed, active: false, service: service)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await store.run(selected: nil, active: true, service: service)
        }
        await cancelled.value
        XCTAssertTrue(store.isRequested, "A cancelled lifecycle task must not change newer user intent")
        XCTAssertNil(service.dayOffset)
    }

    func testSelectionRefreshCacheAndUnfollow() async throws {
        let suite = "FollowedGameTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = FollowedGameStorage(defaults: defaults)
        let service = Service()
        let response = service.response
        let selected = FollowedGame(
            league: .nfl, game: response.games[0],
            scoreboardDay: Calendar.scoreboard.startOfDay(for: response.updatedAt),
            updatedAt: response.updatedAt.addingTimeInterval(-60)
        )
        try storage.select(selected)
        XCTAssertEqual(FollowedGameStorage(defaults: defaults).selection, selected)
        let now = Calendar.scoreboard.date(byAdding: .day, value: 2, to: response.updatedAt)!
        let refreshed = try await storage.refresh(using: service, now: now)
        XCTAssertEqual(service.dayOffset, -2)
        XCTAssertEqual(refreshed?.updatedAt, response.updatedAt)
        XCTAssertEqual(storage.cachedGame, refreshed)
        XCTAssertEqual(storage.selection, selected, "Widget refresh must not rewrite the app-owned selection")
        XCTAssertEqual(selected.staleDate.timeIntervalSince(selected.updatedAt), 900)

        service.response = ScoreboardResponse(league: .nfl, updatedAt: now, games: [])
        do {
            _ = try await storage.refresh(using: service, now: now)
            XCTFail("A missing game is unavailable, not an empty selection")
        } catch {
            XCTAssertEqual(storage.cachedGame, refreshed)
        }
        try storage.select(nil)
        XCTAssertNil(storage.selection)
        XCTAssertNil(storage.cachedGame, "An unfollow must hide the retained widget cache")
    }

    func testSelectionChangesDuringFetchDoNotRestoreOldGame() async throws {
        let suite = "FollowedGameTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = FollowedGameStorage(defaults: defaults)
        let service = Service()
        let response = service.response
        let first = FollowedGame(
            league: .nfl, game: response.games[0], scoreboardDay: response.updatedAt, updatedAt: response.updatedAt
        )
        let second = FollowedGame(
            league: .nfl, game: response.games[1], scoreboardDay: response.updatedAt, updatedAt: response.updatedAt
        )
        try storage.select(first)
        service.beforeResponse = { try storage.select(second) }
        let changed = try await storage.refresh(using: service)
        XCTAssertEqual(changed, second)
        XCTAssertEqual(storage.selection, second)
        service.beforeResponse = { try storage.select(nil) }
        let unfollowed = try await storage.refresh(using: service)
        XCTAssertNil(unfollowed)
        XCTAssertNil(storage.selection)
    }
}
