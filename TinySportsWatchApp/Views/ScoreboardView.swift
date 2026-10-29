import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    // Bound to the store directly, the pager re-renders mid-push and strands its page
    // indicator on the pushed screen until the crown turns (#127).
    @State private var selectedDayOffset = 0

    var body: some View {
        TabView(selection: $selectedDayOffset) {
            ForEach(scoresStore.availableDayOffsets, id: \.self) { dayOffset in
                dayContent(for: dayOffset)
                .tag(dayOffset)
            }
        }
        .tabViewStyle(.verticalPage(transitionStyle: .blur))
        .onChange(of: selectedDayOffset) { oldDayOffset, dayOffset in
            // Removing the shown page snaps the pager to the first one; keep the store's day instead.
            guard scoresStore.availableDayOffsets.contains(oldDayOffset) else {
                selectedDayOffset = scoresStore.selectedDayOffset
                return
            }
            if dayOffset != scoresStore.selectedDayOffset {
                scoresStore.selectedDayOffset = dayOffset
            }
        }
        .onChange(of: scoresStore.selectedDayOffset, initial: true) { _, dayOffset in
            selectedDayOffset = dayOffset
        }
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
            NavigationLink {
                GameDetailView(game: game, league: scoresStore.selectedLeague)
            } label: {
                GameRowView(
                    game: game,
                    league: scoresStore.selectedLeague,
                    favoritesStore: favoritesStore,
                    highlighted: isFavorite(game, favorites: favorites)
                )
            }
        }
    }

    private func isFavorite(_ game: GameSummary, favorites: Set<String>) -> Bool {
        favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id)
    }
}

private struct GameRowView: View {
    let game: GameSummary
    let league: League
    @ObservedObject var favoritesStore: FavoritesStore
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                // Scheduled UFC bouts share the card start time, which is not a
                // per-fight kickoff, so label them instead of repeating one time.
                Text(league == .ufc && game.status == .scheduled ? GameStatus.scheduled.label : game.statusText)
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
                if league == .ufc {
                    fighterLine(game.awayTeam)
                    fighterLine(game.homeTeam)
                } else {
                    let showScore = game.status != .scheduled
                    teamLine(game.awayTeam, isLeader: game.awayTeam.score > game.homeTeam.score, showScore: showScore)
                    teamLine(game.homeTeam, isLeader: game.homeTeam.score > game.awayTeam.score, showScore: showScore)
                }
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

    private func fighterLine(_ fighter: TeamScore) -> some View {
        let isFavorite = favoritesStore.isFavorite(teamID: fighter.id, in: league)
        // Winner/loser styling mirrors the team-row leader convention; unknown stays neutral.
        let won = game.status == .final && fighter.winner == true
        let lost = game.status == .final && fighter.winner == false

        return HStack(spacing: 8) {
            Text(fighter.name)
                .font(.headline)
                .fontWeight(won ? .semibold : nil)
                .foregroundStyle(lost ? .secondary : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer()

            Button {
                favoritesStore.toggle(teamID: fighter.id, name: fighter.name, in: league)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.caption)
                    .foregroundStyle(isFavorite ? BrandPalette.favorite : .secondary)
            }
            .buttonStyle(.plain)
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
    @Environment(\.dismiss) private var dismiss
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
                        dismiss()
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
