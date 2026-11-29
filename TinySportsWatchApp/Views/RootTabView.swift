import SwiftUI

struct RootTabView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var gameNotifications: GameNotificationStore
    var teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

    @State private var remoteTeams: [League: [TeamOption]] = [:]
    @State private var showingManageFavorites = false

    var body: some View {
        NavigationStack {
            ScoreboardView(
                scoresStore: scoresStore, favoritesStore: favoritesStore,
                manageFavorites: { showingManageFavorites = true }
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingManageFavorites = true
                    } label: {
                        Image(systemName: "star.fill")
                            .accessibilityLabel("Manage Favorites")
                    }
                }
            }
            .navigationDestination(isPresented: $showingManageFavorites) {
                FavoritesView(favoritesStore: favoritesStore, gameNotifications: gameNotifications,
                              teamsService: teamsService, remoteTeams: $remoteTeams)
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
