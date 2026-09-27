import SwiftUI

@main
struct TinySportsApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var favoritesStore: FavoritesStore
    @StateObject private var scoresStore: ScoresStore
    @StateObject private var catalogStore: TeamCatalogStore

    init() {
        let favoritesStore = FavoritesStore()
        let service = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)

        _favoritesStore = StateObject(wrappedValue: favoritesStore)
        _scoresStore = StateObject(wrappedValue: ScoresStore(service: service))
        _catalogStore = StateObject(wrappedValue: TeamCatalogStore())
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(scoresStore: scoresStore, favoritesStore: favoritesStore, catalogStore: catalogStore)
                .task {
                    scoresStore.setActive(scenePhase == .active)
                    await scoresStore.refreshVisibleRange()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    scoresStore.setActive(newPhase == .active)
                }
        }
    }
}
