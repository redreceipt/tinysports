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
        // Not persisted: every launch opens on Live.
        _scoresStore = StateObject(wrappedValue: ScoresStore(service: service, showsLive: true))
        _gameNotifications = StateObject(wrappedValue: GameNotificationStore(service: service))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore, gameNotifications: gameNotifications)
                .modifier(CloudSettingsSyncModifier(favorites: favoritesStore, scores: scoresStore))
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
