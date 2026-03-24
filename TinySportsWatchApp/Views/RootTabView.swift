import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        TabView {
            NavigationStack {
                ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
            }
            .tabItem {
                Label("Scores", systemImage: "sportscourt")
            }

            NavigationStack {
                FavoritesView(scoresStore: scoresStore, favoritesStore: favoritesStore)
            }
            .tabItem {
                Label("Favorites", systemImage: "star.fill")
            }
        }
    }
}

#Preview("Live Scores") {
    let favoritesStore = FavoritesStore(userDefaults: .init(suiteName: "PreviewFavorites")!)
    let scoresStore = ScoresStore(service: PreviewScoresService())

    RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore)
        .task {
            await scoresStore.refreshCurrentLeague()
        }
}
