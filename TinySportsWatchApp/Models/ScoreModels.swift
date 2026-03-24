import Foundation

enum League: String, CaseIterable, Codable, Identifiable {
    case nfl
    case nba

    var id: String { rawValue }

    var title: String {
        rawValue.uppercased()
    }
}

enum ScoreFilter: String, CaseIterable, Identifiable {
    case all
    case favorites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return "All"
        case .favorites:
            return "Favorites"
        }
    }
}

enum GameStatus: String, Codable {
    case scheduled
    case live
    case final

    var label: String {
        switch self {
        case .scheduled:
            return "Scheduled"
        case .live:
            return "Live"
        case .final:
            return "Final"
        }
    }
}

struct TeamScore: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let abbreviation: String
    let score: Int
}

struct GameSummary: Codable, Hashable, Identifiable {
    let id: String
    let status: GameStatus
    let startTime: Date
    let displayClock: String
    let homeTeam: TeamScore
    let awayTeam: TeamScore

    var statusText: String {
        switch status {
        case .scheduled:
            return startTime.formatted(date: .abbreviated, time: .shortened)
        case .live:
            return displayClock.isEmpty ? status.label : displayClock
        case .final:
            return "Final"
        }
    }
}

struct ScoreboardResponse: Codable, Hashable {
    let league: League
    let updatedAt: Date
    let games: [GameSummary]
}

extension JSONDecoder {
    static var scoresAPI: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension JSONEncoder {
    static var scoresAPI: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
