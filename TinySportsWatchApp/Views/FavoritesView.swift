import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var gameNotifications: GameNotificationStore
    let teamsService: any TeamsFetching

    @State private var searchText = ""
    @State private var remoteTeams: [League: [TeamOption]] = [:]

    init(
        favoritesStore: FavoritesStore,
        gameNotifications: GameNotificationStore,
        teamsService: any TeamsFetching = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    ) {
        self.favoritesStore = favoritesStore
        self.gameNotifications = gameNotifications
        self.teamsService = teamsService
    }

    var body: some View {
        List {
            Section {
                Toggle("Game start alerts", isOn: Binding(
                    get: { gameNotifications.isEnabled },
                    set: { enabled in Task { await gameNotifications.setEnabled(enabled) } }
                ))
                .disabled(gameNotifications.isRequestingPermission)
                Text(gameNotifications.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } footer: {
                Text("5 min before favorite games today/tomorrow. Open daily; "
                     + "changes while closed may be missed. No UFC alerts.")
            }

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
            await loadRemoteTeams()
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
            favoritesStore.toggle(teamID: team.id, name: team.name, in: league)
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
        let base = remoteTeams[league] ?? TeamCatalog.teams(for: league)

        // Leagues without a team catalog (UFC fighters vary per card) still
        // surface favorited entries so they stay manageable once added from the scoreboard.
        if base.isEmpty {
            return TeamCatalog.teams(favoriteOptions(for: league), matching: searchText)
        }

        let teams = base

        return TeamCatalog.teams(teams, matching: searchText)
    }

    private func favoriteOptions(for league: League) -> [TeamOption] {
        favoritesStore.favorites(for: league).map {
            TeamOption(id: $0, name: favoritesStore.favoriteName(for: $0, in: league) ?? $0)
        }.sorted { $0.name < $1.name }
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
                if let teams, !teams.isEmpty {
                    loadedTeams[league] = teams
                }
            }
        }

        remoteTeams = loadedTeams
    }
}
