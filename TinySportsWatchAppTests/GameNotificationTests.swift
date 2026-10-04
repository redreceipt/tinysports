import UserNotifications
import XCTest
@testable import TinySports

@MainActor
final class GameNotificationTests: XCTestCase {
    private let now = Calendar.scoreboard.startOfDay(for: Date()).addingTimeInterval(2 * 86_400)

    func testOnlyConfirmedUpcomingFavoriteTeamGamesProduceOneAlert() throws {
        let game = makeGame()
        let request = try XCTUnwrap(requests([game], favorites: ["BUF", "NE"]).first)
        XCTAssertEqual(requests([game], favorites: ["BUF", "NE"]).count, 1)
        XCTAssertEqual(request.identifier, "game-start.nfl.game-1")
        XCTAssertEqual(request.content.title, "NFL starts in 5 minutes")
        XCTAssertEqual(request.content.body, "BUF at NE")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.timeZone, TimeZone(secondsFromGMT: 0))
        XCTAssertEqual(trigger.dateComponents.date, game.startTime.addingTimeInterval(-300))
        XCTAssertNotNil(request.content.sound)
        XCTAssertTrue(requests([game], favorites: ["KC"]).isEmpty)
        XCTAssertTrue(requests([game], league: .ufc).isEmpty)
        XCTAssertTrue(requests([makeGame(status: .live)]).isEmpty)
        XCTAssertTrue(requests([makeGame(status: .final)]).isEmpty)
        XCTAssertTrue(requests([makeGame(confirmed: false)]).isEmpty)
        XCTAssertTrue(requests([makeGame(confirmed: nil)]).isEmpty)
        XCTAssertTrue(requests([makeGame(secondsUntilStart: 300)]).isEmpty)
        XCTAssertTrue(requests([makeGame(secondsUntilStart: -1)]).isEmpty)
        XCTAssertTrue(requests([makeGame(secondsUntilStart: 2 * 86_400)]).isEmpty)
    }

    func testFavoriteRemovalAndLeagueIsolation() throws {
        let request = try XCTUnwrap(requests([makeGame()]).first)
        XCTAssertTrue(GameNotificationStore.matchesFavorites(request, favorites: [.nfl: ["BUF"]]))
        XCTAssertTrue(GameNotificationStore.matchesFavorites(request, favorites: [.nfl: ["NE"]]))
        XCTAssertFalse(GameNotificationStore.matchesFavorites(request, favorites: [.nba: ["BUF"]]))
        XCTAssertFalse(GameNotificationStore.matchesFavorites(request, favorites: [:]))
    }

    func testNearest64UniqueRequestsAndRescheduledGameUsesSameIdentifier() throws {
        let games = (0 ..< 70).map { index in
            makeGame(id: "game-\(index)", secondsUntilStart: TimeInterval(600 + index * 60))
        }
        let original = requests(games)
        let changed = try XCTUnwrap(requests([makeGame(id: "game-0", secondsUntilStart: 500)]).first)
        let planned = GameNotificationStore.nextRequests(original.reversed() + [changed])
        XCTAssertEqual(planned.count, 64)
        XCTAssertEqual(planned.first?.identifier, changed.identifier)
        XCTAssertEqual(planned.first?.trigger, changed.trigger)
        XCTAssertEqual(planned.last?.identifier, "game-start.nfl.game-63")
    }

    func testOlderAPIResponsesDecodeWithoutSchedulingAlerts() throws {
        let board = ScoreboardResponse(league: .nfl, updatedAt: now, games: [makeGame(confirmed: nil)])
        let data = try JSONEncoder.scoresAPI.encode(board)
        let decoded = try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)
        XCTAssertNil(decoded.games.first?.startTimeConfirmed)
        XCTAssertTrue(requests(decoded.games).isEmpty)
    }

    private func requests(
        _ games: [GameSummary], league: League = .nfl, favorites: Set<String> = ["BUF"]
    ) -> [UNNotificationRequest] {
        GameNotificationStore.requests(
            for: ScoreboardResponse(league: league, updatedAt: now, games: games),
            date: Calendar.scoreboard.scoreboardDateString(forOffset: 0, from: now), favorites: favorites, now: now)
    }

    private func makeGame(
        id: String = "game-1", status: GameStatus = .scheduled,
        secondsUntilStart: TimeInterval = 600, confirmed: Bool? = true
    ) -> GameSummary {
        GameSummary(id: id, status: status, startTime: now.addingTimeInterval(secondsUntilStart), displayClock: "",
                    homeTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 0),
                    awayTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 0),
                    startTimeConfirmed: confirmed)
    }
}
