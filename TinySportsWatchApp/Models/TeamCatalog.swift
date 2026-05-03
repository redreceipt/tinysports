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
        case .cfb:
            return cfbTeams
        case .cbb:
            return cbbTeams
        }
    }

    static func teams(for league: League, matching searchText: String) -> [TeamOption] {
        let teams = teams(for: league)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !query.isEmpty else {
            return teams
        }

        return teams.filter { team in
            team.name.localizedCaseInsensitiveContains(query) ||
                team.id.localizedCaseInsensitiveContains(query)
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

    private static let cfbTeams: [TeamOption] = [
        .init(id: "BAMA", name: "Alabama"),
        .init(id: "ARK", name: "Arkansas"),
        .init(id: "AUB", name: "Auburn"),
        .init(id: "BC", name: "Boston College"),
        .init(id: "CLEM", name: "Clemson"),
        .init(id: "DUKE", name: "Duke"),
        .init(id: "FLA", name: "Florida"),
        .init(id: "FSU", name: "Florida State"),
        .init(id: "UGA", name: "Georgia"),
        .init(id: "UCLA", name: "UCLA"),
        .init(id: "HOU", name: "Houston"),
        .init(id: "ILL", name: "Illinois"),
        .init(id: "IND", name: "Indiana"),
        .init(id: "IOWA", name: "Iowa"),
        .init(id: "KSU", name: "Kansas State"),
        .init(id: "UK", name: "Kentucky"),
        .init(id: "LSU", name: "LSU"),
        .init(id: "LOU", name: "Louisville"),
        .init(id: "MD", name: "Maryland"),
        .init(id: "MICH", name: "Michigan"),
        .init(id: "MSU", name: "Michigan State"),
        .init(id: "MISS", name: "Ole Miss"),
        .init(id: "NEB", name: "Nebraska"),
        .init(id: "NU", name: "Northwestern"),
        .init(id: "ND", name: "Notre Dame"),
        .init(id: "OSU", name: "Ohio State"),
        .init(id: "OKLA", name: "Oklahoma"),
        .init(id: "ORE", name: "Oregon"),
        .init(id: "PSU", name: "Penn State"),
        .init(id: "PUR", name: "Purdue"),
        .init(id: "SC", name: "South Carolina"),
        .init(id: "STAN", name: "Stanford"),
        .init(id: "SYR", name: "Syracuse"),
        .init(id: "TENN", name: "Tennessee"),
        .init(id: "TEX", name: "Texas"),
        .init(id: "TTU", name: "Texas Tech"),
        .init(id: "USC", name: "USC"),
        .init(id: "UTAH", name: "Utah"),
        .init(id: "VA", name: "Virginia"),
        .init(id: "VT", name: "Virginia Tech"),
        .init(id: "WASH", name: "Washington"),
        .init(id: "WIS", name: "Wisconsin")
    ]

    private static let cbbTeams: [TeamOption] = [
        .init(id: "BAMA", name: "Alabama"),
        .init(id: "ARK", name: "Arkansas"),
        .init(id: "AZ", name: "Arizona"),
        .init(id: "BU", name: "Baylor"),
        .init(id: "BYU", name: "BYU"),
        .init(id: "CONN", name: "UConn"),
        .init(id: "DUKE", name: "Duke"),
        .init(id: "FSU", name: "Florida State"),
        .init(id: "ZU", name: "Gonzaga"),
        .init(id: "HOU", name: "Houston"),
        .init(id: "ILL", name: "Illinois"),
        .init(id: "IND", name: "Indiana"),
        .init(id: "IOWA", name: "Iowa"),
        .init(id: "KSU", name: "Kansas State"),
        .init(id: "UK", name: "Kentucky"),
        .init(id: "KU", name: "Kansas"),
        .init(id: "UNC", name: "UNC"),
        .init(id: "LUC", name: "Loyola Chicago"),
        .init(id: "MEM", name: "Memphis"),
        .init(id: "MICH", name: "Michigan"),
        .init(id: "MSU", name: "Michigan State"),
        .init(id: "MUR", name: "Murray State"),
        .init(id: "ND", name: "Notre Dame"),
        .init(id: "OSU", name: "Ohio State"),
        .init(id: "OKLA", name: "Oklahoma"),
        .init(id: "ORE", name: "Oregon"),
        .init(id: "SPU", name: "Saint Peter's"),
        .init(id: "PSU", name: "Penn State"),
        .init(id: "PUR", name: "Purdue"),
        .init(id: "SC", name: "South Carolina"),
        .init(id: "STAN", name: "Stanford"),
        .init(id: "SYR", name: "Syracuse"),
        .init(id: "TENN", name: "Tennessee"),
        .init(id: "TEX", name: "Texas"),
        .init(id: "TAMU", name: "Texas A&M"),
        .init(id: "USC", name: "USC"),
        .init(id: "UTAH", name: "Utah"),
        .init(id: "UVA", name: "Virginia"),
        .init(id: "Nova", name: "Villanova"),
        .init(id: "VT", name: "Virginia Tech"),
        .init(id: "WASH", name: "Washington"),
        .init(id: "WIS", name: "Wisconsin"),
        .init(id: "XAV", name: "Xavier")
    ]
}
