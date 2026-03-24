import Foundation

protocol ScoresFetching {
    func fetchScores(for league: League) async throws -> ScoreboardResponse
}

enum ScoresServiceError: LocalizedError {
    case invalidResponse
    case requestFailed(Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The scores service sent an invalid response."
        case .requestFailed:
            return "Unable to load scores right now."
        }
    }
}

struct RemoteScoresService: ScoresFetching {
    let baseURL: URL
    var session: URLSession = .shared

    func fetchScores(for league: League) async throws -> ScoreboardResponse {
        let endpoint = URL(string: "scores?league=\(league.rawValue)", relativeTo: baseURL)

        guard let url = endpoint else {
            throw ScoresServiceError.invalidResponse
        }

        let (data, response) = try await session.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ScoresServiceError.invalidResponse
        }

        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            throw ScoresServiceError.requestFailed(httpResponse.statusCode)
        }

        return try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)
    }
}

struct PreviewScoresService: ScoresFetching {
    func fetchScores(for league: League) async throws -> ScoreboardResponse {
        MockData.scoreboard(for: league)
    }
}
