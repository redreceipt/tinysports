import SwiftUI

@main
struct TinySportsApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var favoritesStore: FavoritesStore
    @StateObject private var scoresStore: ScoresStore

    init() {
        let favoritesStore = FavoritesStore()
        let service = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

        _favoritesStore = StateObject(wrappedValue: favoritesStore)
        _scoresStore = StateObject(wrappedValue: ScoresStore(service: service))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore)
                .task {
                    scoresStore.setActive(scenePhase == .active)
                    await scoresStore.refreshCurrentLeague()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    scoresStore.setActive(newPhase == .active)
                }
        }
    }
}
