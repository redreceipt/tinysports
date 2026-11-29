import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore
    @ObservedObject var gameNotifications: GameNotificationStore
    let teamsService: any TeamsFetching

    // Owned by the scoreboard root so the remote catalog survives navigation.
    @Binding var remoteTeams: [League: [TeamOption]]

    @State private var searchText = ""
    @State private var unavailableLeagues: Set<League> = []
    @State private var isLoadingCatalog = false

    var body: some View {
        List {
            currentFavorites
            FavoriteSearchField(text: $searchText)
            catalogStatus
            if query.isEmpty {
                browseLeagues
                alerts
            } else {
                searchResults
            }
        }
        .navigationTitle("Manage Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadRemoteTeams() }
        .refreshable { await loadRemoteTeams(force: true) }
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var currentFavorites: some View {
        Section("Current Favorites") {
            if League.allCases.allSatisfy({ favoritesStore.favorites(for: $0).isEmpty }) {
                Text("No favorites yet. Choose a league below to add one.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(League.allCases) { league in
                    ForEach(catalog(for: league).favorites) { team in
                        FavoriteTeamRow(team: team, league: league, favoritesStore: favoritesStore, showsLeague: true)
                    }
                }
            }
        }
    }

    private var browseLeagues: some View {
        Section("Browse by League") {
            ForEach(League.allCases) { league in
                NavigationLink {
                    FavoriteLeagueView(
                        league: league,
                        favoritesStore: favoritesStore,
                        remoteTeams: $remoteTeams
                    )
                } label: {
                    Text(league.title)
                }
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if query.count < 2 {
            Text("Enter at least two characters to search all leagues.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            let matches = League.allCases.map { league in
                (league, TeamCatalog.teams(catalog(for: league).all, matching: query))
            }
            if matches.allSatisfy({ $0.1.isEmpty }) {
                Text("No teams or fighters found.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(matches.filter { !$0.1.isEmpty }, id: \.0) { league, teams in
                    Section(league.title) {
                        ForEach(teams) { team in
                            FavoriteTeamRow(team: team, league: league, favoritesStore: favoritesStore)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var catalogStatus: some View {
        if !unavailableLeagues.isEmpty {
            Section {
                Label("Some teams may be missing", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                Text("Saved favorites and the built-in teams are still available.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Retry Team List") { Task { await loadRemoteTeams() } }
                    .disabled(isLoadingCatalog)
            }
        }
    }

    private var alerts: some View {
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
            Text("Alerts arrive five minutes before favorite games today and tomorrow. "
                 + "Open TinySports daily to refresh the schedule. UFC bouts aren’t included.")
        }
    }

    private func catalog(for league: League) -> FavoriteCatalog {
        FavoriteCatalog(league: league, favoritesStore: favoritesStore, remoteTeams: remoteTeams)
    }

    private func loadRemoteTeams(force: Bool = false) async {
        // UFC fighters vary by bout and are followed from the scoreboard.
        guard !isLoadingCatalog else { return }
        let leagues = League.allCases.filter {
            $0 != .ufc && (force || remoteTeams[$0] == nil || unavailableLeagues.contains($0))
        }
        guard !leagues.isEmpty else { return }
        isLoadingCatalog = true
        defer { isLoadingCatalog = false }
        await withTaskGroup(of: (League, [TeamOption]?).self) { group in
            for league in leagues {
                group.addTask {
                    do {
                        return (league, try await teamsService.fetchTeams(for: league).teams)
                    } catch {
                        return (league, nil)
                    }
                }
            }
            for await (league, teams) in group {
                guard !Task.isCancelled else { return }
                if let teams, !teams.isEmpty {
                    remoteTeams[league] = teams
                    unavailableLeagues.remove(league)
                } else {
                    unavailableLeagues.insert(league)
                }
            }
        }
    }
}

private struct FavoriteLeagueView: View {
    let league: League
    @ObservedObject var favoritesStore: FavoritesStore
    @Binding var remoteTeams: [League: [TeamOption]]
    @State private var searchText = ""

    var body: some View {
        let catalog = FavoriteCatalog(league: league, favoritesStore: favoritesStore, remoteTeams: remoteTeams)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let favorites = TeamCatalog.teams(catalog.favorites, matching: query)
        let others = TeamCatalog.teams(catalog.unfollowed, matching: query)

        List {
            if !catalog.all.isEmpty {
                FavoriteSearchField(text: $searchText)
            }
            if !favorites.isEmpty {
                Section("Current Favorites") {
                    ForEach(favorites) { team in
                        FavoriteTeamRow(team: team, league: league, favoritesStore: favoritesStore)
                    }
                }
            }
            if !others.isEmpty {
                Section("Add Favorites") {
                    ForEach(others) { team in
                        FavoriteTeamRow(team: team, league: league, favoritesStore: favoritesStore)
                    }
                }
            } else if favorites.isEmpty, !query.isEmpty {
                Text("No matches in \(league.title).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if league == .ufc, catalog.unfollowed.isEmpty {
                Text("Follow a fighter from a bout on the UFC scoreboard.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if catalog.all.isEmpty {
                Text("No teams available.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(league.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct FavoriteCatalog {
    let league: League
    let favoritesStore: FavoritesStore
    let remoteTeams: [League: [TeamOption]]

    var favorites: [TeamOption] {
        let names = Dictionary((remoteTeams[league] ?? TeamCatalog.teams(for: league)).map { ($0.id, $0.name) },
                               uniquingKeysWith: { first, _ in first })
        // Keep favorites whose identity is absent from the current catalog, including UFC fighters.
        return favoritesStore.favorites(for: league).map { id in
            TeamOption(id: id, name: favoritesStore.favoriteName(for: id, in: league) ?? names[id] ?? id)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var unfollowed: [TeamOption] {
        let followed = favoritesStore.favorites(for: league)
        return (remoteTeams[league] ?? TeamCatalog.teams(for: league)).filter { !followed.contains($0.id) }
    }

    var all: [TeamOption] {
        favorites + unfollowed
    }
}

private struct FavoriteTeamRow: View {
    let team: TeamOption
    let league: League
    @ObservedObject var favoritesStore: FavoritesStore
    var showsLeague = false

    var body: some View {
        let isFavorite = favoritesStore.isFavorite(teamID: team.id, in: league)
        Button {
            favoritesStore.toggle(teamID: team.id, name: team.name, in: league)
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(team.name)
                    if showsLeague {
                        Text(league.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? BrandPalette.accent : Color.secondary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(showsLeague ? "\(team.name), \(league.title)" : team.name)
        .accessibilityValue(isFavorite ? "Following" : "Not following")
        .accessibilityHint(isFavorite ? "Remove from favorites" : "Add to favorites")
    }
}

private struct FavoriteSearchField: View {
    @Binding var text: String

    var body: some View {
#if os(watchOS)
        TextFieldLink(prompt: Text("Search"), label: {
            Label(text.isEmpty ? "Search" : text, systemImage: "magnifyingglass")
                .accessibilityLabel(text.isEmpty ? "Search teams and fighters" : "Search: \(text)")
        }, onSubmit: { submittedText in
            text = submittedText
        })
        .foregroundStyle(.primary)
        if !text.isEmpty {
            Button("Clear Search") { text = "" }
        }
#else
        TextField("Search teams or fighters", text: $text)
            .autocorrectionDisabled()
        if !text.isEmpty {
            Button("Clear Search") { text = "" }
        }
#endif
    }
}
