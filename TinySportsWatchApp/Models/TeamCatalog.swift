import Foundation

struct TeamOption: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

struct TeamCatalogResponse: Codable, Hashable {
    let league: League
    let updatedAt: Date
    let teams: [TeamOption]
}

enum TeamCatalog {
    // Fallback-only seed data for the Favorites screen while the remote team catalog loads,
    // or when it is unavailable. Do not treat these lists as complete team catalogs.
    // The source of truth is the API-backed ESPN teams endpoint.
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
        case .ufc:
            return ufcTeams
        }
    }

    static func teams(for league: League, matching searchText: String) -> [TeamOption] {
        teams(teams(for: league), matching: searchText)
    }

    static func teams(_ teams: [TeamOption], matching searchText: String) -> [TeamOption] {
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
        .init(id: "BUF", name: "Buffalo Bills"),
        .init(id: "NE", name: "New England Patriots")
    ]

    private static let nbaTeams: [TeamOption] = [
        .init(id: "BOS", name: "Boston Celtics"),
        .init(id: "LAL", name: "Los Angeles Lakers")
    ]

    private static let mlbTeams: [TeamOption] = [
        .init(id: "BOS", name: "Boston Red Sox"),
        .init(id: "NYY", name: "New York Yankees")
    ]

    private static let cfbTeams: [TeamOption] = [
        .init(id: "CLEM", name: "Clemson"),
        .init(id: "DUKE", name: "Duke")
    ]

    private static let cbbTeams: [TeamOption] = [
        .init(id: "CLEM", name: "Clemson"),
        .init(id: "DUKE", name: "Duke")
    ]

    // The ESPN teams feed returns no UFC entries (fighters vary per card),
    // so there is no seed list. Favorites still highlight when a fighter's
    // catalog id matches a fight competitor.
    private static let ufcTeams: [TeamOption] = []
}
