import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    @State private var showingOptions = false

    var body: some View {
        TabView(selection: $scoresStore.selectedDayOffset) {
            ForEach(scoresStore.availableDayOffsets, id: \.self) { dayOffset in
                List {
                    dayContent(for: dayOffset)
                }
                .tag(dayOffset)
            }
        }
        .tabViewStyle(.verticalPage(transitionStyle: .blur))
        .navigationTitle(scoresStore.title(for: scoresStore.selectedDayOffset))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingOptions = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
        }
        .sheet(isPresented: $showingOptions) {
            NavigationStack {
                ScoreboardOptionsView(
                    scoresStore: scoresStore,
                    refresh: {
                        Task {
                            await scoresStore.refreshVisibleRange()
                        }
                    }
                )
            }
        }
        .task {
            await scoresStore.refreshVisibleRange()
        }
    }

    @ViewBuilder
    private func dayContent(for dayOffset: Int) -> some View {
        let favorites = favoritesStore.favorites(for: scoresStore.selectedLeague)
        let games = scoresStore.displayedGames(for: favorites, dayOffset: dayOffset)

        if scoresStore.isLoading, dayOffset == scoresStore.selectedDayOffset, games.isEmpty {
            Section {
                HStack {
                    Spacer()
                    ProgressView("Loading scores")
                    Spacer()
                }
            }
        } else if let errorMessage = scoresStore.errorMessage,
                  dayOffset == scoresStore.selectedDayOffset,
                  games.isEmpty {
            Section {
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
            }
        } else if games.isEmpty {
            Section {
                ContentUnavailableView(
                    "No Games",
                    systemImage: "sportscourt",
                    description: Text(scoresStore.emptyMessage(for: dayOffset))
                )
            }
        } else {
            Section {
                rows(games: games, favorites: favorites)
            } footer: {
                if let lastUpdated = scoresStore.lastUpdated(for: scoresStore.selectedLeague, dayOffset: dayOffset) {
                    Text("Updated \(lastUpdated)")
                }
            }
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
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer()

                if highlighted {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(.yellow)
                }
            }

            teamLine(game.awayTeam)
            teamLine(game.homeTeam)
        }
        .padding(.vertical, 2)
    }

    private func teamLine(_ team: TeamScore) -> some View {
        HStack {
            Text(team.abbreviation)
                .font(.headline.monospaced())
                .frame(width: 40, alignment: .leading)

            Spacer()

            Text("\(team.score)")
                .font(.title3.monospacedDigit().weight(.semibold))
        }
    }
}

private struct ScoreboardOptionsView: View {
    @ObservedObject var scoresStore: ScoresStore
    let refresh: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section("League") {
                ForEach(League.allCases) { league in
                    optionRow(
                        title: league.title,
                        isSelected: scoresStore.selectedLeague == league
                    ) {
                        scoresStore.selectedLeague = league
                    }
                }
            }

            Section("Show") {
                ForEach(ScoreFilter.allCases) { filter in
                    optionRow(
                        title: filter.title,
                        isSelected: scoresStore.filter == filter
                    ) {
                        scoresStore.filter = filter
                    }
                }
            }

            Section {
                Button("Refresh Now", action: refresh)
            }
        }
        .navigationTitle("View")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") {
                    dismiss()
                }
            }
        }
    }

    private func optionRow(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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
