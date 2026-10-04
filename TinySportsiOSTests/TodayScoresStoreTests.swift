import XCTest
@testable import TinySportsiOS

@MainActor
final class TodayScoresStoreTests: XCTestCase {
    private final class Service: ScoresFetching {
        var result: Result<ScoreboardResponse, Error> = .failure(ScoresServiceError.requestFailed(503))
        var beforeResponse: (() async -> Void)?
        var requests: [(League, Int)] = []

        func fetchScores(for league: League) async throws -> ScoreboardResponse {
            XCTFail("The iPhone must request today's scores, not the default date range")
            return try result.get()
        }

        func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
            requests.append((league, dayOffset))
            await beforeResponse?()
            return try result.get()
        }
    }

    func testFailureRetryStaleDataAndRecovery() async {
        let service = Service()
        let store = TodayScoresStore(league: .nfl, service: service)
        await store.refresh()
        XCTAssertNil(store.scoreboard)
        XCTAssertNotNil(store.errorMessage)

        let response = MockData.scoreboard(for: .nfl, dayOffset: 0)
        service.result = .success(response)
        await store.refresh()
        XCTAssertEqual(store.scoreboard, response)
        XCTAssertNil(store.errorMessage)

        service.result = .failure(ScoresServiceError.requestFailed(503))
        await store.refresh()
        XCTAssertEqual(store.scoreboard, response)
        XCTAssertNotNil(store.errorMessage)

        // Wrong-league responses must not replace the selected league's scores.
        service.result = .success(MockData.scoreboard(for: .nba, dayOffset: 0))
        await store.refresh()
        XCTAssertEqual(store.scoreboard, response)
        XCTAssertNotNil(store.errorMessage)

        let empty = ScoreboardResponse(league: .nfl, updatedAt: Date(), games: [])
        service.result = .success(empty)
        await store.refresh()
        XCTAssertEqual(store.scoreboard, empty)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(service.requests.count, 5)
        XCTAssertTrue(service.requests.allSatisfy { $0.0 == .nfl && $0.1 == 0 })
    }

    func testCancelledResponseCannotPublishScoresOrError() async {
        for result: Result<ScoreboardResponse, Error> in [
            .success(MockData.scoreboard(for: .nfl, dayOffset: 0)),
            .failure(ScoresServiceError.connectivity(URLError(.cancelled)))
        ] {
            let service = Service()
            service.result = result
            let store = TodayScoresStore(league: .nfl, service: service)
            let started = expectation(description: "Request started")
            var resume: CheckedContinuation<Void, Never>?
            service.beforeResponse = {
                await withCheckedContinuation { continuation in
                    resume = continuation
                    started.fulfill()
                }
            }
            let task = Task { await store.refresh() }
            await fulfillment(of: [started], timeout: 2)
            task.cancel()
            resume?.resume()
            await task.value
            XCTAssertNil(store.scoreboard)
            XCTAssertNil(store.errorMessage)
        }
    }
}
