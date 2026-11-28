import SwiftUI

@main
struct TinySportsPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            PhoneScoreboard(service: scoresService)
                .tint(BrandPalette.accent)
        }
    }
    private var scoresService: any ScoresFetching {
        if ProcessInfo.processInfo.environment["TINYSPORTS_SCREENSHOTS"] == "1" {
            return PreviewScoresService()
        }
        return RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    }
}

@MainActor
private struct PhoneScoreboard: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var scores: ScoresStore

    init(service: any ScoresFetching) {
        _scores = StateObject(wrappedValue: ScoresStore(service: service, showsLive: true))
    }

    var body: some View {
        NavigationStack {
            Group {
                if scores.showsLive {
                    liveBoard
                } else {
                    leagueBoard
                }
            }
            .navigationTitle(scores.showsLive ? "Live" : scores.selectedLeague.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    scoreboardMenu
                }
                if !scores.showsLive {
                    ToolbarItem(placement: .topBarTrailing) {
                        dateMenu
                    }
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            scores.setActive(phase == .active)
        }
    }

    private var scoreboardMenu: some View {
        Menu {
            menuItem("Live", selected: scores.showsLive) { scores.showLive() }
            Section("Leagues") {
                ForEach(League.allCases) { league in
                    menuItem(league.title, selected: !scores.showsLive && scores.selectedLeague == league) {
                        scores.show(league)
                    }
                }
            }
        } label: {
            Label("Scoreboards", systemImage: "line.3.horizontal")
                .labelStyle(.iconOnly)
        }
    }

    private var dateMenu: some View {
        Menu {
            ForEach(scores.availableDayOffsets, id: \.self) { offset in
                menuItem(scores.title(for: offset), selected: offset == scores.selectedDayOffset) {
                    scores.selectedDayOffset = offset
                }
            }
        } label: {
            Label(scores.title(for: scores.selectedDayOffset), systemImage: "calendar")
        }
    }

    private func menuItem(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    @ViewBuilder
    private var liveBoard: some View {
        let games = scores.liveGames(for: [:])
        let failure = scores.liveFetchFailure

        if !games.isEmpty {
            List {
                if let failure {
                    statusNotice(failure, isLive: true)
                }
                ForEach(games) { entry in
                    PhoneGameRow(game: entry.game, league: entry.league, showsLeague: true)
                }
            }
            .listStyle(.plain)
            .refreshable { await scores.refreshCurrentLeague() }
        } else if let failure {
            unavailable(failure)
        } else if !scores.hasLoadedLive {
            loading
        } else {
            emptyBoard("No live games", description: "No games are live across the supported leagues.")
        }
    }

    @ViewBuilder
    private var leagueBoard: some View {
        let day = scores.selectedDayOffset
        let league = scores.selectedLeague
        let games = scores.displayedGames(for: [], dayOffset: day)
        let failure = scores.fetchFailure(for: day)

        if !games.isEmpty {
            List {
                if let failure {
                    statusNotice(failure, isLive: false)
                }
                ForEach(games) { game in
                    PhoneGameRow(game: game, league: league, showsLeague: false)
                }
            }
            .listStyle(.plain)
            .refreshable { await scores.refreshCurrentLeague() }
        } else if let failure {
            unavailable(failure)
        } else if scores.isFetchingSelectedDay(day) || !scores.hasBoard(for: day) {
            loading
        } else {
            emptyBoard(scores.emptyMessage(for: day), description: "Choose another date or league.")
        }
    }

    private var loading: some View {
        ProgressView("Loading scores…")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyBoard(_ title: String, description: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "sportscourt")
        } description: {
            Text(description)
        } actions: {
            if !scores.showsLive {
                Button("See all live games") { scores.showLive() }
            }
        }
    }

    private func unavailable(_ failure: ScoreFetchFailure) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: failure == .noInternet ? "wifi.slash" : "wifi.exclamationmark")
        } description: {
            Text(failure.message)
        } actions: {
            Button("Try Again") { Task { await scores.refreshCurrentLeague() } }
                .buttonStyle(.borderedProminent)
        }
    }

    private func statusNotice(_ failure: ScoreFetchFailure, isLive: Bool) -> some View {
        let offline = failure == .noInternet
        let message = isLive ? "Some live scores may be missing or out of date." : "Showing saved scores."
        return Label(
            offline ? "Offline. \(message)" : message,
            systemImage: offline ? "wifi.slash" : "exclamationmark.circle"
        )
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

private struct PhoneGameRow: View {
    let game: GameSummary
    let league: League
    let showsLeague: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            teamLine(game.awayTeam, opponent: game.homeTeam)
            teamLine(game.homeTeam, opponent: game.awayTeam)

            HStack(spacing: 6) {
                if showsLeague {
                    Text(league.title)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if game.status == .live {
                    Circle()
                        .fill(BrandPalette.live)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                }
                Text(statusLabel)
                    .monospacedDigit()
                    .foregroundStyle(game.status == .live ? BrandPalette.live : Color.secondary)
            }
            .font(.caption.weight(.semibold))

            if league == .ufc, let result = game.details?.result {
                Text(result)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private var statusLabel: String {
        guard league == .ufc, game.status == .scheduled else { return game.statusText }
        return game.details?.note ?? GameStatus.scheduled.label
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
            Text(team.name)
                .font(.headline.width(.condensed))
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
                    .animation(.snappy, value: team.score)
            }
        }
        .foregroundStyle(lost ? .secondary : .primary)
    }
}
