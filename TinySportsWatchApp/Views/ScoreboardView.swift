import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        VStack(spacing: 10) {
            leagueSelector
            filterSelector

            if let updatedAt = scoresStore.lastUpdated(for: scoresStore.selectedLeague) {
                Text("Updated \(updatedAt)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Button("Refresh") {
                Task {
                    await scoresStore.refreshCurrentLeague()
                }
            }
            .buttonStyle(.bordered)

            content
        }
        .padding(.horizontal, 8)
        .navigationTitle("TinySports")
    }

    private var leagueSelector: some View {
        HStack(spacing: 6) {
            ForEach(League.allCases) { league in
                selectorButton(
                    title: league.title,
                    isSelected: scoresStore.selectedLeague == league
                ) {
                    scoresStore.selectedLeague = league
                }
            }
        }
    }

    private var filterSelector: some View {
        HStack(spacing: 6) {
            ForEach(ScoreFilter.allCases) { filter in
                selectorButton(
                    title: filter.title,
                    isSelected: scoresStore.filter == filter
                ) {
                    scoresStore.filter = filter
                }
            }
        }
    }

    private func selectorButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.gray.opacity(0.2))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        let favorites = favoritesStore.favorites(for: scoresStore.selectedLeague)
        let games = scoresStore.displayedGames(for: favorites)

        if scoresStore.isLoading, games.isEmpty {
            Spacer()
            ProgressView("Loading scores")
            Spacer()
        } else if let errorMessage = scoresStore.errorMessage, games.isEmpty {
            Spacer()
            VStack(spacing: 8) {
                Text(errorMessage)
                    .multilineTextAlignment(.center)
                    .font(.headline)

                Button("Try Again") {
                    Task {
                        await scoresStore.refreshCurrentLeague()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        } else if games.isEmpty {
            Spacer()
            Text(emptyMessage)
                .multilineTextAlignment(.center)
                .font(.headline)
                .foregroundStyle(.secondary)
            Spacer()
        } else {
            List(games) { game in
                GameRowView(game: game, highlighted: isFavorite(game, favorites: favorites))
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }
            .listStyle(.carousel)
        }
    }

    private var emptyMessage: String {
        switch scoresStore.filter {
        case .all:
            return "No games right now."
        case .favorites:
            return "Pick favorite teams to filter scores."
        }
    }

    private func isFavorite(_ game: GameSummary, favorites: Set<String>) -> Bool {
        favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id)
    }
}

private struct GameRowView: View {
    let game: GameSummary
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(game.statusText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()

                if highlighted {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                }
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    teamLine(game.awayTeam)
                    teamLine(game.homeTeam)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 6) {
                    scoreLine(game.awayTeam.score)
                    scoreLine(game.homeTeam.score)
                }
            }
        }
        .padding(10)
        .background(highlighted ? Color.yellow.opacity(0.14) : Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func teamLine(_ team: TeamScore) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(team.abbreviation)
                .font(.headline.weight(.bold))
            Text(team.name)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func scoreLine(_ score: Int) -> some View {
        Text("\(score)")
            .font(.title3.monospacedDigit().weight(.bold))
    }
}
