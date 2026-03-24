import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                } label: {
                    Label("Scores", systemImage: "sportscourt.fill")
                }

                NavigationLink {
                    FavoritesView(favoritesStore: favoritesStore)
                } label: {
                    Label("Favorites", systemImage: "star.fill")
                }
            }
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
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
