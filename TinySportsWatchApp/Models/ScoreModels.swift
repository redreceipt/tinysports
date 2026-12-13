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

struct GameTeamStat: Codable, Hashable {
    let label: String
    let away: String
    let home: String
}

/// A universal link: iOS opens the provider's app when it's installed, otherwise its website.
struct WatchLink: Codable, Hashable {
    let name: String
    // A string so one malformed link can't fail decoding the whole scoreboard.
    let url: String
}

/// Live TV services carry national TV channels; their links open the service's app.
enum LiveTVService: String, CaseIterable, Identifiable {
    case youTubeTV, fubo, sling

    static let storageKey = "tinysports.liveTVService"

    var id: String { rawValue }

    var link: WatchLink {
        switch self {
        case .youTubeTV: return WatchLink(name: "YouTube TV", url: "https://tv.youtube.com/")
        case .fubo: return WatchLink(name: "Fubo", url: "https://www.fubo.tv/")
        case .sling: return WatchLink(name: "Sling TV", url: "https://watch.sling.com/")
        }
    }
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
    // Prediction market price for the home team, scheduled and live games.
    var homeWinProbability: Double?
    var headline: String?
    var leaders: [GameLeader]?
    var primaryBroadcast: String?
    var downAndDistance: String?
    var ballSpot: String?
    var scheduledRounds: Int?
    var neutralSite: Bool?
    var teamStats: [GameTeamStat]?
    var watchLinks: [WatchLink]?
    var nationalTV: Bool?
    // Game-specific live TV links keyed by LiveTVService raw value, e.g. the YouTube TV channel.
    var liveTVLinks: [String: String]?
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

    /// Ways to watch on iPhone: the live TV service first when a national TV channel carries the game.
    func watchLinks(liveTV: LiveTVService?) -> [WatchLink] {
        guard status != .final, let details else { return [] }
        let service = details.nationalTV == true ? liveTV.map { service in
            [WatchLink(name: service.link.name, url: details.liveTVLinks?[service.rawValue] ?? service.link.url)]
        } ?? [] : []
        return service + (details.watchLinks ?? [])
    }

    var broadcastOnCard: String? {
        guard status != .final else { return nil }
        return details?.primaryBroadcast ?? details?.broadcast?.components(separatedBy: ", ").first
    }

    /// One glanceable line. Long play-by-play, listings and stats stay in the detail view.
    func cardContext(for league: League) -> String? {
        guard let details else { return nil }
        switch league {
        case .nfl, .cfb:
            return footballCardContext(details)
        case .nba, .cbb:
            if status == .live, let play = details.lastPlay { return play }
            return details.note ?? details.series
        case .mlb:
            return baseballCardContext(details)
        case .ufc:
            return fightCardContext(details)
        }
    }

    private func footballCardContext(_ details: GameDetails) -> String? {
        guard status == .live else { return details.note ?? details.series }
        if let spot = details.ballSpot {
            return "\(details.downAndDistance ?? "Ball") at \(spot)"
        }
        return details.downAndDistance ?? details.situation
    }

    private func baseballCardContext(_ details: GameDetails) -> String? {
        if status == .live { return details.situation }
        if status == .final, let away = awayTeam.hits, let home = homeTeam.hits {
            return "Hits: \(awayTeam.abbreviation) \(away) · \(homeTeam.abbreviation) \(home)"
        }
        if let series = details.series ?? details.note { return series }
        if status == .scheduled, let starters = details.leaders, starters.count == 2,
           starters.allSatisfy({ $0.label.hasSuffix(" SP") }) {
            return "SP: \(starters[0].name) vs. \(starters[1].name)"
        }
        return nil
    }

    private func fightCardContext(_ details: GameDetails) -> String? {
        if status == .final, let result = details.result {
            return [result, details.note].compactMap { $0 }.joined(separator: " · ")
        }
        let rounds = details.scheduledRounds.map { "\($0) rounds" }
        let info = [details.note, rounds].compactMap { $0 }.joined(separator: " · ")
        return info.isEmpty ? nil : info
    }

    var statusText: String {
        switch status {
        case .scheduled:
            return scheduledStatusText()
        case .live:
            return displayClock.isEmpty ? status.label : displayClock
        case .final:
            return displayClock.isEmpty ? "Final" : displayClock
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
