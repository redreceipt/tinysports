import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var catalogStore: TeamCatalogStore
    var teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

    init(
        scoresStore: ScoresStore,
        favoritesStore: FavoritesStore,
        catalogStore: TeamCatalogStore,
        teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    ) {
        self.scoresStore = scoresStore
        self.favoritesStore = favoritesStore
        self.catalogStore = catalogStore
        self.teamsService = teamsService
    }

    var body: some View {
        NavigationStack {
            ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            FavoritesView(
                                favoritesStore: favoritesStore,
                                catalogStore: catalogStore,
                                teamsService: teamsService
                            )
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

    RootTabView(
        scoresStore: scoresStore,
        favoritesStore: favoritesStore,
        catalogStore: TeamCatalogStore(),
        teamsService: PreviewScoresService()
    )
        .task {
            await scoresStore.refreshCurrentLeague()
        }
}
