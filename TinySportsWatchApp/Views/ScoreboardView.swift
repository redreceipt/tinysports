import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                controlsCard
                content
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }

    private var controlsCard: some View {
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
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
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
            stateCard {
                ProgressView("Loading scores")
            }
        } else if let errorMessage = scoresStore.errorMessage, games.isEmpty {
            ErrorStateCard(message: errorMessage) {
                Task {
                    await scoresStore.refreshCurrentLeague()
                }
            }
        } else if games.isEmpty {
            stateCard {
                Text(emptyMessage)
                    .multilineTextAlignment(.center)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        } else {
            LazyVStack(spacing: 8) {
                ForEach(games) { game in
                GameRowView(game: game, highlighted: isFavorite(game, favorites: favorites))
                }
            }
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

    private func stateCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack {
            content()
        }
        .frame(maxWidth: .infinity, minHeight: 100)
        .padding(12)
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct ErrorStateCard: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.orange.opacity(0.9), Color.red.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: "wifi.exclamationmark")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
            }

            Text("Scores Unavailable")
                .font(.subheadline.weight(.bold))
                .minimumScaleFactor(0.75)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if AppConfiguration.usesLocalScoresServer {
                Text("Debug is using \(AppConfiguration.apiDisplayName)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
                .tint(.orange)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.orange.opacity(0.14), Color.red.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.orange.opacity(0.24), lineWidth: 1)
        )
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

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
