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
                    homeRowLabel(title: "Scores", systemImage: "sportscourt.fill")
                }

                NavigationLink {
                    FavoritesView(favoritesStore: favoritesStore)
                } label: {
                    homeRowLabel(title: "Favorites", systemImage: "star.fill")
                }
            }
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func homeRowLabel(title: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .imageScale(.large)
                .frame(width: 28, alignment: .center)
                .padding(.leading, 4)

            Text(title)
        }
        .padding(.vertical, 4)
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
