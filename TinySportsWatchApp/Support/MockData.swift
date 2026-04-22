import Foundation

enum MockData {
    static func scoreboard(for league: League) -> ScoreboardResponse {
        switch league {
        case .nfl:
            return ScoreboardResponse(
                league: .nfl,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: [
                    GameSummary(
                        id: "nfl-1",
                        status: .live,
                        startTime: Date(timeIntervalSince1970: 1_710_000_000),
                        displayClock: "Q3 08:21",
                        homeTeam: TeamScore(id: "NE", name: "New England Patriots", abbreviation: "NE", score: 14),
                        awayTeam: TeamScore(id: "BUF", name: "Buffalo Bills", abbreviation: "BUF", score: 17)
                    ),
                    GameSummary(
                        id: "nfl-2",
                        status: .scheduled,
                        startTime: Date(timeIntervalSince1970: 1_710_003_600),
                        displayClock: "",
                        homeTeam: TeamScore(id: "DAL", name: "Dallas Cowboys", abbreviation: "DAL", score: 0),
                        awayTeam: TeamScore(id: "PHI", name: "Philadelphia Eagles", abbreviation: "PHI", score: 0)
                    )
                ]
            )
        case .nba:
            return ScoreboardResponse(
                league: .nba,
                updatedAt: Date(timeIntervalSince1970: 1_710_000_000),
                games: [
                    GameSummary(
                        id: "nba-1",
                        status: .final,
                        startTime: Date(timeIntervalSince1970: 1_710_000_000),
                        displayClock: "Final",
                        homeTeam: TeamScore(id: "BOS", name: "Boston Celtics", abbreviation: "BOS", score: 114),
                        awayTeam: TeamScore(id: "NY", name: "New York Knicks", abbreviation: "NY", score: 109)
                    ),
                    GameSummary(
                        id: "nba-2",
                        status: .live,
                        startTime: Date(timeIntervalSince1970: 1_710_001_800),
                        displayClock: "Q4 04:12",
                        homeTeam: TeamScore(id: "GS", name: "Golden State Warriors", abbreviation: "GS", score: 98),
                        awayTeam: TeamScore(id: "LAL", name: "Los Angeles Lakers", abbreviation: "LAL", score: 101)
                    )
                ]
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
        }
    }
}
