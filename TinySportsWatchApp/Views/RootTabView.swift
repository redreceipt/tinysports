import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var gameNotifications: GameNotificationStore
    var teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

    @State private var remoteTeams: [League: [TeamOption]] = [:]

    var body: some View {
        NavigationStack {
            ScoreboardView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            FavoritesView(favoritesStore: favoritesStore, gameNotifications: gameNotifications,
                                          teamsService: teamsService, remoteTeams: $remoteTeams)
                        } label: {
                            Label("Manage Favorites", systemImage: "star.fill")
                                .labelStyle(.iconOnly)
                        }
                    }
                }
        }
    }
}

#Preview("Live Scores") {
    let favoritesStore = FavoritesStore(userDefaults: .init(suiteName: "PreviewFavorites")!)
    let scoresStore = ScoresStore(service: PreviewScoresService())

    RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore,
                gameNotifications: GameNotificationStore(service: PreviewScoresService()),
                teamsService: PreviewScoresService())
        .task {
            await scoresStore.refreshCurrentLeague()
        }
}
