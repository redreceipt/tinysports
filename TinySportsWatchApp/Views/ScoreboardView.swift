import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore
    let manageFavorites: () -> Void
    // Bound to the store directly, the pager re-renders mid-push and strands its page
    // indicator on the pushed screen until the crown turns (#127).
    @State private var selectedDayOffsets: [League: Int] = [:]
    @State private var knownDayOffsets: [League: [Int]] = [:]
    @State private var pagePosition: ScoresStore.Filter = .live

    var body: some View {
        ScoreboardPager(position: $pagePosition, commit: commitPage, page: filterPage)
        .onChange(of: scoresStore.currentFilter, initial: true) { _, current in
            if pagePosition != current { pagePosition = current }
            rememberVisibleDays()
        }
        .onChange(of: scoresStore.availableDayOffsets) { _, _ in rememberVisibleDays() }
        .onChange(of: favoriteLeagues) { _, leagues in
            if scoresStore.favoriteScheduleLeagues != nil { scoresStore.showFavorites(leagues: leagues) }
        }
        .navigationTitle(scoreboardTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    ScoreboardMenuView(selected: pagePosition, open: openPage)
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .accessibilityLabel("Scoreboards")
                }
            }
        }
    }

    private func commitPage(_ filter: ScoresStore.Filter) {
        scoresStore.selectFilter(filter, favoriteLeagues: favoriteLeagues)
        rememberVisibleDays()
    }

    private func openPage(_ filter: ScoresStore.Filter) {
        pagePosition = filter
        commitPage(filter)
    }

    private func rememberVisibleDays() {
        guard case .league(let league) = scoresStore.currentFilter else { return }
        let offsets = scoresStore.availableDayOffsets
        if knownDayOffsets[league] != offsets {
            knownDayOffsets[league] = offsets
        }
    }

    @ViewBuilder
    private func filterPage(_ filter: ScoresStore.Filter) -> some View {
        switch filter {
        case .live:
            liveContent
        case .favorites:
            favoriteContent
        case .league(let league):
            dayPager(for: league)
        }
    }

    private var scoreboardTitle: String {
        if scoresStore.showsLive { return "Live" }
        if scoresStore.favoriteScheduleLeagues != nil { return "Favorites" }
        let league = scoresStore.selectedLeague.title
        let date = scoresStore.title(for: scoresStore.selectedDayOffset)
        return "\(league) · \(date)"
    }

    private var favoriteLeagues: Set<League> {
        Set(favoritesStore.selections.filter { !$0.value.isEmpty }.keys)
    }

    @ViewBuilder
    private var favoriteContent: some View {
        let leagues = favoriteLeagues
        let pins = scoresStore.pinnedGames(for: .favorites)
        let pinnedIDs = Set(pins.map(\.id))
        let sections = scoresStore.scheduleSections(leagues: leagues, favorites: favoritesStore.selections)
        let failure = scoresStore.scheduleFetchFailure(leagues: leagues) ?? scoresStore.pinnedFetchFailure

        if leagues.isEmpty && pins.isEmpty {
            ContentUnavailableView {
                Label("No favorites yet", systemImage: "star")
            } description: {
                Text("Follow teams to see their games here.")
            } actions: {
                Button("Manage Favorites", action: manageFavorites)
            }
        } else if !pins.isEmpty || !sections.isEmpty {
            List {
                pinnedSection(pins)
                if let failure {
                    Label(failure.title, systemImage: failure == .noInternet ? "wifi.slash" : "exclamationmark.circle")
                        .font(.caption2)
                }
                ForEach(sections) { section in
                    let games = section.games.filter { !pinnedIDs.contains($0.id) }
                    if !games.isEmpty {
                        Section(scoresStore.title(for: section.offset)) {
                            ForEach(games, content: overviewGameRow)
                        }
                    }
                }
            }
            .refreshable { await scoresStore.refreshFavorites(leagues: leagues, force: true) }
        } else if let failure {
            unavailable(failure) { await scoresStore.refreshFavorites(leagues: leagues, force: true) }
        } else if !scoresStore.hasLoadedSchedule(leagues: leagues) {
            ProgressView("Loading scores")
        } else {
            Text("No recent or upcoming games for your favorites.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var liveContent: some View {
        let pins = scoresStore.pinnedGames(for: .live)
        let pinnedIDs = Set(pins.map(\.id))
        let liveGames = scoresStore.liveGames(for: favoritesStore.selections).filter { !pinnedIDs.contains($0.id) }

        if !pins.isEmpty || !liveGames.isEmpty {
            List {
                pinnedSection(pins)
                if scoresStore.liveFetchFailure == .noInternet {
                    Label("Offline · scores may be out of date", systemImage: "wifi.slash")
                        .font(.caption2)
                }
                ForEach(liveGames) { liveGame in
                    overviewGameRow(liveGame)
                }
            }
        } else if let failure = scoresStore.liveFetchFailure {
            unavailable(failure) { await scoresStore.refreshCurrentLeague() }
        } else if !scoresStore.hasLoadedLive {
            ProgressView("Loading scores")
        } else {
            Text("No live games")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func pinnedSection(_ pins: [ScoresStore.PinnedGame]) -> some View {
        if !pins.isEmpty {
            Section("Pinned Games") {
                ForEach(pins) { pin in
                    overviewGameRow(.init(league: pin.league, game: pin.game))
                }
            }
        }
    }

    private func gameDetail(_ game: GameSummary, league: League) -> some View {
        let pinned = scoresStore.isPinned(game, league: league)
        return GameDetailView(game: game, league: league)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        scoresStore.togglePin(game, league: league)
                    } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin")
                            .accessibilityLabel(pinned ? "Unpin Game" : "Pin Game")
                    }
                }
            }
    }

    private func overviewGameRow(_ liveGame: ScoresStore.LiveGame) -> some View {
        NavigationLink {
            gameDetail(liveGame.game, league: liveGame.league)
        } label: {
            GameRowView(
                game: liveGame.game,
                league: liveGame.league,
                favoritesStore: favoritesStore,
                highlighted: isFavorite(
                    liveGame.game, favorites: favoritesStore.favorites(for: liveGame.league)
                ),
                showsLeague: true,
                pinned: scoresStore.isPinned(liveGame.game, league: liveGame.league)
            )
        }
    }

    private func dayPager(for league: League) -> some View {
        let isSelected = scoresStore.currentFilter == .league(league)
        let offsets = knownDayOffsets[league] ?? [0]
        let selection = Binding(
            get: { selectedDayOffsets[league, default: 0] },
            set: { newDay in
                guard scoresStore.currentFilter == .league(league) else { return }
                let oldDay = selectedDayOffsets[league, default: 0]
                let available = scoresStore.availableDayOffsets
                // When a placeholder date disappears, keep the store's chosen day.
                guard available.contains(oldDay), available.contains(newDay) else {
                    selectedDayOffsets[league] = scoresStore.selectedDayOffset
                    return
                }
                selectedDayOffsets[league] = newDay
                if scoresStore.selectedDayOffset != newDay { scoresStore.selectedDayOffset = newDay }
            }
        )
        return TabView(selection: selection) {
            ForEach(offsets, id: \.self) { dayOffset in
                dayContent(for: dayOffset, league: league)
                    .tag(dayOffset)
            }
        }
        .tabViewStyle(.verticalPage(transitionStyle: .blur))
        .onChange(of: scoresStore.selectedDayOffset, initial: true) { _, dayOffset in
            if isSelected { selectedDayOffsets[league] = dayOffset }
        }
        .onChange(of: isSelected) { _, isNowSelected in
            if isNowSelected { selectedDayOffsets[league] = scoresStore.selectedDayOffset }
        }
    }

    @ViewBuilder
    private func dayContent(for dayOffset: Int, league: League) -> some View {
        let favorites = favoritesStore.favorites(for: league)
        let pins = scoresStore.pinnedGames(for: .league(league), dayOffset: dayOffset)
        let pinnedIDs = Set(pins.map(\.game.id))
        let games = scoresStore.displayedGames(for: favorites, dayOffset: dayOffset, league: league)
            .filter { !pinnedIDs.contains($0.id) }

        let failure = scoresStore.fetchFailure(for: dayOffset, league: league)
        if pins.isEmpty, games.isEmpty, let failure {
            unavailable(failure) {
                await scoresStore.refresh(league: league, dayOffset: dayOffset, force: true)
            }
        } else if pins.isEmpty, games.isEmpty, !scoresStore.hasBoard(for: dayOffset, league: league),
                  dayOffset == selectedDayOffsets[league, default: 0] {
            ProgressView("Loading scores")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if pins.isEmpty && games.isEmpty {
            Text(scoresStore.emptyMessage(for: dayOffset))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                pinnedSection(pins)
                if failure == .noInternet {
                    Label("Offline · showing saved scores", systemImage: "wifi.slash")
                        .font(.caption2)
                }
                rows(games: games, favorites: favorites, league: league)
            }
        }
    }

    private func unavailable(
        _ failure: ScoreFetchFailure,
        retry: @escaping @MainActor () async -> Void
    ) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: failure == .noInternet ? "wifi.slash" : "wifi.exclamationmark")
        } description: {
            Text(failure.message)
        } actions: {
            Button("Try Again") {
                Task { await retry() }
            }
        }
    }

    @ViewBuilder
    private func rows(games: [GameSummary], favorites: Set<String>, league: League) -> some View {
        ForEach(games) { game in
            NavigationLink {
                gameDetail(game, league: league)
            } label: {
                GameRowView(
                    game: game,
                    league: league,
                    favoritesStore: favoritesStore,
                    highlighted: isFavorite(game, favorites: favorites),
                    pinned: scoresStore.isPinned(game, league: league)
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
    var showsLeague = false
    var pinned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if league == .ufc {
                fighterLine(game.awayTeam)
                fighterLine(game.homeTeam)
            } else {
                teamLine(game.awayTeam, opponent: game.homeTeam)
                teamLine(game.homeTeam, opponent: game.awayTeam)
            }

            HStack(spacing: 4) {
                if highlighted {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.accent)
                }

                if pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.accent)
                        .accessibilityLabel("Pinned")
                }
                if showsLeague {
                    Text(league.title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if game.status == .scheduled,
                   let network = game.details?.broadcast?.components(separatedBy: ", ").first {
                    Text(network)
                        .font(.footnote.width(.condensed))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if game.status == .live, let excitement = game.excitement {
                    // ~5 is a tight finish or late upset; blowouts score ~0 and show empty bars.
                    Image(systemName: "cellularbars", variableValue: min(excitement / 5, 1))
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.live)
                        .accessibilityLabel("Excitement \(Int(min(excitement / 5, 1) * 100)) percent")
                }

                Text(statusLabel)
                    .font(.footnote.weight(.semibold).width(.condensed).monospacedDigit())
                    .foregroundStyle(game.status == .live ? BrandPalette.live : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(.vertical, 2)
    }

    private var statusLabel: String {
        // Scheduled UFC bouts share the card start time, so show the bout instead of repeating it.
        guard league == .ufc, game.status == .scheduled else { return game.statusText }
        return game.details?.note ?? GameStatus.scheduled.label
    }

    private func fighterLine(_ fighter: TeamScore) -> some View {
        let isFavorite = favoritesStore.isFavorite(teamID: fighter.id, in: league)
        // Winner/loser styling mirrors the team-row convention; unknown stays neutral.
        let won = game.status == .final && fighter.winner == true
        let lost = game.status == .final && fighter.winner == false

        return HStack(spacing: 6) {
            Text(fighter.name)
                .font(.headline.width(.condensed))
                .foregroundStyle(lost ? .secondary : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if won {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(BrandPalette.win)
            }

            Spacer()

            Button {
                favoritesStore.toggle(teamID: fighter.id, name: fighter.name, in: league)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.caption)
                    .foregroundStyle(isFavorite ? BrandPalette.accent : .secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func teamLine(_ team: TeamScore, opponent: TeamScore) -> some View {
        // Only a final result dims the loser; live games stay full-bright like a scoreboard.
        let lost = game.status == .final && team.score < opponent.score

        return HStack(spacing: 4) {
            if let rank = team.rank {
                Text("\(rank)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text(team.abbreviation)
                .font(.headline.weight(.bold).width(.condensed))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if game.status == .live, game.details?.possession == team.id {
                Image(systemName: "football.fill")
                    .font(.caption2)
                    .foregroundStyle(game.details?.redZone == true ? BrandPalette.live : .secondary)
                    .accessibilityLabel(game.details?.redZone == true ? "Has the ball in the red zone" : "Has the ball")
            }

            Spacer()

            if game.status != .scheduled {
                Text("\(team.score)")
                    .font(.scoreboard(.title2))
                    .contentTransition(.numericText(value: Double(team.score)))
                    .animation(.snappy, value: team.score)
            }
        }
        .foregroundStyle(lost ? .secondary : .primary)
    }
}

private struct ScoreboardMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let selected: ScoresStore.Filter
    let open: (ScoresStore.Filter) -> Void

    var body: some View {
        List {
            Section("League") {
                menuRow(title: "Live", isSelected: selected == .live) {
                    open(.live)
                    dismiss()
                }

                menuRow(title: "Favorites", isSelected: selected == .favorites) {
                    open(.favorites)
                    dismiss()
                }

                menuRow(title: "Pinned Games", isSelected: selected == .pins) {
                    open(.pins)
                    dismiss()
                }

                ForEach(League.allCases) { league in
                    menuRow(
                        title: league.title,
                        isSelected: selected == .league(league)
                    ) {
                        open(.league(league))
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
