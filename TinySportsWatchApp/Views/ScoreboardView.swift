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
        .background(BrandPalette.background)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    ScoreboardMenuView(scoresStore: scoresStore)
                } label: {
                    Image(systemName: "line.3.horizontal")
                }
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
            VStack {
                ProgressView("Loading scores")
                    .tint(BrandPalette.accent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BrandPalette.background)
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
            .foregroundStyle(BrandPalette.primaryText)
            .background(BrandPalette.background)
        } else if games.isEmpty {
            Text(scoresStore.emptyMessage(for: dayOffset))
                .font(.footnote)
                .foregroundStyle(BrandPalette.primaryText.opacity(0.55))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(BrandPalette.background)
        } else {
            ScrollView {
                LazyVStack(spacing: 7) {
                    scoreboardHeader(games: games)
                    rows(games: games, favorites: favorites)
                }
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .background(BrandPalette.background)
        }
    }

    private func scoreboardHeader(games: [GameSummary]) -> some View {
        HStack(spacing: 8) {
            Text(scoresStore.selectedLeague.title)
                .font(.caption2.monospaced().weight(.bold))
                .foregroundStyle(BrandPalette.accent)

            Text(summaryText(for: games))
                .font(.caption2.monospaced())
                .foregroundStyle(BrandPalette.primaryText.opacity(0.55))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
    }

    private func summaryText(for games: [GameSummary]) -> String {
        let liveCount = games.filter { $0.status == .live }.count

        if liveCount > 0 {
            return "\(liveCount) LIVE"
        }

        return "\(games.count) GAMES"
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
            HStack(spacing: 6) {
                Text(statusLabel)
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 0)

                if highlighted {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.accent)
                }
            }

            VStack(spacing: 4) {
                teamLine(game.awayTeam, isLeader: game.awayTeam.score > game.homeTeam.score)
                teamLine(game.homeTeam, isLeader: game.homeTeam.score > game.awayTeam.score)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandPalette.panel)
        )
        .accessibilityElement(children: .combine)
    }

    private var statusLabel: String {
        switch game.status {
        case .scheduled:
            return game.statusText
        case .live:
            return game.displayClock.isEmpty ? "LIVE" : "LIVE  \(game.displayClock)"
        case .final:
            return "FINAL"
        }
    }

    private var statusColor: Color {
        switch game.status {
        case .scheduled:
            return BrandPalette.primaryText.opacity(0.48)
        case .live:
            return BrandPalette.live
        case .final:
            return BrandPalette.primaryText.opacity(0.68)
        }
    }

    private func teamLine(_ team: TeamScore, isLeader: Bool) -> some View {
        HStack(spacing: 8) {
            Text(team.abbreviation.uppercased())
                .font(.headline.monospaced().weight(.semibold))
                .foregroundStyle(teamTextColor(isLeader: isLeader))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(width: 48, alignment: .leading)

            Spacer(minLength: 0)

            Text(scoreText(for: team))
                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(scoreColor(isLeader: isLeader))
                .contentTransition(.numericText())
        }
    }

    private func teamTextColor(isLeader: Bool) -> Color {
        if game.status == .scheduled {
            return BrandPalette.primaryText.opacity(0.72)
        }

        return isLeader ? BrandPalette.primaryText : BrandPalette.primaryText.opacity(0.62)
    }

    private func scoreText(for team: TeamScore) -> String {
        game.status == .scheduled ? "" : "\(team.score)"
    }

    private func scoreColor(isLeader: Bool) -> Color {
        guard game.status != .scheduled else { return BrandPalette.primaryText.opacity(0.35) }

        return isLeader ? BrandPalette.accent : BrandPalette.primaryText.opacity(0.52)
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
        .scrollContentBackground(.hidden)
        .background(BrandPalette.background)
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
        .foregroundStyle(BrandPalette.primaryText)
    }
}
