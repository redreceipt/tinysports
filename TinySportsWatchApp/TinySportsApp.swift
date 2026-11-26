import SwiftUI

@main
struct TinySportsApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var favoritesStore: FavoritesStore
    @StateObject private var scoresStore: ScoresStore
    @StateObject private var gameNotifications: GameNotificationStore

    init() {
        let favoritesStore = FavoritesStore()
        let service = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

        _favoritesStore = StateObject(wrappedValue: favoritesStore)
        // Open the last selected league on Today; Live is still in the menu.
        _scoresStore = StateObject(wrappedValue: ScoresStore(service: service))
        _gameNotifications = StateObject(wrappedValue: GameNotificationStore(service: service))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore, gameNotifications: gameNotifications)
                .task(id: GameNotificationStore.RefreshKey(
                    active: scenePhase == .active, enabled: gameNotifications.isEnabled,
                    favorites: favoritesStore.selections
                )) {
                    if scenePhase == .active {
                        await gameNotifications.refresh(favorites: favoritesStore.selections)
                    }
                }
                .task {
                    scoresStore.setActive(scenePhase == .active)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    scoresStore.setActive(newPhase == .active)
                }
        }
    }
}
