import Foundation

@MainActor
final class FavoritesStore: ObservableObject {
    @Published private(set) var nflFavorites: Set<String>
    @Published private(set) var nbaFavorites: Set<String>
    @Published private(set) var mlbFavorites: Set<String>
    @Published private(set) var cfbFavorites: Set<String>
    @Published private(set) var cbbFavorites: Set<String>
    @Published private(set) var ufcFavorites: Set<String>
    // Display names for favorites whose ids are not human-readable
    // (UFC fighters are keyed by stable ESPN competitor id).
    @Published private(set) var favoriteNames: [String: String]

    private let userDefaults: UserDefaults
    var onCloudFavoriteChange: ((League, String, String?, Bool) -> Void)?

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        nflFavorites = FavoritesStore.loadFavorites(forKey: "favorites.nfl", userDefaults: userDefaults)
        nbaFavorites = FavoritesStore.loadFavorites(forKey: "favorites.nba", userDefaults: userDefaults)
        mlbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.mlb", userDefaults: userDefaults)
        cfbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.cfb", userDefaults: userDefaults)
        cbbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.cbb", userDefaults: userDefaults)
        ufcFavorites = FavoritesStore.loadFavorites(forKey: "favorites.ufc", userDefaults: userDefaults)
        favoriteNames = (userDefaults.dictionary(forKey: "favorites.names") as? [String: String]) ?? [:]
    }

    var selections: [League: Set<String>] {
        Dictionary(uniqueKeysWithValues: League.allCases.map { ($0, favorites(for: $0)) })
    }

    func favorites(for league: League) -> Set<String> {
        switch league {
        case .nfl:
            return nflFavorites
        case .nba:
            return nbaFavorites
        case .mlb:
            return mlbFavorites
        case .cfb:
            return cfbFavorites
        case .cbb:
            return cbbFavorites
        case .ufc:
            return ufcFavorites
        }
    }

    func isFavorite(teamID: String, in league: League) -> Bool {
        favorites(for: league).contains(teamID)
    }

    func toggle(teamID: String, name: String? = nil, in league: League) {
        let selecting = !isFavorite(teamID: teamID, in: league)

        if selecting, let name {
            favoriteNames[namesKey(teamID, in: league)] = name
        } else if !selecting {
            favoriteNames.removeValue(forKey: namesKey(teamID, in: league))
        }

        userDefaults.set(favoriteNames, forKey: "favorites.names")
        set(teamID: teamID, selected: selecting, in: league)
    }

    func favoriteName(for teamID: String, in league: League) -> String? {
        favoriteNames[namesKey(teamID, in: league)]
    }

    private func namesKey(_ teamID: String, in league: League) -> String {
        "\(league.rawValue):\(teamID)"
    }

    func set(teamID: String, selected: Bool, in league: League) {
        var values = favorites(for: league)

        if selected {
            values.insert(teamID)
        } else {
            values.remove(teamID)
        }

        persist(values, for: league)
        onCloudFavoriteChange?(league, teamID, favoriteName(for: teamID, in: league), selected)
    }

    func applyCloudFavorites(_ entries: [CloudSettingsDocument.Favorite]) {
        let byLeague = Dictionary(grouping: entries, by: \.league)
        for league in League.allCases {
            let ids = Set((byLeague[league] ?? []).map(\.teamID))
            if favorites(for: league) != ids { persist(ids, for: league) }
        }

        var names: [String: String] = [:]
        for entry in entries {
            if let name = entry.name { names[entry.id] = name }
        }
        if names != favoriteNames {
            favoriteNames = names
            userDefaults.set(names, forKey: "favorites.names")
        }
    }

    private func persist(_ favorites: Set<String>, for league: League) {
        let sortedFavorites = Array(favorites).sorted()

        switch league {
        case .nfl:
            nflFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.nfl")
        case .nba:
            nbaFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.nba")
        case .mlb:
            mlbFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.mlb")
        case .cfb:
            cfbFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.cfb")
        case .cbb:
            cbbFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.cbb")
        case .ufc:
            ufcFavorites = favorites
            userDefaults.set(sortedFavorites, forKey: "favorites.ufc")
        }
    }

    private static func loadFavorites(forKey key: String, userDefaults: UserDefaults) -> Set<String> {
        Set(userDefaults.stringArray(forKey: key) ?? [])
    }
}
