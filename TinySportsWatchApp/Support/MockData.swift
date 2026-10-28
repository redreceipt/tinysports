import Foundation

enum MockData {
    static func scoreboard(for league: League, dayOffset: Int) -> ScoreboardResponse {
        let calendar = Calendar.scoreboard
        let updatedAt = Date(timeIntervalSince1970: 1_710_000_000)
        let baseDate = calendar.autoupdatingDate(forOffset: dayOffset, from: updatedAt)

        switch league {
        case .nfl:
            return ScoreboardResponse(
                league: .nfl,
                updatedAt: updatedAt,
                games: nflGames(for: dayOffset, on: baseDate, calendar: calendar)
            )
        case .nba:
            return ScoreboardResponse(
                league: .nba,
                updatedAt: updatedAt,
                games: nbaGames(for: dayOffset, on: baseDate, calendar: calendar)
            )
        case .mlb:
            return ScoreboardResponse(
                league: .mlb,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: [
                    GameSummary(
                        id: "mlb-1",
                        status: .final,
                        startTime: Date(timeIntervalSince1970: 1_710_000_000),
                        displayClock: "Final",
                        homeTeam: TeamScore(id: "NYY", name: "New York Yankees", abbreviation: "NYY", score: 5),
                        awayTeam: TeamScore(id: "BOS", name: "Boston Red Sox", abbreviation: "BOS", score: 3)
                    ),
                    GameSummary(
                        id: "mlb-2",
                        status: .live,
                        startTime: Date(timeIntervalSince1970: 1_710_003_600),
                        displayClock: "Bot 7th",
                        homeTeam: TeamScore(id: "LAD", name: "Los Angeles Dodgers", abbreviation: "LAD", score: 4),
                        awayTeam: TeamScore(id: "SF", name: "San Francisco Giants", abbreviation: "SF", score: 2)
                    )
                ]
            )
        case .cfb:
            return ScoreboardResponse(
                league: .cfb,
                updatedAt: updatedAt,
                games: cfbGames(for: dayOffset, on: baseDate, calendar: calendar)
            )
        case .cbb:
            return ScoreboardResponse(
                league: .cbb,
                updatedAt: updatedAt,
                games: cbbGames(for: dayOffset, on: baseDate, calendar: calendar)
            )
        case .ufc:
            return ScoreboardResponse(
                league: .ufc,
                updatedAt: updatedAt,
                games: ufcGames(for: dayOffset, on: baseDate, calendar: calendar)
            )
        }
    }

    private static func nflGames(for dayOffset: Int, on baseDate: Date, calendar: Calendar) -> [GameSummary] {
        switch dayOffset {
        case -1:
            return [
                GameSummary(
                    id: "nfl-yesterday-1",
                    status: .final,
                    startTime: gameDate(hour: 13, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 21),
                    awayTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 24)
                )
            ]
        case 0:
            return [
                GameSummary(
                    id: "nfl-today-1",
                    status: .live,
                    startTime: gameDate(hour: 16, minute: 25, on: baseDate, calendar: calendar),
                    displayClock: "Q3 08:21",
                    homeTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 14),
                    awayTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 17)
                ),
                GameSummary(
                    id: "nfl-today-2",
                    status: .scheduled,
                    startTime: gameDate(hour: 20, minute: 20, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "DAL", name: "Dallas Cowboys", abbreviation: "DAL", score: 0),
                    awayTeam: TeamScore(id: "PHI", name: "Philadelphia Eagles", abbreviation: "PHI", score: 0)
                )
            ]
        case 1, 3, 6:
            return [
                GameSummary(
                    id: "nfl-upcoming-\(dayOffset)-1",
                    status: .scheduled,
                    startTime: gameDate(hour: 19, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "KC", name: "Kansas City Chiefs", abbreviation: "KC", score: 0),
                    awayTeam: TeamScore(id: "BAL", name: "Baltimore Ravens", abbreviation: "BAL", score: 0)
                )
            ]
        default:
            return []
        }
    }

    private static func nbaGames(for dayOffset: Int, on baseDate: Date, calendar: Calendar) -> [GameSummary] {
        switch dayOffset {
        case -1:
            return [
                GameSummary(
                    id: "nba-yesterday-1",
                    status: .final,
                    startTime: gameDate(hour: 19, minute: 30, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(id: "BOS", name: "Boston Celtics", abbreviation: "BOS", score: 114),
                    awayTeam: TeamScore(id: "NY", name: "New York Knicks", abbreviation: "NY", score: 109)
                )
            ]
        case 0:
            return [
                GameSummary(
                    id: "nba-today-1",
                    status: .final,
                    startTime: gameDate(hour: 18, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(id: "BOS", name: "Boston Celtics", abbreviation: "BOS", score: 114),
                    awayTeam: TeamScore(id: "NY", name: "New York Knicks", abbreviation: "NY", score: 109)
                ),
                GameSummary(
                    id: "nba-today-2",
                    status: .live,
                    startTime: gameDate(hour: 20, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Q4 04:12",
                    homeTeam: TeamScore(id: "GS", name: "Golden State Warriors", abbreviation: "GS", score: 98),
                    awayTeam: TeamScore(id: "LAL", name: "Los Angeles Lakers", abbreviation: "LAL", score: 101)
                )
            ]
        case 2, 4, 5, 7:
            return [
                GameSummary(
                    id: "nba-upcoming-\(dayOffset)-1",
                    status: .scheduled,
                    startTime: gameDate(hour: 19, minute: 30, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "MIA", name: "Miami Heat", abbreviation: "MIA", score: 0),
                    awayTeam: TeamScore(id: "MIL", name: "Milwaukee Bucks", abbreviation: "MIL", score: 0)
                )
            ]
        default:
            return []
        }
    }

    private static func cfbGames(for dayOffset: Int, on baseDate: Date, calendar: Calendar) -> [GameSummary] {
        switch dayOffset {
        case -1:
            return [
                GameSummary(
                    id: "cfb-yesterday-1",
                    status: .final,
                    startTime: gameDate(hour: 19, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(id: "BAMA", name: "Alabama", abbreviation: "BAMA", score: 31),
                    awayTeam: TeamScore(id: "UGA", name: "Georgia", abbreviation: "UGA", score: 17)
                )
            ]
        case 0:
            return [
                GameSummary(
                    id: "cfb-today-1",
                    status: .live,
                    startTime: gameDate(hour: 15, minute: 30, on: baseDate, calendar: calendar),
                    displayClock: "Q3 04:22",
                    homeTeam: TeamScore(id: "TEXAS", name: "Texas", abbreviation: "TEXAS", score: 21),
                    awayTeam: TeamScore(id: "OKLA", name: "Oklahoma", abbreviation: "OKLA", score: 17)
                ),
                GameSummary(
                    id: "cfb-today-2",
                    status: .scheduled,
                    startTime: gameDate(hour: 20, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "MICH", name: "Michigan", abbreviation: "MICH", score: 0),
                    awayTeam: TeamScore(id: "OHIO", name: "Ohio State", abbreviation: "OHIO", score: 0)
                )
            ]
        case 1, 3, 6:
            return [
                GameSummary(
                    id: "cfb-upcoming-\(dayOffset)-1",
                    status: .scheduled,
                    startTime: gameDate(hour: 12, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "LSU", name: "LSU", abbreviation: "LSU", score: 0),
                    awayTeam: TeamScore(id: "AUB", name: "Auburn", abbreviation: "AUB", score: 0)
                )
            ]
        default:
            return []
        }
    }

    private static func cbbGames(for dayOffset: Int, on baseDate: Date, calendar: Calendar) -> [GameSummary] {
        switch dayOffset {
        case -1:
            return [
                GameSummary(
                    id: "cbb-yesterday-1",
                    status: .final,
                    startTime: gameDate(hour: 14, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(id: "DUKE", name: "Duke", abbreviation: "DUKE", score: 72),
                    awayTeam: TeamScore(id: "UNC", name: "UNC", abbreviation: "UNC", score: 65)
                )
            ]
        case 0:
            return [
                GameSummary(
                    id: "cbb-today-1",
                    status: .live,
                    startTime: gameDate(hour: 15, minute: 30, on: baseDate, calendar: calendar),
                    displayClock: "H1 08:12",
                    homeTeam: TeamScore(id: "KU", name: "Kansas", abbreviation: "KU", score: 28),
                    awayTeam: TeamScore(id: "Baylor", name: "Baylor", abbreviation: "Baylor", score: 24)
                ),
                GameSummary(
                    id: "cbb-today-2",
                    status: .scheduled,
                    startTime: gameDate(hour: 20, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "UConn", name: "UConn", abbreviation: "UConn", score: 0),
                    awayTeam: TeamScore(id: "VILL", name: "Villanova", abbreviation: "VILL", score: 0)
                )
            ]
        case 1, 3, 6:
            return [
                GameSummary(
                    id: "cbb-upcoming-\(dayOffset)-1",
                    status: .scheduled,
                    startTime: gameDate(hour: 12, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "ZU", name: "Gonzaga", abbreviation: "ZU", score: 0),
                    awayTeam: TeamScore(id: "SYR", name: "Syracuse", abbreviation: "SYR", score: 0)
                )
            ]
        default:
            return []
        }
    }

    private static func ufcGames(for dayOffset: Int, on baseDate: Date, calendar: Calendar) -> [GameSummary] {
        switch dayOffset {
        case -1:
            return [
                GameSummary(
                    id: "ufc-yesterday-1",
                    status: .final,
                    startTime: gameDate(hour: 22, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "Final",
                    homeTeam: TeamScore(
                        id: "Jauregui", name: "Yazmin Jauregui", abbreviation: "Jauregui",
                        score: 0, winner: true
                    ),
                    awayTeam: TeamScore(
                        id: "Demopoulos", name: "V. Demopoulos", abbreviation: "Demopoulos",
                        score: 0, winner: false
                    )
                )
            ]
        case 0:
            return [
                GameSummary(
                    id: "ufc-today-1",
                    status: .live,
                    startTime: gameDate(hour: 21, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "R2 3:12",
                    homeTeam: TeamScore(id: "Rosas Jr.", name: "Raul Rosas Jr.", abbreviation: "Rosas Jr.", score: 0),
                    awayTeam: TeamScore(id: "Barcelos", name: "R. Barcelos", abbreviation: "Barcelos", score: 0)
                ),
                GameSummary(
                    id: "ufc-today-2",
                    status: .scheduled,
                    startTime: gameDate(hour: 23, minute: 30, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "Pimblett", name: "Paddy Pimblett", abbreviation: "Pimblett", score: 0),
                    awayTeam: TeamScore(id: "Gaethje", name: "Justin Gaethje", abbreviation: "Gaethje", score: 0)
                )
            ]
        case 1, 3, 6:
            return [
                GameSummary(
                    id: "ufc-upcoming-\(dayOffset)-1",
                    status: .scheduled,
                    startTime: gameDate(hour: 22, minute: 0, on: baseDate, calendar: calendar),
                    displayClock: "",
                    homeTeam: TeamScore(id: "Volk", name: "A. Volkanovski", abbreviation: "Volk", score: 0),
                    awayTeam: TeamScore(id: "Lopes", name: "Diego Lopes", abbreviation: "Lopes", score: 0)
                )
            ]
        default:
            return []
        }
    }

    private static func gameDate(hour: Int, minute: Int, on baseDate: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: baseDate) ?? baseDate
    }
}
