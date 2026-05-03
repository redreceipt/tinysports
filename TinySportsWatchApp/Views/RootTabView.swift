import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        NavigationStack {
            ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            FavoritesView(favoritesStore: favoritesStore)
                        } label: {
                            Image(systemName: "star.fill")
                        }
                    }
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
