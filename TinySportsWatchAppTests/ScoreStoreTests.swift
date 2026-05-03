import XCTest
@testable import TinySports

@MainActor
final class ScoreStoreTests: XCTestCase {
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

    func testFavoritesPersistenceUsesLeagueBuckets() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = FavoritesStore(userDefaults: defaults)
        store.toggle(teamID: "BUF", in: .nfl)
        store.toggle(teamID: "LAL", in: .nba)

        XCTAssertTrue(store.isFavorite(teamID: "BUF", in: .nfl))
        XCTAssertTrue(store.isFavorite(teamID: "LAL", in: .nba))
        XCTAssertFalse(store.isFavorite(teamID: "LAL", in: .nfl))
    }

    func testSelectedLeaguePersistsAcrossStoreInstances() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)

        let store = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)
        store.selectedLeague = .mlb

        let reloadedStore = ScoresStore(service: PreviewScoresService(), userDefaults: defaults)

        XCTAssertEqual(reloadedStore.selectedLeague, .mlb)
    }

    func testFavoritesFilterReturnsOnlyFavoriteGames() async {
        let store = ScoresStore(service: PreviewScoresService())
        store.filter = .favorites

        await store.refreshCurrentLeague()

        let games = store.displayedGames(for: ["BUF"], dayOffset: 0)

        XCTAssertEqual(games.count, 1)
        XCTAssertEqual(games.first?.awayTeam.id, "BUF")
    }

    func testDayOffsetIsIncludedInBoardCacheKey() async {
        let store = ScoresStore(service: PreviewScoresService())

        await store.refresh(league: .nfl, dayOffset: -1)
        await store.refresh(league: .nfl, dayOffset: 0)

        XCTAssertEqual(store.games(for: .nfl, dayOffset: -1).count, 1)
        XCTAssertEqual(store.games(for: .nfl, dayOffset: 0).count, 2)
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
}
