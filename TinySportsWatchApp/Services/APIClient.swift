import Foundation
import OSLog

protocol ScoresFetching {
    func fetchScores(for league: League) async throws -> ScoreboardResponse
    func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse
}

protocol TeamsFetching {
    func fetchTeams(for league: League) async throws -> TeamCatalogResponse
}

enum ScoresServiceError: LocalizedError {
    case connectivity(URLError)
    case invalidResponse
    case requestFailed(Int)

    var errorDescription: String? {
        switch self {
        case .connectivity(let error):
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "Check the connection on your Apple Watch, then try again."
            case .timedOut:
                return "The scores request timed out. Try again."
            case .cannotConnectToHost, .cannotFindHost:
                return "Can't reach the scores server."
            default:
                return "Scores are offline right now."
            }
        case .invalidResponse:
            return "The scores service sent an invalid response."
        case .requestFailed:
            return "Unable to load scores right now."
        }
    }
}

enum ScoreFetchFailure: Equatable {
    case noInternet
    case unavailable(String)

    init(_ error: Error) {
        let networkError: URLError?
        if case ScoresServiceError.connectivity(let wrappedError) = error {
            networkError = wrappedError
        } else {
            networkError = error as? URLError
        }

        switch networkError?.code {
        case .notConnectedToInternet, .networkConnectionLost:
            self = .noInternet
        default:
            self = .unavailable(error.localizedDescription)
        }
    }

    var title: String {
        self == .noInternet ? "No Internet Connection" : "Scores Unavailable"
    }

    var message: String {
        switch self {
        case .noInternet:
            return "Check the connection on your Apple Watch, then try again."
        case .unavailable(let detail):
            return detail
        }
    }
}

struct RemoteScoresService: ScoresFetching, TeamsFetching {
    let baseURL: URL
    var session: URLSession = .shared
    private let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "network")

    func fetchScores(for league: League) async throws -> ScoreboardResponse {
        try await fetchScores(endpoint: "scores?league=\(league.rawValue)", league: league, date: nil)
    }

    func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
        let date = Calendar.scoreboard.scoreboardDateString(forOffset: dayOffset)
        let endpoint = "scores?league=\(league.rawValue)&date=\(date)"

        return try await fetchScores(endpoint: endpoint, league: league, date: date)
    }

    private func fetchScores(endpoint: String, league: League, date: String?) async throws -> ScoreboardResponse {
        let endpoint = URL(string: endpoint, relativeTo: baseURL)

        guard let url = endpoint else {
            throw ScoresServiceError.invalidResponse
        }

        let (data, response): (Data, URLResponse)

        do {
            logger.debug("Fetching scores from \(url.absoluteString, privacy: .public)")
            (data, response) = try await session.data(from: url)
        } catch let error as URLError {
            logger.error("Network request failed: \(error.localizedDescription, privacy: .public)")
            throw ScoresServiceError.connectivity(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ScoresServiceError.invalidResponse
        }

        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            logger.error("Scores endpoint returned HTTP \(httpResponse.statusCode)")
            throw ScoresServiceError.requestFailed(httpResponse.statusCode)
        }

        do {
            let response = try JSONDecoder.scoresAPI.decode(ScoreboardResponse.self, from: data)
            let gameCount = response.games.count
            let dateDescription = date ?? "default"
            logger.debug(
                "Decoded \(gameCount) games for \(league.rawValue, privacy: .public) on \(dateDescription)"
            )
            return response
        } catch {
            logger.error("Score decode failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    func fetchTeams(for league: League) async throws -> TeamCatalogResponse {
        let endpoint = URL(string: "teams?league=\(league.rawValue)", relativeTo: baseURL)

        guard let url = endpoint else {
            throw ScoresServiceError.invalidResponse
        }

        let (data, response): (Data, URLResponse)

        do {
            logger.debug("Fetching teams from \(url.absoluteString, privacy: .public)")
            (data, response) = try await session.data(from: url)
        } catch let error as URLError {
            logger.error("Team catalog request failed: \(error.localizedDescription, privacy: .public)")
            throw ScoresServiceError.connectivity(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ScoresServiceError.invalidResponse
        }

        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            logger.error("Teams endpoint returned HTTP \(httpResponse.statusCode)")
            throw ScoresServiceError.requestFailed(httpResponse.statusCode)
        }

        do {
            return try JSONDecoder.scoresAPI.decode(TeamCatalogResponse.self, from: data)
        } catch {
            logger.error("Team catalog decode failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }
}

struct PreviewScoresService: ScoresFetching, TeamsFetching {
    func fetchScores(for league: League) async throws -> ScoreboardResponse {
        MockData.scoreboard(for: league, dayOffset: 0)
    }

    func fetchScores(for league: League, dayOffset: Int) async throws -> ScoreboardResponse {
        MockData.scoreboard(for: league, dayOffset: dayOffset)
    }

    func fetchTeams(for league: League) async throws -> TeamCatalogResponse {
        TeamCatalogResponse(
            league: league,
            updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
            teams: TeamCatalog.teams(for: league)
        )
    }
}
