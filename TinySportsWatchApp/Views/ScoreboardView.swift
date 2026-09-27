import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        TabView(selection: $scoresStore.selectedDayOffset) {
            ForEach(scoresStore.availableDayOffsets, id: \.self) { dayOffset in
                dayContent(for: dayOffset)
                .tag(dayOffset)
            }
        }
        .tabViewStyle(.verticalPage(transitionStyle: .blur))
        .navigationTitle(scoresStore.title(for: scoresStore.selectedDayOffset))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    ScoreboardMenuView(scoresStore: scoresStore)
                } label: {
                    Image(systemName: "line.3.horizontal")
                }
            }
        }
    }

    @ViewBuilder
    private func dayContent(for dayOffset: Int) -> some View {
        let favorites = favoritesStore.favorites(for: scoresStore.selectedLeague)
        let games = scoresStore.displayedGames(for: favorites, dayOffset: dayOffset)

        if scoresStore.isLoading, dayOffset == scoresStore.selectedDayOffset, games.isEmpty {
            VStack {
                ProgressView("Loading scores")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage = scoresStore.errorMessage,
                  dayOffset == scoresStore.selectedDayOffset,
                  games.isEmpty {
            ContentUnavailableView {
                Label("Scores Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("Try Again") {
                    Task {
                        await scoresStore.refreshCurrentLeague()
                    }
                }
            }
        } else if games.isEmpty {
            Text(scoresStore.emptyMessage(for: dayOffset))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                rows(games: games, favorites: favorites)
            }
            .scrollContentBackground(.hidden)
            .background(BrandPalette.background)
        }
    }

    @ViewBuilder
    private func rows(games: [GameSummary], favorites: Set<String>) -> some View {
        ForEach(games) { game in
            GameRowView(game: game, highlighted: isFavorite(game, favorites: favorites))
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
                    .font(.caption2.monospaced())
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer()

                if highlighted {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.favorite)
                }
            }

            VStack(spacing: 5) {
                let showScore = game.status != .scheduled
                teamLine(game.awayTeam, isLeader: game.awayTeam.score > game.homeTeam.score, showScore: showScore)
                teamLine(game.homeTeam, isLeader: game.homeTeam.score > game.awayTeam.score, showScore: showScore)
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(BrandPalette.panel)
    }

    private var statusColor: Color {
        switch game.status {
        case .scheduled:
            return BrandPalette.line
        case .live:
            return BrandPalette.live
        case .final:
            return BrandPalette.line
        }
    }

    private func teamLine(_ team: TeamScore, isLeader: Bool, showScore: Bool) -> some View {
        HStack(spacing: 8) {
            Text(team.abbreviation)
                .font(.headline.monospaced().width(.condensed))
                .foregroundStyle(isLeader ? .white : BrandPalette.line)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 40, alignment: .leading)

            Spacer()

            if showScore {
                Text("\(team.score)")
                    .font(.title2.monospacedDigit().weight(.semibold).width(.condensed))
                    .foregroundStyle(isLeader ? BrandPalette.accent : BrandPalette.line)
            }
        }
    }
}

private struct ScoreboardMenuView: View {
    @ObservedObject var scoresStore: ScoresStore

    var body: some View {
        List {
            Section("League") {
                ForEach(League.allCases) { league in
                    menuRow(
                        title: league.title,
                        isSelected: scoresStore.selectedLeague == league
                    ) {
                        scoresStore.selectedLeague = league
                    }
                }
            }

        }
    }

    private func menuRow(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()

                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
    }
}
