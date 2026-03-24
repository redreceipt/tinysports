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

    func testFavoritesFilterReturnsOnlyFavoriteGames() async {
        let store = ScoresStore(service: PreviewScoresService())
        store.filter = .favorites

        await store.refreshCurrentLeague()

        let games = store.displayedGames(for: ["BUF"])

        XCTAssertEqual(games.count, 1)
        XCTAssertEqual(games.first?.awayTeam.id, "BUF")
    }
}
