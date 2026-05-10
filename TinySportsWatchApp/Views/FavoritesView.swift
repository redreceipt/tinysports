import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore
    let teamsService: any TeamsFetching

    @State private var searchText = ""
    @State private var remoteTeams: [League: [TeamOption]] = [:]

    init(
        favoritesStore: FavoritesStore,
        teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    ) {
        self.favoritesStore = favoritesStore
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
                    .foregroundStyle(BrandPalette.primaryText.opacity(0.55))
            }
        }
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(BrandPalette.background)
        .task {
            await loadRemoteTeams()
        }
    }

    private var searchField: some View {
        TextFieldLink(prompt: Text("Search"), label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(BrandPalette.accent)
                    .frame(width: 20)

                Text(searchText.isEmpty ? "Search" : searchText)
                    .foregroundStyle(searchText.isEmpty ? BrandPalette.primaryText.opacity(0.55) : BrandPalette.primaryText)

                Spacer()
            }
        }, onSubmit: { submittedText in
            searchText = submittedText
        })
        .listRowBackground(BrandPalette.panel)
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
                        .foregroundStyle(BrandPalette.primaryText)
                        .lineLimit(1)

                    Text(team.id)
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.primaryText.opacity(0.55))
                }

                Spacer()

                if favoritesStore.isFavorite(teamID: team.id, in: league) {
                    Image(systemName: "star.fill")
                        .foregroundStyle(BrandPalette.primaryText.opacity(0.55))
                }
            }
        }
        .foregroundStyle(BrandPalette.primaryText)
        .listRowBackground(BrandPalette.panel)
    }

    private func teams(for league: League) -> [TeamOption] {
        let teams = remoteTeams[league] ?? TeamCatalog.teams(for: league)

        return TeamCatalog.teams(teams, matching: searchText)
    }

    private func loadRemoteTeams() async {
        var loadedTeams: [League: [TeamOption]] = [:]

        await withTaskGroup(of: (League, [TeamOption]?).self) { group in
            for league in League.allCases {
                group.addTask {
                    do {
                        let response = try await teamsService.fetchTeams(for: league)
                        return (league, response.teams)
                    } catch {
                        return (league, nil)
                    }
                }
            }

            for await (league, teams) in group {
                if let teams {
                    loadedTeams[league] = teams
                }
            }
        }

        remoteTeams = loadedTeams
    }
}
