import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    var teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

    var body: some View {
        NavigationStack {
            ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            FavoritesView(favoritesStore: favoritesStore, teamsService: teamsService)
                        } label: {
                            Image(systemName: "star.fill")
                        }
                    }
                }
        }
        .tint(BrandPalette.accent)
        .preferredColorScheme(.dark)
    }
}

#Preview("Live Scores") {
    let favoritesStore = FavoritesStore(userDefaults: .init(suiteName: "PreviewFavorites")!)
    let scoresStore = ScoresStore(service: PreviewScoresService())

    RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore, teamsService: PreviewScoresService())
        .task {
            await scoresStore.refreshCurrentLeague()
        }
}
