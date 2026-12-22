import XCTest
@testable import TinySports

@MainActor
final class ScoreStoreTests: XCTestCase {
    private struct StubScoresService: ScoresFetching {
        let responses: [League: [Int: ScoreboardResponse]]

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            let leagueResponses = responses[league] ?? [:]
            return ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: leagueResponses.values.flatMap(\.games)
            )
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            responses[league]?[dayOffset] ?? ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: []
            )
        }
    }

    private struct ThrowingScoresService: ScoresFetching {
        let error: Error

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            throw error
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            throw error
        }
    }

    private actor BlockingScoresService: ScoresFetching {
        let selectedDayOffset: Int
        let response: ScoreboardResponse
        private var selectedDayContinuation: CheckedContinuation<Void, Never>?
        private var isReleased = false

        init(selectedDayOffset: Int, response: ScoreboardResponse) {
            self.selectedDayOffset = selectedDayOffset
            self.response = response
        }

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            response
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            guard league == response.league, dayOffset == selectedDayOffset else {
                return ScoreboardResponse(league: league, updatedAt: response.updatedAt, games: [])
            }

            if !isReleased {
                await withCheckedContinuation { continuation in
                    selectedDayContinuation = continuation
                }
            }

            return response
        }

        func releaseSelectedDay() {
            isReleased = true
            selectedDayContinuation?.resume()
            selectedDayContinuation = nil
        }
    }

    private actor CountingScoresService: ScoresFetching {
        private(set) var calls: [(league: League, dayOffset: Int)] = []
        private var responses: [League: [Int: ScoreboardResponse]] = [:]

        func setResponses(_ responses: [League: [Int: ScoreboardResponse]]) {
            self.responses = responses
        }

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: []
            )
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            calls.append((league, dayOffset))
            return responses[league]?[dayOffset] ?? ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: []
            )
        }

        func count(for league: League, dayOffset: Int) -> Int {
            calls.filter { $0.league == league && $0.dayOffset == dayOffset }.count
        }

        func totalCount(for league: League) -> Int {
            calls.filter { $0.league == league }.count
        }
    }

    private actor DelayedCountingService: ScoresFetching {
        let response: ScoreboardResponse
        private(set) var selectedDayCalls = 0

        init(response: ScoreboardResponse) {
            self.response = response
        }

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            response
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            if dayOffset == 0 { selectedDayCalls += 1 }
            try? await Task.sleep(for: .milliseconds(200))
            return response
        }
    }

    private actor FlakyDefaultScoresService: ScoresFetching {
        let response: ScoreboardResponse
        private var defaultCalls = 0

        init(response: ScoreboardResponse) {
            self.response = response
        }

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            defaultCalls += 1

            if defaultCalls == 1 {
                throw URLError(.timedOut)
            }

            return response
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: []
            )
        }

        func defaultFetchCount() -> Int {
            defaultCalls
        }
    }

    private actor BlockingDefaultScoresService: ScoresFetching {
        let response: ScoreboardResponse
        private var defaultFetchStarted = false
        private var defaultContinuation: CheckedContinuation<Void, Never>?

        init(response: ScoreboardResponse) {
            self.response = response
        }

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            guard league == .nba else {
                return ScoreboardResponse(
                    league: league,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: []
                )
            }

            defaultFetchStarted = true
            await withCheckedContinuation { continuation in
                defaultContinuation = continuation
            }

            return response
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            ScoreboardResponse(
                league: league,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: []
            )
        }

        func hasStartedDefaultFetch() -> Bool {
            defaultFetchStarted
        }

        func releaseDefaultFetch() {
            defaultContinuation?.resume()
            defaultContinuation = nil
        }
    }

    private func makeIsolatedDefaults(testName: String = #function) -> UserDefaults {
        let defaults = UserDefaults(suiteName: testName)!
        defaults.removePersistentDomain(forName: testName)
        return defaults
    }

    private func makeLeagueDefaults(_ league: League, testName: String = #function) -> UserDefaults {
        let defaults = makeIsolatedDefaults(testName: testName)
        defaults.set(league.rawValue, forKey: "scores.selectedLeague")
        return defaults
    }

    private func writeCache(_ entries: [ScoresStore.CachedScoreboard], defaults: UserDefaults) throws {
        var dict = [String: ScoresStore.CachedScoreboard]()
        for entry in entries {
            dict["\(entry.response.league.rawValue):\(entry.dayOffset)"] = entry
        }
        defaults.set(try JSONEncoder.scoresAPI.encode(dict), forKey: ScoresStore.boardCacheKey)
    }

    private func cachedEntry(
        league: League = .nfl,
        dayOffset: Int,
        status: GameStatus,
        cachedAt: Date
    ) -> ScoresStore.CachedScoreboard {
        ScoresStore.CachedScoreboard(
            response: ScoreboardResponse(
                league: league,
                updatedAt: cachedAt,
                games: [makeGame(status: status, dayOffset: dayOffset)]
            ),
            dayOffset: dayOffset,
            cachedAt: cachedAt
        )
    }

    func testCachedBoardsHydrateOnLaunchBeforeNetwork() throws {
        let defaults = makeIsolatedDefaults()
        try writeCache([cachedEntry(dayOffset: 0, status: .live, cachedAt: Date())], defaults: defaults)

        let throwing = ThrowingScoresService(error: URLError(.notConnectedToInternet))
        let store = ScoresStore(service: throwing, userDefaults: defaults)

        XCTAssertEqual(store.games(for: .nfl, dayOffset: 0).count, 1)
        XCTAssertNil(store.fetchFailure(for: 0))
    }

    func testStaleSameDayCacheHydratesButPreviousDayDrops() throws {
        let defaults = makeIsolatedDefaults()
        // Midday ET: safely inside one scoreboard day, even minus 1h.
        let now = Date(timeIntervalSince1970: 1_742_822_400)
        try writeCache([
            cachedEntry(dayOffset: 0, status: .live, cachedAt: now.addingTimeInterval(-3_600)),
            cachedEntry(dayOffset: -1, status: .final, cachedAt: now.addingTimeInterval(-86_400))
        ], defaults: defaults)

        let boards = ScoresStore.loadCachedBoards(from: defaults, now: now)

        XCTAssertEqual(boards[ScoresStore.ScoreboardKey(league: .nfl, dayOffset: 0)]?.response.games.count, 1)
        XCTAssertEqual(boards[ScoresStore.ScoreboardKey(league: .nfl, dayOffset: 0)]?.cachedAt,
                       now.addingTimeInterval(-3_600))
        XCTAssertNil(boards[ScoresStore.ScoreboardKey(league: .nfl, dayOffset: -1)])
    }

    func testCacheMovesOvernightGamesToTheirNewEasternOffsets() throws {
        let defaults = makeIsolatedDefaults()
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-26T05:01:00Z"))
        let beforeMidnight = now.addingTimeInterval(-120)
        try writeCache([
            cachedEntry(dayOffset: 0, status: .final, cachedAt: beforeMidnight),
            cachedEntry(dayOffset: 1, status: .scheduled, cachedAt: beforeMidnight)
        ], defaults: defaults)

        let boards = ScoresStore.loadCachedBoards(from: defaults, now: now)
        XCTAssertEqual(boards[.init(league: .nfl, dayOffset: -1)]?.response.games.first?.status, .final)
        XCTAssertEqual(boards[.init(league: .nfl, dayOffset: 0)]?.response.games.first?.status, .scheduled)
        XCTAssertNil(boards[.init(league: .nfl, dayOffset: 1)])
    }

    func testFreshCachedBoardSkipsRefetchOnLaunch() async throws {
        let defaults = makeIsolatedDefaults()
        try writeCache([cachedEntry(dayOffset: 0, status: .live, cachedAt: Date())], defaults: defaults)
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: defaults)

        await store.refresh(league: .nfl, dayOffset: 0)

        let todayCount = await service.count(for: .nfl, dayOffset: 0)
        XCTAssertEqual(todayCount, 0)
    }

    func testCachedFutureOffsetDoesNotLeakAcrossLeagues() throws {
        let defaults = makeIsolatedDefaults()
        try writeCache([cachedEntry(league: .nba, dayOffset: 10, status: .scheduled, cachedAt: Date())],
                       defaults: defaults)

        let throwing = ThrowingScoresService(error: URLError(.notConnectedToInternet))
        let store = ScoresStore(service: throwing, userDefaults: defaults)

        XCTAssertEqual(store.selectedLeague, .nfl)
        XCTAssertFalse(store.availableDayOffsets.contains(10))
    }

    func testStaleScoresSurviveRefreshFailure() async throws {
        let defaults = makeIsolatedDefaults()
        let seed = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)
        await seed.refresh(league: .nfl, dayOffset: 0)
        XCTAssertFalse(seed.games(for: .nfl, dayOffset: 0).isEmpty)
        seed.setActive(false)

        let failing = ThrowingScoresService(error: URLError(.notConnectedToInternet))
        let store = ScoresStore(service: failing, userDefaults: defaults)
        XCTAssertFalse(store.games(for: .nfl, dayOffset: 0).isEmpty)

        await store.refreshCurrentLeague()

        XCTAssertFalse(store.games(for: .nfl, dayOffset: 0).isEmpty)
    }

    private func waitUntil(
        _ message: String = "Timed out waiting for condition",
        timeoutNanoseconds: UInt64 = 500_000_000,
        condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = ContinuousClock.now + .nanoseconds(Int64(timeoutNanoseconds))

        while !condition() {
            if ContinuousClock.now >= deadline {
                XCTFail(message)
                return
            }

            await Task.yield()
        }
    }

    private func makeGame(
        id: String = "game-1",
        status: GameStatus,
        startTime: Date = Date(timeIntervalSince1970: 1_710_003_600)
    ) -> GameSummary {
        GameSummary(
            id: id,
            status: status,
            startTime: startTime,
            displayClock: status == .live ? "Q3 08:21" : "",
            homeTeam: TeamScore(id: "KC", name: "Kansas City Chiefs", abbreviation: "KC", score: 14),
            awayTeam: TeamScore(id: "BAL", name: "Baltimore Ravens", abbreviation: "BAL", score: 10)
        )
    }

    private func makeGame(id: String = "game-1", status: GameStatus, dayOffset: Int) -> GameSummary {
        makeGame(
            id: id,
            status: status,
            startTime: Calendar.scoreboard.autoupdatingDate(forOffset: dayOffset).addingTimeInterval(3_600)
        )
    }

    func testLiveFootballAndBasketballCardsOmitPlayByPlay() {
        var game = makeGame(status: .live)
        game.details = GameDetails(
            situation: "KC ball · 3rd & 2 at BAL 17", lastPlay: "Pass incomplete",
            downAndDistance: "3rd & 2", ballSpot: "BAL 17"
        )
        XCTAssertNil(game.cardContext(for: .nfl))
        XCTAssertNil(game.cardContext(for: .nba))
    }

    func testScoreboardResponseDecodesISO8601Dates() throws {
        let json = """
        {
          "league": "nfl",
          "updatedAt": "2026-03-24T18:00:00Z",
          "games": [
            {
              "id": "game-1",
              "status": "live",
              "startTime": "2026-03-24T17:00:00Z",
              "displayClock": "Q3 08:21",
              "homeTeam": { "id": "NE", "name": "New England Patriots", "abbreviation": "NE", "score": 14 },
              "awayTeam": { "id": "BUF", "name": "Buffalo Bills", "abbreviation": "BUF", "score": 17 }
            }
          ]
        }
        """

        let data = Data(json.utf8)
        let decoded = try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)

        XCTAssertEqual(decoded.league, .nfl)
        XCTAssertEqual(decoded.games.first?.homeTeam.abbreviation, "NE")
    }

    func testScoreboardResponseDecodesFractionalSecondDates() throws {
        let json = """
        {
          "league": "nfl",
          "updatedAt": "2026-03-24T19:41:19.079Z",
          "games": [
            {
              "id": "game-1",
              "status": "final",
              "startTime": "2026-03-24T17:00:00Z",
              "displayClock": "Final",
              "homeTeam": { "id": "NE", "name": "New England Patriots", "abbreviation": "NE", "score": 14 },
              "awayTeam": { "id": "BUF", "name": "Buffalo Bills", "abbreviation": "BUF", "score": 17 }
            }
          ]
        }
        """

        let data = Data(json.utf8)
        let decoded = try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)

        XCTAssertEqual(decoded.league, .nfl)
        XCTAssertEqual(decoded.games.first?.status, .final)
    }

    func testScoreboardResponseDecodesMinutePrecisionDates() throws {
        let json = """
        {
          "league": "nfl",
          "updatedAt": "2026-03-24T19:41:19.079Z",
          "games": [
            {
              "id": "game-1",
              "status": "scheduled",
              "startTime": "2026-02-08T23:30Z",
              "displayClock": "",
              "homeTeam": { "id": "NE", "name": "New England Patriots", "abbreviation": "NE", "score": 0 },
              "awayTeam": { "id": "SEA", "name": "Seattle Seahawks", "abbreviation": "SEA", "score": 0 }
            }
          ]
        }
        """

        let data = Data(json.utf8)
        let decoded = try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)

        XCTAssertEqual(decoded.games.first?.status, .scheduled)
        XCTAssertEqual(decoded.games.first?.awayTeam.id, "SEA")
    }

    func testWatchLinksPutLiveTVServiceFirstOnlyForNationalTVGames() throws {
        let json = """
        {
          "id": "401", "status": "live", "startTime": "2026-12-12T17:00:00Z", "displayClock": "Q1",
          "homeTeam": { "id": "UGA", "name": "Georgia", "abbreviation": "UGA", "score": 7 },
          "awayTeam": { "id": "BAMA", "name": "Alabama", "abbreviation": "BAMA", "score": 3 },
          "details": {
            "nationalTV": true,
            "liveTVLinks": { "youTubeTV": "https://tv.youtube.com/watch/Ss3IZh2dQ2Y" },
            "watchLinks": [{ "name": "ESPN", "url": "https://www.espn.com/college-football/game/_/gameId/401" }]
          }
        }
        """
        var game = try JSONDecoder.scoresAPI.decode(GameSummary.self, from: Data(json.utf8))

        XCTAssertEqual(game.watchLinks(liveTV: .youTubeTV).map(\.name), ["YouTube TV", "ESPN"])
        XCTAssertEqual(game.watchLinks(liveTV: nil).map(\.name), ["ESPN"])
        // The game's channel link replaces the service's home page; other services keep theirs.
        XCTAssertEqual(game.watchLinks(liveTV: .youTubeTV).first?.url, "https://tv.youtube.com/watch/Ss3IZh2dQ2Y")
        XCTAssertEqual(game.watchLinks(liveTV: .fubo).first?.url, "https://www.fubo.tv/")

        game.details?.nationalTV = nil
        XCTAssertEqual(game.watchLinks(liveTV: .youTubeTV).map(\.name), ["ESPN"])

        let final = GameSummary(id: game.id, status: .final, startTime: game.startTime, displayClock: "Final",
                                homeTeam: game.homeTeam, awayTeam: game.awayTeam, details: game.details)
        XCTAssertTrue(final.watchLinks(liveTV: .youTubeTV).isEmpty)
    }

    func testScheduledGameStatusTextShowsOnlyTime() {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        let game = GameSummary(
            id: "game-1",
            status: .scheduled,
            startTime: formatter.date(from: "2026-02-08T23:30:00Z")!,
            displayClock: "",
            homeTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 0),
            awayTeam: TeamScore(id: "SEA", name: "Seattle Seahawks", abbreviation: "SEA", score: 0)
        )

        let statusText = game.scheduledStatusText(
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(secondsFromGMT: 0)!
        )

        XCTAssertTrue(statusText.contains("11:30"))
        XCTAssertFalse(statusText.contains("Feb"))
        XCTAssertFalse(statusText.contains("8"))
    }

    func testFavoriteNamesRoundTripForStableIds() {
        let defaults = makeIsolatedDefaults()
        let store = FavoritesStore(userDefaults: defaults)

        store.toggle(teamID: "5063403", name: "Yazmin Jauregui", in: .ufc)
        XCTAssertEqual(store.favoriteName(for: "5063403", in: .ufc), "Yazmin Jauregui")

        let reloaded = FavoritesStore(userDefaults: defaults)
        XCTAssertEqual(reloaded.favoriteName(for: "5063403", in: .ufc), "Yazmin Jauregui")

        reloaded.toggle(teamID: "5063403", in: .ufc)
        XCTAssertNil(reloaded.favoriteName(for: "5063403", in: .ufc))
    }

    func testUFCFinalMockFightMarksWinner() {
        let games = MockData.scoreboard(for: .ufc, dayOffset: -1).games

        XCTAssertEqual(games.count, 1)
        XCTAssertEqual(games.first?.homeTeam.winner, true)
        XCTAssertEqual(games.first?.awayTeam.winner, false)
    }

    func testFavoritesPersistenceUsesLeagueBuckets() {
        let defaults = makeIsolatedDefaults()

        let store = FavoritesStore(userDefaults: defaults)
        store.toggle(teamID: "BUF", in: .nfl)
        store.toggle(teamID: "LAL", in: .nba)

        XCTAssertTrue(store.isFavorite(teamID: "BUF", in: .nfl))
        XCTAssertTrue(store.isFavorite(teamID: "LAL", in: .nba))
        XCTAssertFalse(store.isFavorite(teamID: "LAL", in: .nfl))
    }

    func testTeamCatalogFiltersByNameAndAbbreviation() {
        XCTAssertEqual(TeamCatalog.teams(for: .nfl, matching: "patriots").map(\.id), ["NE"])
        XCTAssertEqual(TeamCatalog.teams(for: .nfl, matching: "buf").map(\.id), ["BUF"])
        XCTAssertEqual(TeamCatalog.teams(for: .nba, matching: "  lakers  ").map(\.id), ["LAL"])
        XCTAssertEqual(TeamCatalog.teams(for: .cbb, matching: "clemson").map(\.id), ["CLEM"])
        XCTAssertTrue(TeamCatalog.teams(for: .mlb, matching: "not-a-team").isEmpty)
    }

    func testSelectedLeaguePersistsAcrossStoreInstances() {
        let defaults = makeIsolatedDefaults()

        let store = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)
        store.selectedLeague = .mlb

        let reloadedStore = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)

        XCTAssertEqual(reloadedStore.selectedLeague, .mlb)
    }

    func testDisplayedGamesShowsFavoritesFirst() async {
        let store = ScoresStore(service: PreviewScoresService(), userDefaults: makeIsolatedDefaults())

        await store.refreshCurrentLeague()

        let games = store.displayedGames(for: ["BUF"], dayOffset: 0)

        XCTAssertEqual(games.count, 2)
        XCTAssertEqual(games.first?.awayTeam.id, "BUF")
    }

    func testDisplayedGamesOrdersFavoritesThenLiveThenRest() async {
        let games = [
            makeGame(id: "early-final", status: .final, startTime: Date(timeIntervalSince1970: 1)),
            makeGame(id: "live", status: .live, startTime: Date(timeIntervalSince1970: 2)),
            makeGame(id: "late-scheduled", status: .scheduled, startTime: Date(timeIntervalSince1970: 3)),
            GameSummary(
                id: "favorite-scheduled", status: .scheduled, startTime: Date(timeIntervalSince1970: 4),
                displayClock: "",
                homeTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 0),
                awayTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 0)
            )
        ]
        let service = StubScoresService(responses: [
            .nfl: [0: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: games)]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())
        await store.refreshCurrentLeague()

        XCTAssertEqual(
            store.displayedGames(for: ["BUF"], dayOffset: 0).map(\.id),
            ["favorite-scheduled", "live", "early-final", "late-scheduled"]
        )
    }

    func testLiveGamesCollectAllLeaguesWithFavoritesFirst() async {
        let favoriteLive = GameSummary(
            id: "mlb-live", status: .live, startTime: Date(timeIntervalSince1970: 3), displayClock: "Top 5th",
            homeTeam: TeamScore(id: "LAD", name: "Los Angeles Dodgers", abbreviation: "LAD", score: 1),
            awayTeam: TeamScore(id: "SF", name: "San Francisco Giants", abbreviation: "SF", score: 0)
        )
        let board = { (league: League, games: [GameSummary]) in
            ScoreboardResponse(league: league, updatedAt: Date(), games: games)
        }
        let service = StubScoresService(responses: [
            .nfl: [0: board(.nfl, [
                makeGame(id: "nfl-live", status: .live, startTime: Date(timeIntervalSince1970: 2)),
                makeGame(id: "nfl-final", status: .final, startTime: Date(timeIntervalSince1970: 0))
            ])],
            // Started yesterday Eastern, still live after midnight.
            .nba: [-1: board(.nba, [
                makeGame(id: "nba-live", status: .live, startTime: Date(timeIntervalSince1970: 1))
            ])],
            .mlb: [0: board(.mlb, [favoriteLive])]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)

        await store.refreshVisibleRange()

        XCTAssertTrue(store.hasLoadedLive)
        XCTAssertEqual(
            store.liveGames(for: [.mlb: ["LAD"]]).map(\.id),
            ["mlb:mlb-live", "nba:nba-live", "nfl:nfl-live"]
        )
    }

    func testScheduleSectionsIncludeFavoritesAcrossLeaguesAndStatuses() async {
        let favorite = TeamScore(id: "fav", name: "Favorite", abbreviation: "FAV", score: 1)
        let opponent = TeamScore(id: "other", name: "Other", abbreviation: "OTH", score: 0)
        let game = { (id: String, status: GameStatus, followed: Bool) in
            GameSummary(id: id, status: status, startTime: Date(timeIntervalSince1970: 1),
                        displayClock: "", homeTeam: followed ? favorite : opponent, awayTeam: opponent)
        }
        let service = StubScoresService(responses: [
            .nfl: [
                0: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [
                    game("live", .live, true), game("ignored", .scheduled, false)
                ]),
                -1: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [
                    game("final", .final, true), game("live", .live, true)
                ])
            ],
            .nba: [
                1: ScoreboardResponse(league: .nba, updatedAt: Date(), games: [game("tomorrow", .scheduled, true)])
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())
        await store.refreshSchedule(leagues: [.nfl, .nba], offsets: [-1, 0, 1])
        let sections = store.scheduleSections(leagues: [.nfl, .nba], favorites: [.nfl: ["fav"], .nba: ["fav"]])
        XCTAssertEqual(sections.map(\.offset), [0, 1, -1])
        XCTAssertEqual(sections.flatMap(\.games).map(\.id), ["nfl:live", "nba:tomorrow", "nfl:final"])
        XCTAssertEqual(store.scheduleSections(leagues: [.nfl]).flatMap(\.games).count, 3)
    }

    func testCloudMergeCombinesIndependentFavoritesAndKeepsDeletes() throws {
        typealias Doc = CloudSettingsDocument
        let clemson = Doc.Favorite(league: .cfb, teamID: "CLEM", name: "Clemson")
        let buffalo = Doc.Favorite(league: .nfl, teamID: "BUF", name: "Buffalo Bills")
        var local = Doc()
        var remote = Doc()
        local.favorites[clemson.id] = .init(value: clemson, editedAt: Date(timeIntervalSince1970: 10), device: "phone")
        remote.favorites[buffalo.id] = .init(value: buffalo, editedAt: Date(timeIntervalSince1970: 20), device: "watch")
        var merged = local.merged(with: remote)
        XCTAssertEqual(Set(merged.favorites.values.compactMap { $0.value?.id }), [clemson.id, buffalo.id])
        remote.favorites[clemson.id] = .init(value: nil, editedAt: Date(timeIntervalSince1970: 30), device: "watch")
        merged = merged.merged(with: remote)
        XCTAssertNil(merged.favorites[clemson.id]?.value)
        XCTAssertEqual(try JSONDecoder().decode(Doc.self, from: JSONEncoder().encode(merged)), merged)
        XCTAssertEqual(merged.merged(with: local), merged)
    }

    func testCloudPinsRemoveAndPreserveOrderWithoutResurrectingUnpinnedGame() {
        typealias Doc = CloudSettingsDocument
        let game = makeGame(id: "shared", status: .live, startTime: Date(timeIntervalSince1970: 2))
        let nfl = Doc.Pin(league: .nfl, game: game)
        let cfb = Doc.Pin(league: .cfb, game: game)
        var local = Doc()
        var remote = Doc()
        let first = Date(timeIntervalSince1970: 10)
        let second = Date(timeIntervalSince1970: 20)
        local.pins["nfl:shared"] = .init(value: nfl, editedAt: first, device: "phone")
        local.pins["cfb:shared"] = .init(value: cfb, editedAt: second, device: "watch")
        XCTAssertEqual(local.activePins.map(\.league), [.cfb, .nfl])
        remote.pins["nfl:shared"] = .init(value: nil, editedAt: first, device: "watch")
        XCTAssertEqual(local.merged(with: remote).activePins.map(\.league), [.cfb])
        XCTAssertEqual(remote.merged(with: local).activePins.map(\.league), [.cfb])
    }

    func testCloudPreferencesApplyWithoutSendingEventsOrChangingCurrentBoard() {
        let defaults = makeIsolatedDefaults()
        let favorites = FavoritesStore(userDefaults: defaults)
        let scores = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)
        favorites.onCloudFavoriteChange = { _, _, _, _ in XCTFail("Remote import should not echo") }
        scores.onCloudPinChange = { _, _, _ in XCTFail("Remote import should not echo") }
        scores.onCloudLeagueChange = { _ in XCTFail("Remote import should not echo") }
        favorites.applyCloudFavorites([.init(league: .cfb, teamID: "CLEM", name: "Clemson")])
        XCTAssertTrue(favorites.isFavorite(teamID: "CLEM", in: .cfb))
        XCTAssertEqual(favorites.favoriteName(for: "CLEM", in: .cfb), "Clemson")
        scores.applyCloudPins([.init(league: .nfl, game: makeGame(status: .live, dayOffset: 0))])
        XCTAssertEqual(scores.pinnedGames.count, 1)
        scores.applyCloudLeague(.nba)
        XCTAssertEqual(scores.currentFilter, .league(.nfl))
        XCTAssertEqual(defaults.string(forKey: "scores.selectedLeague"), League.nba.rawValue)
    }

    func testNativePagerOrderAndAdjacentContent() {
        typealias Filter = ScoresStore.Filter
        XCTAssertEqual(Filter.ordered, [.live, .favorites] + League.allCases.map(Filter.league))
        XCTAssertEqual(Filter.ordered.filter { $0.isNear(.live) }, [.live, .favorites])
        XCTAssertEqual(Filter.ordered.filter { $0.isNear(.favorites) }, [.live, .favorites, .league(.nfl)])
        XCTAssertEqual(Filter.ordered.filter { $0.isNear(.league(.ufc)) }, [.league(.cbb), .league(.ufc)])
    }

    func testPinsPersistAcrossLaunchesAndAreScopedToLeague() {
        let defaults = makeIsolatedDefaults()
        let game = makeGame(status: .scheduled, dayOffset: 0)
        let store = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)

        store.togglePin(game, league: .nfl)
        store.togglePin(game, league: .cfb)

        let reopened = ScoresStore(service: PreviewScoresService(), userDefaults: defaults, showsLive: true)
        XCTAssertEqual(reopened.pinnedGames.map(\.league), [.cfb, .nfl])
        XCTAssertTrue(reopened.isPinned(game, league: .nfl))
        reopened.togglePin(game, league: .nfl)
        XCTAssertFalse(reopened.isPinned(game, league: .nfl))
        XCTAssertTrue(reopened.isPinned(game, league: .cfb))
    }

    func testPinsAreScopedToRelevantBoardsWithoutASeparateTab() {
        let store = ScoresStore(service: PreviewScoresService(), userDefaults: makeIsolatedDefaults())
        let ongoing = makeGame(id: "live", status: .live, dayOffset: 0)
        let upcoming = makeGame(id: "upcoming", status: .scheduled, dayOffset: 1)
        let finished = makeGame(id: "final", status: .final, dayOffset: -1)
        store.togglePin(ongoing, league: .nfl)
        store.togglePin(upcoming, league: .nfl)
        store.togglePin(finished, league: .cfb)

        XCTAssertEqual(store.pinnedGames(for: .favorites).count, 3)
        XCTAssertEqual(store.pinnedGames(for: .live).map(\.game.id), ["live"])
        XCTAssertEqual(store.pinnedGames(for: .league(.nfl)).map(\.game.id), ["upcoming", "live"])
        XCTAssertEqual(store.pinnedGames(for: .league(.nfl), dayOffset: 1).map(\.game.id), ["upcoming"])
        XCTAssertTrue(store.pinnedGames(for: .league(.cfb), dayOffset: 0).isEmpty)
    }

    func testPinsRefreshFromScoreboardWithoutFetchingOtherLeagues() async {
        let scheduled = makeGame(status: .scheduled, dayOffset: 0)
        let live = makeGame(status: .live, dayOffset: 0)
        let service = StubScoresService(responses: [
            .nfl: [0: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [live])]
        ])
        let defaults = makeIsolatedDefaults()
        let store = ScoresStore(service: service, userDefaults: defaults)
        store.togglePin(scheduled, league: .nfl)
        store.showFavorites(leagues: [])

        await store.refreshVisibleRange()
        XCTAssertEqual(store.pinnedGames.first?.game.status, .live)
        XCTAssertEqual(store.boards.count, 1)
        let reopened = ScoresStore(service: service, userDefaults: defaults)
        XCTAssertEqual(reopened.pinnedGames.first?.game.status, .live)
    }

    func testNativePageSelectionCommitsToTheStore() {
        let store = ScoresStore(service: PreviewScoresService(), userDefaults: makeIsolatedDefaults(), showsLive: true)

        store.selectFilter(.favorites, favoriteLeagues: [.cfb])
        XCTAssertEqual(store.currentFilter, .favorites)
        XCTAssertEqual(store.favoriteScheduleLeagues, [.cfb])

        store.selectFilter(.league(.nfl), favoriteLeagues: [.cfb])
        XCTAssertEqual(store.currentFilter, .league(.nfl))

        store.selectFilter(.live, favoriteLeagues: [.cfb])
        XCTAssertEqual(store.currentFilter, .live)
    }

    func testFavoritesFetchOnlyLeaguesWithFollowedTeams() async {
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)
        store.showFavorites(leagues: [.cfb])
        await store.refreshVisibleRange()

        XCTAssertFalse(store.showsLive)
        XCTAssertTrue(store.hasLoadedSchedule(leagues: [.cfb]))
        let cfbCount = await service.totalCount(for: .cfb)
        let nflCount = await service.totalCount(for: .nfl)
        XCTAssertEqual(cfbCount, ScoresStore.scheduleOffsets.count)
        XCTAssertEqual(nflCount, 0)
    }

    func testLiveActivitiesOnlyIncludePinsAndFavoritesWithPinsFirst() async {
        let favorite = GameSummary(
            id: "followed", status: .live, startTime: Date(timeIntervalSince1970: 2), displayClock: "Q4",
            homeTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 0),
            awayTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 0)
        )
        let service = StubScoresService(responses: [
            .nfl: [0: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [
                favorite, makeGame(id: "picked", status: .live, dayOffset: 0),
                makeGame(id: "unrelated", status: .live, dayOffset: 0),
                makeGame(id: "final", status: .final, dayOffset: 0)
            ])]
        ])
        let scores = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)
        await scores.refreshVisibleRange()

        let results = scores.activityCandidates(favorites: [.nfl: ["BUF"]], pinnedIDs: ["nfl:picked", "nfl:final"])
        XCTAssertEqual(results.map(\.id), ["nfl:picked", "nfl:followed"])
        XCTAssertTrue(scores.activityCandidates(favorites: [:], pinnedIDs: []).isEmpty)
    }

    func testLiveGamesSortByExcitementAfterFavorites() async {
        var dull = makeGame(id: "dull", status: .live, startTime: Date(timeIntervalSince1970: 1))
        dull.excitement = 0.2
        var thriller = makeGame(id: "thriller", status: .live, startTime: Date(timeIntervalSince1970: 2))
        thriller.excitement = 4.5
        // Older API responses have no score and sort last.
        let unscored = makeGame(id: "unscored", status: .live, startTime: Date(timeIntervalSince1970: 0))
        var favorite = GameSummary(
            id: "favorite", status: .live, startTime: Date(timeIntervalSince1970: 3), displayClock: "Q1 12:00",
            homeTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 0),
            awayTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 0)
        )
        favorite.excitement = 0.1
        let service = StubScoresService(responses: [
            .nfl: [0: ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [dull, thriller, unscored, favorite])]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)

        await store.refreshVisibleRange()

        let expected = ["favorite", "thriller", "dull", "unscored"]
        XCTAssertEqual(store.liveGames(for: [.nfl: ["BUF"]]).map(\.game.id), expected)
        XCTAssertEqual(store.displayedGames(for: ["BUF"], dayOffset: 0).map(\.id), expected)
    }

    func testLiveRefreshFetchesTodayAndYesterdayOncePerLeague() async {
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)

        await store.refreshVisibleRange()
        store.setActive(true)
        try? await Task.sleep(for: .milliseconds(300))
        store.setActive(false)

        for league in League.allCases {
            let todayCount = await service.count(for: league, dayOffset: 0)
            let yesterdayCount = await service.count(for: league, dayOffset: -1)
            let totalCount = await service.totalCount(for: league)
            XCTAssertEqual([todayCount, yesterdayCount, totalCount], [1, 1, 2], league.title)
        }
    }

    func testDisplayedGamesBringsFavoriteUFCFightFirst() async {
        let defaults = makeIsolatedDefaults()
        let favorites = FavoritesStore(userDefaults: defaults)
        favorites.toggle(teamID: "Gaethje", in: .ufc)

        let store = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)
        store.selectedLeague = .ufc
        await store.refreshCurrentLeague()

        let games = store.displayedGames(for: favorites.favorites(for: .ufc), dayOffset: 0)

        XCTAssertEqual(games.count, 2)
        XCTAssertTrue(games.first?.homeTeam.id == "Gaethje" || games.first?.awayTeam.id == "Gaethje")
    }

    func testActiveRefreshIntervalIsShortForLiveGames() {
        let interval = ScoresStore.activeRefreshIntervalSeconds(
            for: [makeGame(status: .live)],
            dayOffset: 0
        )

        XCTAssertEqual(interval, 20)
    }

    func testActiveRefreshIntervalUsesModeratePollingForScheduledGamesStartingSoon() {
        let referenceDate = Date(timeIntervalSince1970: 1_710_000_000)
        let interval = ScoresStore.activeRefreshIntervalSeconds(
            for: [makeGame(status: .scheduled, startTime: referenceDate.addingTimeInterval(20 * 60))],
            dayOffset: 0,
            referenceDate: referenceDate
        )

        XCTAssertEqual(interval, 60)
    }

    func testActiveRefreshIntervalBacksOffForFinalHistoricalGames() {
        let interval = ScoresStore.activeRefreshIntervalSeconds(
            for: [makeGame(status: .final)],
            dayOffset: -1
        )

        XCTAssertEqual(interval, 3_600)
    }

    func testActiveRefreshIntervalBacksOffForEmptyFutureDays() {
        let interval = ScoresStore.activeRefreshIntervalSeconds(
            for: [],
            dayOffset: 7
        )

        XCTAssertEqual(interval, 3_600)
    }

    func testRefreshPolicyBackgroundWakeClampsLiveCadenceToBudget() {
        let referenceDate = Date(timeIntervalSince1970: 1_710_000_000)
        let next = RefreshPolicy.nextRefreshDate(
            from: referenceDate,
            games: [makeGame(status: .live)],
            dayOffset: 0
        )

        XCTAssertEqual(
            next.timeIntervalSince(referenceDate),
            TimeInterval(RefreshPolicy.backgroundMinIntervalSeconds)
        )
    }

    func testRefreshPolicyBackgroundWakeKeepsQuietCadence() {
        let referenceDate = Date(timeIntervalSince1970: 1_710_000_000)
        let next = RefreshPolicy.nextRefreshDate(
            from: referenceDate,
            games: [makeGame(status: .final)],
            dayOffset: -1
        )

        XCTAssertEqual(
            next.timeIntervalSince(referenceDate),
            TimeInterval(RefreshPolicy.quietIntervalSeconds)
        )
    }

    func testRefreshPolicyBatteryBudgetTable() {
        // Worst-case requests/day per tier: live freshness costs ~180x quiet.
        XCTAssertEqual(RefreshPolicy.maxRequestsPerDay(intervalSeconds: 20), 4_320)
        XCTAssertEqual(RefreshPolicy.maxRequestsPerDay(intervalSeconds: 60), 1_440)
        XCTAssertEqual(RefreshPolicy.maxRequestsPerDay(intervalSeconds: 300), 288)
        XCTAssertEqual(RefreshPolicy.maxRequestsPerDay(intervalSeconds: 900), 96)
        XCTAssertEqual(RefreshPolicy.maxRequestsPerDay(intervalSeconds: 3_600), 24)
    }

    func testDayOffsetIsIncludedInBoardCacheKey() async {
        let store = ScoresStore(service: PreviewScoresService(), userDefaults: makeIsolatedDefaults())

        await store.refresh(league: .nfl, dayOffset: -1)
        await store.refresh(league: .nfl, dayOffset: 0)

        XCTAssertEqual(store.games(for: .nfl, dayOffset: -1).count, 1)
        XCTAssertEqual(store.games(for: .nfl, dayOffset: 0).count, 2)
    }

    func testRefreshVisibleRangeSelectsFirstDayWithGamesWhenTodayIsEmpty() async {
        let service = StubScoresService(responses: [
            .nba: [
                1: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [
                        GameSummary(
                            id: "game-1",
                            status: .scheduled,
                            startTime: Date(timeIntervalSince1970: 1_710_003_600),
                            displayClock: "",
                            homeTeam: TeamScore(id: "KC", name: "Kansas City Chiefs", abbreviation: "KC", score: 0),
                            awayTeam: TeamScore(id: "BAL", name: "Baltimore Ravens", abbreviation: "BAL", score: 0)
                        )
                    ]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, 1)
        XCTAssertFalse(store.availableDayOffsets.contains(0))
    }

    func testRefreshVisibleRangeSkipsPreviousGamesWhenTodayIsEmpty() async {
        let service = StubScoresService(responses: [
            .nba: [
                -1: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final)]
                ),
                1: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .scheduled)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, 1)
        XCTAssertFalse(store.availableDayOffsets.contains(0))
    }

    func testRefreshVisibleRangeFallsBackToPreviousGameInsteadOfEmptyToday() async {
        let service = StubScoresService(responses: [
            .nba: [
                -1: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -1)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, -1)
        XCTAssertFalse(store.availableDayOffsets.contains(0))
    }

    func testSelectingEmptyYesterdayJumpsToLastPlayedGame() async {
        let service = StubScoresService(responses: [
            .nba: [
                -3: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -3)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        store.selectedDayOffset = -1

        await waitUntil("Expected empty yesterday to jump to the last played game") {
            store.selectedDayOffset == -3
        }

        XCTAssertTrue(store.availableDayOffsets.contains(-3))
        XCTAssertFalse(store.availableDayOffsets.contains(-1))
    }

    func testRefreshVisibleRangeFindsNextGameBeyondUpcomingWeek() async {
        let service = StubScoresService(responses: [
            .nba: [
                10: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .scheduled, dayOffset: 10)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, 10)
        XCTAssertTrue(store.availableDayOffsets.contains(10))
        XCTAssertFalse(store.availableDayOffsets.contains(7))
    }

    func testDefaultScoreboardDiscoveryRetriesAfterFailure() async {
        let service = FlakyDefaultScoresService(response: ScoreboardResponse(
            league: .nba,
            updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
            games: [makeGame(status: .scheduled, dayOffset: 14)]
        ))
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()
        await store.refreshVisibleRange()

        let defaultFetchCount = await service.defaultFetchCount()
        XCTAssertEqual(defaultFetchCount, 2)
        XCTAssertEqual(store.games(for: .nba, dayOffset: 14).count, 1)
        XCTAssertEqual(store.selectedDayOffset, 14)
    }

    func testStaleDefaultDiscoveryDoesNotChangeNewLeagueOffsets() async {
        let service = BlockingDefaultScoresService(response: ScoreboardResponse(
            league: .nba,
            updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
            games: [makeGame(status: .scheduled, dayOffset: 14)]
        ))
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        let refreshTask = Task {
            await store.refreshVisibleRange()
        }

        let deadline = ContinuousClock.now + .milliseconds(500)
        while !(await service.hasStartedDefaultFetch()) {
            if ContinuousClock.now >= deadline {
                XCTFail("Expected default discovery fetch to start")
                return
            }

            await Task.yield()
        }

        store.selectedLeague = .mlb
        await service.releaseDefaultFetch()
        await refreshTask.value

        XCTAssertFalse(store.availableDayOffsets.contains(14))
    }

    func testRefreshVisibleRangeKeepsDiscoveredPreviousGameAvailableWithFutureGames() async {
        let service = StubScoresService(responses: [
            .nba: [
                -100: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -100)]
                ),
                100: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .scheduled, dayOffset: 100)]
                )
            ]
        ])
        let defaults = makeIsolatedDefaults()
        defaults.set(League.nba.rawValue, forKey: "scores.selectedLeague")
        let store = ScoresStore(service: service, userDefaults: defaults)

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, 100)
        XCTAssertTrue(store.availableDayOffsets.contains(-100))
        XCTAssertTrue(store.availableDayOffsets.contains(100))
        XCTAssertFalse(store.availableDayOffsets.contains(0))
    }

    func testRefreshVisibleRangeFallsBackToLastPlayedGameWhenNoUpcomingExists() async {
        let service = StubScoresService(responses: [
            .nba: [
                -3: ScoreboardResponse(
                    league: .nba,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -3)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeLeagueDefaults(.nba))

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, -3)
        XCTAssertEqual(store.availableDayOffsets, [-3])
    }

    func testRefreshVisibleRangeHidesEmptyFuturePlaceholdersWhenNoFutureGameExists() async {
        let service = StubScoresService(responses: [
            .cbb: [
                -20: ScoreboardResponse(
                    league: .cbb,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -20)]
                )
            ]
        ])
        let defaults = makeIsolatedDefaults()
        defaults.set(League.cbb.rawValue, forKey: "scores.selectedLeague")
        let store = ScoresStore(service: service, userDefaults: defaults)

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, -20)
        XCTAssertEqual(store.availableDayOffsets, [-20])
    }

    func testRefreshVisibleRangeDoesNotOverrideManualDaySelection() async {
        let service = StubScoresService(responses: [:])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())
        store.selectedDayOffset = 4

        await store.refreshVisibleRange()

        XCTAssertEqual(store.selectedDayOffset, 4)
    }

    func testRefreshVisibleRangeCanShowSpinnerForSelectedDay() async {
        let service = BlockingScoresService(
            selectedDayOffset: 0,
            response: ScoreboardResponse(
                league: .nfl,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: [
                    GameSummary(
                        id: "game-1",
                        status: .scheduled,
                        startTime: Date(timeIntervalSince1970: 1_710_003_600),
                        displayClock: "",
                        homeTeam: TeamScore(id: "KC", name: "Kansas City Chiefs", abbreviation: "KC", score: 0),
                        awayTeam: TeamScore(id: "BAL", name: "Baltimore Ravens", abbreviation: "BAL", score: 0)
                    )
                ]
            )
        )
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        let refreshTask = Task {
            await store.refreshVisibleRange(showSpinnerForSelectedDay: true)
        }

        await waitUntil("Expected loading state for the selected day") {
            store.isLoading
        }
        XCTAssertTrue(store.isLoading)

        await service.releaseSelectedDay()
        await refreshTask.value

        XCTAssertFalse(store.isLoading)
    }

    func testSwipingBetweenFreshDaysSkipsRefetch() async {
        let service = CountingScoresService()
        await service.setResponses([
            .nfl: [
                0: ScoreboardResponse(
                    league: .nfl,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: 0)]
                ),
                -1: ScoreboardResponse(
                    league: .nfl,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .final, dayOffset: -1)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        await store.refresh(league: .nfl, dayOffset: 0, force: true)
        await store.refresh(league: .nfl, dayOffset: -1, force: true)

        store.selectedDayOffset = -1
        try? await Task.sleep(for: .milliseconds(200))
        store.selectedDayOffset = 0
        try? await Task.sleep(for: .milliseconds(200))
        await store.refresh(league: .nfl, dayOffset: -1)
        await store.refresh(league: .nfl, dayOffset: 0)

        let todayCount = await service.count(for: .nfl, dayOffset: 0)
        let yesterdayCount = await service.count(for: .nfl, dayOffset: -1)
        XCTAssertEqual(todayCount, 1)
        XCTAssertEqual(yesterdayCount, 1)
    }

    func testForceRefreshBypassesFreshnessTTL() async {
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        await store.refresh(league: .nfl, dayOffset: 0, force: true)
        await store.refresh(league: .nfl, dayOffset: 0, force: true)
        await store.refresh(league: .nfl, dayOffset: 0)

        let todayCount = await service.count(for: .nfl, dayOffset: 0)
        XCTAssertEqual(todayCount, 2)
    }

    func testRefreshIgnoresCancellationError() async {
        let store = ScoresStore(
            service: ThrowingScoresService(error: ScoresServiceError.connectivity(URLError(.cancelled))),
            userDefaults: makeIsolatedDefaults()
        )

        await store.refreshCurrentLeague()

        XCTAssertNil(store.fetchFailure(for: 0))
    }

    func testOpeningNFLWhileLiveFetchesItWaitsForTheSharedBoard() async {
        let game = makeGame(id: "thanksgiving", status: .scheduled)
        let response = ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [game])
        let service = BlockingScoresService(selectedDayOffset: 0, response: response)
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults(), showsLive: true)
        let live = Task { await store.refreshVisibleRange() }

        await waitUntil("Expected the Live request's NFL board to be in flight") {
            store.isFetchingSelectedDay(0)
        }
        store.show(.nfl)
        XCTAssertFalse(store.showsLive)
        XCTAssertEqual(store.selectedDayOffset, 0)
        XCTAssertTrue(store.isFetchingSelectedDay(0))

        await service.releaseSelectedDay()
        await live.value
        XCTAssertEqual(store.displayedGames(for: [], dayOffset: 0).map(\.id), [game.id])
    }

    func testOfflineIsNotTreatedAsAnEmptyNFLScoreboard() async {
        let service = ThrowingScoresService(error: ScoresServiceError.connectivity(URLError(.notConnectedToInternet)))
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        await store.refreshVisibleRange()

        XCTAssertEqual(store.fetchFailure(for: 0)?.title, "No Internet Connection")
        XCTAssertEqual(store.fetchFailure(for: -1), .noInternet)
        XCTAssertFalse(store.hasBoard(for: 0))
        XCTAssertEqual(store.selectedDayOffset, 0)
    }

    func testOfflineRefreshKeepsSavedScoresAndTimeoutIsNotCalledOffline() async throws {
        let defaults = makeIsolatedDefaults()
        try writeCache([cachedEntry(dayOffset: 0, status: .scheduled, cachedAt: Date())], defaults: defaults)
        let service = ThrowingScoresService(error: URLError(.networkConnectionLost))
        let store = ScoresStore(service: service, userDefaults: defaults)

        await store.refreshCurrentLeague()

        XCTAssertEqual(store.fetchFailure(for: 0), .noInternet)
        XCTAssertEqual(store.games(for: .nfl, dayOffset: 0).count, 1)
        XCTAssertEqual(ScoreFetchFailure(ScoresServiceError.connectivity(URLError(.timedOut))).title,
                       "Scores Unavailable")
    }

    func testFootballPageLoadsTodayAndYesterdayWithoutFetchingOtherDates() async {
        let service = CountingScoresService()
        await service.setResponses([
            .nfl: [
                0: ScoreboardResponse(
                    league: .nfl,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .scheduled, dayOffset: 0)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        await store.refreshVisibleRange()

        let totalCount = await service.totalCount(for: .nfl)
        let selectedDayCount = await service.count(for: .nfl, dayOffset: 0)
        let yesterdayCount = await service.count(for: .nfl, dayOffset: -1)
        XCTAssertEqual(totalCount, 2)
        XCTAssertEqual(selectedDayCount, 1)
        XCTAssertEqual(yesterdayCount, 1)
        XCTAssertEqual(store.selectedDayOffset, 0)
    }

    func testFootballKeepsTodayAndYesterdayEvenWhenTheyAreEmpty() async {
        for league in [League.nfl, .cfb] {
            let store = ScoresStore(service: CountingScoresService(), userDefaults: makeLeagueDefaults(league))
            await store.refreshVisibleRange()
            XCTAssertEqual(store.selectedDayOffset, 0)
            XCTAssertTrue(store.availableDayOffsets.contains(0))
            XCTAssertTrue(store.availableDayOffsets.contains(-1))
        }
    }

    func testActivatingAfterVisibleRangeFetchDoesNotRefetchSelectedDay() async {
        let service = CountingScoresService()
        await service.setResponses([
            .nfl: [
                0: ScoreboardResponse(
                    league: .nfl,
                    updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                    games: [makeGame(status: .scheduled, dayOffset: 0)]
                )
            ]
        ])
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        await store.refreshVisibleRange()
        let initialCount = await service.count(for: .nfl, dayOffset: 0)
        XCTAssertEqual(initialCount, 1)

        store.setActive(true)
        try? await Task.sleep(for: .milliseconds(200))

        let selectedDayCount = await service.count(for: .nfl, dayOffset: 0)
        XCTAssertEqual(selectedDayCount, 1)
        store.setActive(false)
    }

    func testActivatingDuringVisibleRangeFetchDoesNotRefetchSelectedDay() async {
        let response = ScoreboardResponse(
            league: .nfl,
            updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
            games: [makeGame(status: .scheduled, dayOffset: 0)]
        )
        let service = DelayedCountingService(response: response)
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        let visibleRangeTask = Task { await store.refreshVisibleRange() }

        let startDeadline = ContinuousClock.now + .seconds(2)
        var startedCalls = await service.selectedDayCalls
        while startedCalls == 0 {
            if ContinuousClock.now >= startDeadline {
                XCTFail("Expected selected-day fetch to start")
                visibleRangeTask.cancel()
                return
            }

            await Task.yield()
            startedCalls = await service.selectedDayCalls
        }

        store.setActive(true)
        await visibleRangeTask.value
        try? await Task.sleep(for: .milliseconds(300))

        let selectedDayCalls = await service.selectedDayCalls
        XCTAssertEqual(selectedDayCalls, 1)
        store.setActive(false)
    }

    func testActivatingWithoutRecentFetchRefreshesImmediately() async {
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        store.setActive(true)

        let deadline = ContinuousClock.now + .milliseconds(500)
        while await service.count(for: .nfl, dayOffset: 0) == 0 {
            if ContinuousClock.now >= deadline {
                XCTFail("Expected immediate refresh on activation")
                store.setActive(false)
                return
            }

            await Task.yield()
        }

        store.setActive(false)
    }

    func testChangingLeaguesFromNonDefaultDayDoesNotDoubleFetchDefaultDay() async {
        let service = CountingScoresService()
        let store = ScoresStore(service: service, userDefaults: makeIsolatedDefaults())

        store.selectedDayOffset = 4
        store.selectedLeague = .nba

        await waitUntil("Expected selected day reset after league change") {
            store.selectedDayOffset == 0
        }

        let deadline = ContinuousClock.now + .milliseconds(500)
        while await service.count(for: .nba, dayOffset: 0) == 0 {
            if ContinuousClock.now >= deadline {
                XCTFail("Expected default NBA day fetch")
                return
            }

            await Task.yield()
        }

        let defaultDayFetchCount = await service.count(for: .nba, dayOffset: 0)
        XCTAssertEqual(defaultDayFetchCount, 1)
    }

    func testScoreboardDateStringUsesEasternCalendar() {
        var calendar = Calendar.scoreboard
        calendar.timeZone = TimeZone(identifier: "America/New_York")!

        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        let referenceDate = formatter.date(from: "2026-04-25T04:30:00Z")!

        XCTAssertEqual(calendar.scoreboardDateString(forOffset: 0, from: referenceDate), "20260425")
        XCTAssertEqual(calendar.scoreboardDateString(forOffset: -1, from: referenceDate), "20260424")
        XCTAssertEqual(calendar.scoreboardDateString(forOffset: 1, from: referenceDate), "20260426")
    }

    func testScoreboardWeekdayStringUsesEasternTimezoneForFormatting() {
        var calendar = Calendar.scoreboard
        calendar.timeZone = TimeZone(identifier: "America/New_York")!

        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        let referenceDate = formatter.date(from: "2026-04-27T04:30:00Z")!

        XCTAssertEqual(
            calendar.scoreboardWeekdayString(
                forOffset: 0,
                from: referenceDate,
                locale: Locale(identifier: "en_US_POSIX")
            ),
            "Monday"
        )
    }

    func testScoreboardShortDateStringUsesEasternTimezoneForFormatting() {
        var calendar = Calendar.scoreboard
        calendar.timeZone = TimeZone(identifier: "America/New_York")!

        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        let referenceDate = formatter.date(from: "2026-04-27T04:30:00Z")!

        XCTAssertEqual(
            calendar.scoreboardShortDateString(
                forOffset: -3,
                from: referenceDate,
                locale: Locale(identifier: "en_US_POSIX")
            ),
            "Apr 24"
        )
    }
}
