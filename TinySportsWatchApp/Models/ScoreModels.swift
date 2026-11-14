import Foundation

private enum ScoresAPIDateParser {
    static let formatters: [DateFormatter] = [
        makeFormatter("yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX"),
        makeFormatter("yyyy-MM-dd'T'HH:mm:ssXXXXX"),
        makeFormatter("yyyy-MM-dd'T'HH:mmXXXXX")
    ]

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = format
        return formatter
    }

    static func parse(_ value: String) -> Date? {
        formatters.lazy.compactMap { $0.date(from: value) }.first
    }
}

enum League: String, CaseIterable, Codable, Identifiable {
    case nfl
    case nba
    case mlb
    case cfb
    case cbb
    case ufc

    var id: String { rawValue }

    var title: String {
        rawValue.uppercased()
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
    // True when ESPN marks this competitor the winner (UFC fights have no scores).
    // Optional so payloads without the key still decode; explicit nil keeps the
    // defaulted memberwise param so existing constructions compile.
    // swiftlint:disable:next implicit_optional_initialization
    var winner: Bool? = nil
    // Detail-view extras; older API responses omit them.
    var record: String?
    var rank: Int?
    var linescores: [String]?
    var hits: Int?
    var errors: Int?
}

struct GameLeader: Codable, Hashable {
    let label: String
    let name: String
    let detail: String
}

struct GameDetails: Codable, Hashable {
    var note: String?
    var event: String?
    var result: String?
    var series: String?
    var venue: String?
    var location: String?
    var broadcast: String?
    var odds: String?
    var situation: String?
    var lastPlay: String?
    // Football only: abbreviation of the team with the ball, matching TeamScore.id.
    var possession: String?
    var redZone: Bool?
    var drive: String?
    var homeWinProbability: Double?
    // Kalshi market price for the home team, scheduled and live games.
    var marketHomeWinProbability: Double?
    var headline: String?
    var leaders: [GameLeader]?
}

struct GameSummary: Codable, Hashable, Identifiable {
    let id: String
    let status: GameStatus
    let startTime: Date
    let displayClock: String
    let homeTeam: TeamScore
    let awayTeam: TeamScore
    // Older API responses can still display scores, but must not schedule unverified alerts.
    // swiftlint:disable:next implicit_optional_initialization
    var startTimeConfirmed: Bool? = nil
    var details: GameDetails?
    // Live games only; higher is more exciting. Older API responses omit it.
    var excitement: Double?

    var statusText: String {
        switch status {
        case .scheduled:
            return scheduledStatusText()
        case .live:
            return displayClock.isEmpty ? status.label : displayClock
        case .final:
            return "Final"
        }
    }

    func scheduledStatusText(
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        startTime.formatted(
            Date.FormatStyle(
                date: .omitted,
                time: .shortened,
                locale: locale,
                calendar: .autoupdatingCurrent,
                timeZone: timeZone
            )
        )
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
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)

            guard let date = ScoresAPIDateParser.parse(value) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Expected ISO-8601 date string, got \(value)"
                )
            }

            return date
        }
        return decoder
    }
}

extension JSONEncoder {
    static var scoresAPI: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(ScoresAPIDateParser.formatters[0].string(from: date))
        }
        return encoder
    }
}

extension Calendar {
    static var scoreboard: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return calendar
    }

    func autoupdatingDate(forOffset dayOffset: Int, from referenceDate: Date = Date()) -> Date {
        let startOfDay = startOfDay(for: referenceDate)
        return date(byAdding: .day, value: dayOffset, to: startOfDay) ?? referenceDate
    }

    func scoreboardDateString(forOffset dayOffset: Int, from referenceDate: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = self
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: autoupdatingDate(forOffset: dayOffset, from: referenceDate))
    }

    func scoreboardWeekdayString(
        forOffset dayOffset: Int,
        from referenceDate: Date = Date(),
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = self
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEE")
        return formatter.string(from: autoupdatingDate(forOffset: dayOffset, from: referenceDate))
    }

    func scoreboardShortDateString(
        forOffset dayOffset: Int,
        from referenceDate: Date = Date(),
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = self
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter.string(from: autoupdatingDate(forOffset: dayOffset, from: referenceDate))
    }
}
