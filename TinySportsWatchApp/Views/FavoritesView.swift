import SwiftUI

struct FavoritesView: View {
    @ObservedObject var favoritesStore: FavoritesStore
    @State private var searchText = ""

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
            !TeamCatalog.teams(for: league, matching: searchText).isEmpty
        }
    }

    @ViewBuilder
    private func teamSection(for league: League) -> some View {
        let teams = TeamCatalog.teams(for: league, matching: searchText)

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
                        .foregroundStyle(.yellow)
                }
            }
        }
        .foregroundStyle(.primary)
    }
}
