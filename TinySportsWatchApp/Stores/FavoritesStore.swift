import Foundation

@MainActor
final class FavoritesStore: ObservableObject {
    @Published private(set) var nflFavorites: Set<String>
    @Published private(set) var nbaFavorites: Set<String>
    @Published private(set) var mlbFavorites: Set<String>
    @Published private(set) var cfbFavorites: Set<String>
    @Published private(set) var cbbFavorites: Set<String>
    @Published private(set) var ufcFavorites: Set<String>

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        nflFavorites = FavoritesStore.loadFavorites(forKey: "favorites.nfl", userDefaults: userDefaults)
        nbaFavorites = FavoritesStore.loadFavorites(forKey: "favorites.nba", userDefaults: userDefaults)
        mlbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.mlb", userDefaults: userDefaults)
        cfbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.cfb", userDefaults: userDefaults)
        cbbFavorites = FavoritesStore.loadFavorites(forKey: "favorites.cbb", userDefaults: userDefaults)
        ufcFavorites = FavoritesStore.loadFavorites(forKey: "favorites.ufc", userDefaults: userDefaults)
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

    func toggle(teamID: String, in league: League) {
        set(teamID: teamID, selected: !isFavorite(teamID: teamID, in: league), in: league)
    }

    func set(teamID: String, selected: Bool, in league: League) {
        var values = favorites(for: league)

        if selected {
            values.insert(teamID)
        } else {
            values.remove(teamID)
        }

        persist(values, for: league)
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
