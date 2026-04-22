import Foundation

struct TeamOption: Identifiable, Hashable {
    let id: String
    let name: String
}

enum TeamCatalog {
    static func teams(for league: League) -> [TeamOption] {
        switch league {
        case .nfl:
            return nflTeams
        case .nba:
            return nbaTeams
        case .mlb:
            return mlbTeams
        }
    }

    private static let nflTeams: [TeamOption] = [
        .init(id: "ARI", name: "Arizona Cardinals"),
        .init(id: "ATL", name: "Atlanta Falcons"),
        .init(id: "BAL", name: "Baltimore Ravens"),
        .init(id: "BUF", name: "Buffalo Bills"),
        .init(id: "CAR", name: "Carolina Panthers"),
        .init(id: "CHI", name: "Chicago Bears"),
        .init(id: "CIN", name: "Cincinnati Bengals"),
        .init(id: "CLE", name: "Cleveland Browns"),
        .init(id: "DAL", name: "Dallas Cowboys"),
        .init(id: "DEN", name: "Denver Broncos"),
        .init(id: "DET", name: "Detroit Lions"),
        .init(id: "GB", name: "Green Bay Packers"),
        .init(id: "HOU", name: "Houston Texans"),
        .init(id: "IND", name: "Indianapolis Colts"),
        .init(id: "JAX", name: "Jacksonville Jaguars"),
        .init(id: "KC", name: "Kansas City Chiefs"),
        .init(id: "LV", name: "Las Vegas Raiders"),
        .init(id: "LAC", name: "Los Angeles Chargers"),
        .init(id: "LAR", name: "Los Angeles Rams"),
        .init(id: "MIA", name: "Miami Dolphins"),
        .init(id: "MIN", name: "Minnesota Vikings"),
        .init(id: "NE", name: "New England Patriots"),
        .init(id: "NO", name: "New Orleans Saints"),
        .init(id: "NYG", name: "New York Giants"),
        .init(id: "NYJ", name: "New York Jets"),
        .init(id: "PHI", name: "Philadelphia Eagles"),
        .init(id: "PIT", name: "Pittsburgh Steelers"),
        .init(id: "SEA", name: "Seattle Seahawks"),
        .init(id: "SF", name: "San Francisco 49ers"),
        .init(id: "TB", name: "Tampa Bay Buccaneers"),
        .init(id: "TEN", name: "Tennessee Titans"),
        .init(id: "WSH", name: "Washington Commanders")
    ]

    private static let nbaTeams: [TeamOption] = [
        .init(id: "ATL", name: "Atlanta Hawks"),
        .init(id: "BKN", name: "Brooklyn Nets"),
        .init(id: "BOS", name: "Boston Celtics"),
        .init(id: "CHA", name: "Charlotte Hornets"),
        .init(id: "CHI", name: "Chicago Bulls"),
        .init(id: "CLE", name: "Cleveland Cavaliers"),
        .init(id: "DAL", name: "Dallas Mavericks"),
        .init(id: "DEN", name: "Denver Nuggets"),
        .init(id: "DET", name: "Detroit Pistons"),
        .init(id: "GS", name: "Golden State Warriors"),
        .init(id: "HOU", name: "Houston Rockets"),
        .init(id: "IND", name: "Indiana Pacers"),
        .init(id: "LAC", name: "LA Clippers"),
        .init(id: "LAL", name: "Los Angeles Lakers"),
        .init(id: "MEM", name: "Memphis Grizzlies"),
        .init(id: "MIA", name: "Miami Heat"),
        .init(id: "MIL", name: "Milwaukee Bucks"),
        .init(id: "MIN", name: "Minnesota Timberwolves"),
        .init(id: "NO", name: "New Orleans Pelicans"),
        .init(id: "NY", name: "New York Knicks"),
        .init(id: "OKC", name: "Oklahoma City Thunder"),
        .init(id: "ORL", name: "Orlando Magic"),
        .init(id: "PHI", name: "Philadelphia 76ers"),
        .init(id: "PHX", name: "Phoenix Suns"),
        .init(id: "POR", name: "Portland Trail Blazers"),
        .init(id: "SAC", name: "Sacramento Kings"),
        .init(id: "SA", name: "San Antonio Spurs"),
        .init(id: "TOR", name: "Toronto Raptors"),
        .init(id: "UTA", name: "Utah Jazz"),
        .init(id: "WSH", name: "Washington Wizards")
    ]

    private static let mlbTeams: [TeamOption] = [
        .init(id: "ARI", name: "Arizona Diamondbacks"),
        .init(id: "ATL", name: "Atlanta Braves"),
        .init(id: "BAL", name: "Baltimore Orioles"),
        .init(id: "BOS", name: "Boston Red Sox"),
        .init(id: "CHC", name: "Chicago Cubs"),
        .init(id: "CWS", name: "Chicago White Sox"),
        .init(id: "CIN", name: "Cincinnati Reds"),
        .init(id: "CLE", name: "Cleveland Guardians"),
        .init(id: "COL", name: "Colorado Rockies"),
        .init(id: "DET", name: "Detroit Tigers"),
        .init(id: "HOU", name: "Houston Astros"),
        .init(id: "KC", name: "Kansas City Royals"),
        .init(id: "LAA", name: "Los Angeles Angels"),
        .init(id: "LAD", name: "Los Angeles Dodgers"),
        .init(id: "MIA", name: "Miami Marlins"),
        .init(id: "MIL", name: "Milwaukee Brewers"),
        .init(id: "MIN", name: "Minnesota Twins"),
        .init(id: "NYM", name: "New York Mets"),
        .init(id: "NYY", name: "New York Yankees"),
        .init(id: "OAK", name: "Oakland Athletics"),
        .init(id: "PHI", name: "Philadelphia Phillies"),
        .init(id: "PIT", name: "Pittsburgh Pirates"),
        .init(id: "SD", name: "San Diego Padres"),
        .init(id: "SF", name: "San Francisco Giants"),
        .init(id: "SEA", name: "Seattle Mariners"),
        .init(id: "STL", name: "St. Louis Cardinals"),
        .init(id: "TB", name: "Tampa Bay Rays"),
        .init(id: "TEX", name: "Texas Rangers"),
        .init(id: "TOR", name: "Toronto Blue Jays"),
        .init(id: "WSH", name: "Washington Nationals")
    ]
}
