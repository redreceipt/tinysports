import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    @State private var showingOptions = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                headerRow
                content
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .sheet(isPresented: $showingOptions) {
            ScoreboardOptionsSheet(
                scoresStore: scoresStore,
                refresh: {
                    Task {
                        await scoresStore.refreshCurrentLeague()
                    }
                }
            )
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(scoresStore.selectedLeague.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.gray.opacity(0.12))
                .clipShape(Capsule())

            if scoresStore.filter == .favorites {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
            }

            Spacer()

            Button {
                showingOptions = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Color.gray.opacity(0.18))
                    .clipShape(Circle())
            }
        }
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

            VStack(spacing: 6) {
                scoreLine(game.awayTeam)
                scoreLine(game.homeTeam)
            }
        }
        .padding(10)
        .background(highlighted ? Color.yellow.opacity(0.14) : Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func scoreLine(_ team: TeamScore) -> some View {
        HStack(spacing: 10) {
            Text(team.abbreviation)
                .font(.title3.monospaced().weight(.semibold))
                .frame(width: 44, alignment: .leading)

            Spacer(minLength: 0)

            Text("\(team.score)")
                .font(.title3.monospacedDigit().weight(.bold))
        }
    }
}

private struct ScoreboardOptionsSheet: View {
    @ObservedObject var scoresStore: ScoresStore
    let refresh: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                optionsSection(title: "League") {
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

                optionsSection(title: "Show") {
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

                Button("Refresh Now", action: refresh)
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
            .padding(10)
        }
    }

    private func optionsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func selectorButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(isSelected ? Color.accentColor : Color.gray.opacity(0.16))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
