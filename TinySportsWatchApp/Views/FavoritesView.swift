import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        List {
            ForEach(League.allCases) { league in
                teamSection(for: league)
            }
        }
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func teamSection(for league: League) -> some View {
        Section(league.title) {
            ForEach(TeamCatalog.teams(for: league)) { team in
                Button {
                    favoritesStore.toggle(teamID: team.id, in: league)
                } label: {
                    HStack {
                        Text(team.name)
                            .lineLimit(1)

                        Spacer()

                        if favoritesStore.isFavorite(teamID: team.id, in: league) {
                            Image(systemName: "star.fill")
                                .foregroundStyle(.yellow)
                        }
                    }
                }
                .foregroundStyle(.primary)
            }
        }
    }
}
