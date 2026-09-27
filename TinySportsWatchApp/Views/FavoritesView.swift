import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var catalogStore: TeamCatalogStore
    let teamsService: any TeamsFetching

    @State private var searchText = ""

    init(
        favoritesStore: FavoritesStore,
        catalogStore: TeamCatalogStore,
        teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    ) {
        self.favoritesStore = favoritesStore
        self.catalogStore = catalogStore
        self.teamsService = teamsService
    }

    var body: some View {
        List {
            searchField

            if hasVisibleTeams {
                ForEach(League.allCases) { league in
                    teamSection(for: league)
                }
            } else {
                Text("No teams found")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await catalogStore.load(service: teamsService)
        }
    }

    private var searchField: some View {
        TextFieldLink(prompt: Text("Search"), label: {
            HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)

                Text(searchText.isEmpty ? "Search" : searchText)

                Spacer()
            }
        }, onSubmit: { submittedText in
            searchText = submittedText
        })
        .foregroundStyle(.primary)
    }

    private var hasVisibleTeams: Bool {
        League.allCases.contains { league in
            !teams(for: league).isEmpty
        }
    }

    @ViewBuilder
    private func teamSection(for league: League) -> some View {
        let teams = teams(for: league)

        if !teams.isEmpty {
            Section(league.title) {
                ForEach(teams) { team in
                    teamRow(team, league: league)
                }
            }
        }
    }

    private func teamRow(_ team: TeamOption, league: League) -> some View {
        Button {
            favoritesStore.toggle(teamID: team.id, in: league)
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(team.name)
                        .lineLimit(1)

                    Text(team.id)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if favoritesStore.isFavorite(teamID: team.id, in: league) {
                    Image(systemName: "star.fill")
                        .foregroundStyle(BrandPalette.favorite)
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private func teams(for league: League) -> [TeamOption] {
        let teams = catalogStore.teams(for: league) ?? TeamCatalog.teams(for: league)

        return TeamCatalog.teams(teams, matching: searchText)
    }
}
