import SwiftUI

@main
struct TinySportsPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            PhoneScoreboard(service: RemoteScoresService(baseURL: AppConfiguration.apiBaseURL))
                .tint(BrandPalette.accent)
        }
    }
}

@MainActor
private struct PhoneScoreboard: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var scores: ScoresStore
    @State private var pagePosition: ScoresStore.Filter = .live
    @State private var showsScoreboardSelector = false
    @StateObject private var favorites: FavoritesStore
    @StateObject private var gameNotifications: GameNotificationStore
    @StateObject private var liveActivity = GameActivityController()
    @State private var remoteTeams: [League: [TeamOption]] = [:]
    private let teamsService: any TeamsFetching

    init(service: any ScoresFetching & TeamsFetching) {
        teamsService = service
        _scores = StateObject(wrappedValue: ScoresStore(service: service, showsLive: true, showsLeagueSchedule: true))
        _favorites = StateObject(wrappedValue: FavoritesStore())
        _gameNotifications = StateObject(wrappedValue: GameNotificationStore(service: service))
    }

    var body: some View {
        NavigationStack {
            ScoreboardPager(position: $pagePosition, commit: commitPage, page: filterPage)
            .navigationTitle(boardTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsScoreboardSelector = true
                    } label: {
                        Label("Scoreboards", systemImage: "line.3.horizontal")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        FavoritesView(
                            favoritesStore: favorites, gameNotifications: gameNotifications,
                            teamsService: teamsService, remoteTeams: $remoteTeams
                        )
                    } label: {
                        Label("Manage Favorites", systemImage: "star.fill")
                    }
                }
            }
        }
        .sheet(isPresented: $showsScoreboardSelector) {
            PhoneScoreboardSelector(selected: pagePosition) { filter in
                showsScoreboardSelector = false
                openPage(filter)
            }
        }
        .modifier(CloudSettingsSyncModifier(favorites: favorites, scores: scores))
        .onChange(of: scenePhase, initial: true) { _, phase in
            scores.setActive(phase == .active)
        }
        .onChange(of: favoriteLeagues) { _, leagues in
            if scores.favoriteScheduleLeagues != nil { scores.showFavorites(leagues: leagues) }
        }
        .task(id: activityRefreshKey) {
            guard scenePhase == .active else { return }
            await refreshTrackedScores()
        }
        .task(id: GameNotificationStore.RefreshKey(
            active: scenePhase == .active, enabled: gameNotifications.isEnabled, favorites: favorites.selections
        )) {
            if scenePhase == .active {
                await gameNotifications.refresh(favorites: favorites.selections)
            }
        }
    }

    private func commitPage(_ filter: ScoresStore.Filter) {
        scores.selectFilter(filter, favoriteLeagues: favoriteLeagues)
    }

    private func openPage(_ filter: ScoresStore.Filter) {
        // A menu jump may be nonadjacent; don't animate through every league.
        pagePosition = filter
        commitPage(filter)
    }

    @ViewBuilder
    private func filterPage(_ filter: ScoresStore.Filter) -> some View {
        switch filter {
        case .live:
            liveBoard
        case .favorites:
            scheduleBoard(leagues: favoriteLeagues, onlyFavorites: true)
        case .league(let league):
            scheduleBoard(leagues: [league], onlyFavorites: false)
        }
    }

    private var boardTitle: String {
        if scores.showsLive { return "Live" }
        if scores.favoriteScheduleLeagues != nil { return "Favorites" }
        return scores.selectedLeague.title
    }

    private var favoriteLeagues: Set<League> {
        Set(favorites.selections.filter { !$0.value.isEmpty }.keys)
    }

    @ViewBuilder
    private var liveBoard: some View {
        let pins = scores.pinnedGames(for: .live)
        let pinnedIDs = Set(pins.map(\.id))
        let games = scores.liveGames(for: favorites.selections).filter { !pinnedIDs.contains($0.id) }
        let failure = scores.liveFetchFailure

        if !pins.isEmpty || !games.isEmpty {
            List {
                pinnedSection(pins, showsLeague: true)
                if let failure {
                    statusNotice(failure, isLive: true)
                }
                ForEach(games) { entry in
                    gameLink(entry.game, league: entry.league, showsLeague: true)
                }
            }
            .listStyle(.plain)
            .refreshable { await scores.refreshCurrentLeague() }
        } else if let failure {
            unavailable(failure) { await scores.refreshCurrentLeague() }
        } else if !scores.hasLoadedLive {
            loading
        } else {
            emptyBoard("No live games", description: "No games are live across the supported leagues.")
        }
    }

    @ViewBuilder
    private func scheduleBoard(leagues: Set<League>, onlyFavorites: Bool) -> some View {
        let pins = scores.pinnedGames.filter { onlyFavorites || leagues.contains($0.league) }
        let pinnedIDs = Set(pins.map(\.id))
        let sections = scores.scheduleSections(leagues: leagues, favorites: onlyFavorites ? favorites.selections : nil)
        let failure = scores.scheduleFetchFailure(leagues: leagues)
            ?? (onlyFavorites ? scores.pinnedFetchFailure : nil)

        if leagues.isEmpty && pins.isEmpty {
            ContentUnavailableView {
                Label("No favorites yet", systemImage: "star")
            } description: {
                Text("Follow teams to see their games here.")
            } actions: {
                NavigationLink("Manage Favorites") {
                    FavoritesView(
                        favoritesStore: favorites, gameNotifications: gameNotifications,
                        teamsService: teamsService, remoteTeams: $remoteTeams
                    )
                }
            }
        } else if !pins.isEmpty || !sections.isEmpty {
            List {
                pinnedSection(pins, showsLeague: onlyFavorites)
                if let failure {
                    statusNotice(failure, isLive: false)
                }
                ForEach(sections) { section in
                    let games = section.games.filter { !pinnedIDs.contains($0.id) }
                    if !games.isEmpty {
                        Section(scores.title(for: section.offset)) {
                            ForEach(games) { entry in
                                gameLink(entry.game, league: entry.league, showsLeague: onlyFavorites)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .refreshable {
                if onlyFavorites {
                    await scores.refreshFavorites(leagues: leagues, force: true)
                } else {
                    await scores.refreshSchedule(leagues: leagues, force: true)
                }
            }
        } else if let failure {
            unavailable(failure) { await scores.refreshSchedule(leagues: leagues, force: true) }
        } else if !scores.hasLoadedSchedule(leagues: leagues) {
            loading
        } else {
            emptyBoard(
                "No games in this schedule",
                description: "Showing yesterday, today and the next seven days.",
                showsLiveShortcut: true
            )
        }
    }

    @ViewBuilder
    private func pinnedSection(_ pins: [ScoresStore.PinnedGame], showsLeague: Bool) -> some View {
        if !pins.isEmpty {
            Section("Pinned Games") {
                ForEach(pins) { pin in
                    gameLink(pin.game, league: pin.league, showsLeague: showsLeague)
                }
            }
        }
    }

    private func gameLink(_ game: GameSummary, league: League, showsLeague: Bool) -> some View {
        let followed = favorites.favorites(for: league)
        let highlighted = followed.contains(game.awayTeam.id) || followed.contains(game.homeTeam.id)
        return NavigationLink {
            CurrentGameDetail(scores: scores, snapshot: game, league: league)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            pinAction(game, league: league)
                            followingAction(game.awayTeam, league: league)
                            followingAction(game.homeTeam, league: league)
                        } label: {
                            Label("Game actions", systemImage: "ellipsis.circle")
                        }
                    }
                }
        } label: {
            PhoneGameRow(
                game: game, league: league, showsLeague: showsLeague, highlighted: highlighted,
                pinned: scores.isPinned(game, league: league)
            )
        }
        .contextMenu {
            pinAction(game, league: league)
            followingAction(game.awayTeam, league: league)
            followingAction(game.homeTeam, league: league)
        }
    }

    private struct ActivityRefreshKey: Equatable {
        let active: Bool
        let favorites: [League: Set<String>]
        let pins: Set<String>
    }

    private var activityRefreshKey: ActivityRefreshKey {
        ActivityRefreshKey(active: scenePhase == .active, favorites: favorites.selections,
                           pins: Set(scores.pinnedGames.map(\.id)))
    }

    private func refreshTrackedScores() async {
        while !Task.isCancelled {
            let leagues = favoriteLeagues.union(scores.pinnedGames.map(\.league)).union(liveActivity.trackedLeagues)
            if !scores.showsLive, !leagues.isEmpty {
                await scores.refreshSchedule(leagues: leagues, offsets: [0, -1])
            }
            guard !Task.isCancelled else { return }

            let pinnedIDs = Set(scores.pinnedGames.map(\.id))
            let selections = favorites.selections
            let candidates = scores.activityCandidates(favorites: selections, pinnedIDs: pinnedIDs)
            await liveActivity.reconcile(boards: Array(scores.boards.values), candidates: candidates,
                                         pinnedIDs: pinnedIDs, favorites: selections)
            if leagues.isEmpty { return }
            do {
                try await Task.sleep(for: .seconds(20))
            } catch {
                return
            }
        }
    }

    private func pinAction(_ game: GameSummary, league: League) -> some View {
        let pinned = scores.isPinned(game, league: league)
        return Button {
            scores.togglePin(game, league: league)
        } label: {
            Label(pinned ? "Unpin Game" : "Pin Game", systemImage: pinned ? "pin.slash" : "pin")
        }
    }

    private func followingAction(_ team: TeamScore, league: League) -> some View {
        let following = favorites.isFavorite(teamID: team.id, in: league)
        return Button {
            favorites.toggle(teamID: team.id, name: team.name, in: league)
        } label: {
            Label(
                following ? "Unfollow \(team.name)" : "Follow \(team.name)",
                systemImage: following ? "star.slash" : "star"
            )
        }
    }

    private var loading: some View {
        ProgressView("Loading scores…")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyBoard(_ title: String, description: String, showsLiveShortcut: Bool = false) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "sportscourt")
        } description: {
            Text(description)
        } actions: {
            if showsLiveShortcut {
                Button("See all live games") { openPage(.live) }
            }
        }
    }

    private func unavailable(
        _ failure: ScoreFetchFailure, retry: @escaping @MainActor () async -> Void
    ) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: failure == .noInternet ? "wifi.slash" : "wifi.exclamationmark")
        } description: {
            Text(failure.message)
        } actions: {
            Button("Try Again") { Task { await retry() } }
                .buttonStyle(.borderedProminent)
        }
    }

    private func statusNotice(_ failure: ScoreFetchFailure, isLive: Bool) -> some View {
        let offline = failure == .noInternet
        let message = isLive ? "Some live scores may be missing or out of date."
            : "Some dates may be missing or out of date."
        return Label(
            offline ? "Offline. \(message)" : message,
            systemImage: offline ? "wifi.slash" : "exclamationmark.circle"
        )
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

private struct PhoneScoreboardSelector: View {
    @Environment(\.dismiss) private var dismiss
    let selected: ScoresStore.Filter
    let select: (ScoresStore.Filter) -> Void

    var body: some View {
        NavigationStack {
            List {
                row("Live", for: .live)
                row("Favorites", for: .favorites)

                Section("Leagues") {
                    ForEach(League.allCases) { league in
                        row(league.title, for: .league(league))
                    }
                }
            }
            .navigationTitle("Scoreboards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func row(_ title: String, for filter: ScoresStore.Filter) -> some View {
        Button {
            select(filter)
        } label: {
            HStack {
                Text(title)
                Spacer()
                if selected == filter {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected == filter ? .isSelected : [])
    }
}

private struct PhoneGameRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let game: GameSummary
    let league: League
    let showsLeague: Bool
    let highlighted: Bool
    let pinned: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            teamLine(game.awayTeam, opponent: game.homeTeam)
            teamLine(game.homeTeam, opponent: game.awayTeam)

            HStack(spacing: 6) {
                if highlighted {
                    Image(systemName: "star.fill")
                        .foregroundStyle(BrandPalette.accent)
                        .accessibilityLabel("Favorite")
                }
                if pinned {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(BrandPalette.accent)
                        .accessibilityLabel("Pinned")
                }
                if showsLeague {
                    Text(league.title)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if game.status == .live, let excitement = game.excitement, excitement.isFinite {
                    GameExcitementMeter(score: excitement)
                }
                if game.status == .live {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                }
                Text(statusLabel)
                    .monospacedDigit()
                    .foregroundStyle(game.status == .live ? Color.primary : .secondary)
                    .accessibilityLabel(game.status == .live ? "Live, \(statusLabel)" : statusLabel)
            }
            .font(.caption.weight(.semibold))

            GameCardNotes(game: game, league: league)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private var statusLabel: String {
        guard league == .ufc, game.status == .scheduled else { return game.statusText }
        return GameStatus.scheduled.label
    }

    private func teamLine(_ team: TeamScore, opponent: TeamScore) -> some View {
        let isFight = league == .ufc
        let lost = game.status == .final && (isFight ? team.winner == false : team.score < opponent.score)

        return HStack(spacing: 6) {
            if let rank = team.rank {
                Text("\(rank)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(team.name)
                    .font(.headline.width(.condensed))
                if game.status == .scheduled, let record = team.record, !record.isEmpty {
                    Text(record)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if game.status == .live, game.details?.possession == team.id {
                Image(systemName: "football.fill")
                    .font(.caption)
                    .foregroundStyle(game.details?.redZone == true ? BrandPalette.live : Color.secondary)
                    .accessibilityLabel("Has possession")
            }
            Spacer(minLength: 4)
            if isFight, game.status == .final, team.winner == true {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(BrandPalette.win)
                    .accessibilityLabel("Winner")
            }
            if !isFight, game.status != .scheduled {
                Text(team.score, format: .number)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText(value: Double(team.score)))
                    .animation(reduceMotion ? nil : .snappy, value: team.score)
            }
        }
        .foregroundStyle(lost ? .secondary : .primary)
    }
}
