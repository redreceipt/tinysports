import SwiftUI

@main
struct TinySportsTVApp: App {
    var body: some Scene {
        WindowGroup {
            TVScoreboard(service: service)
                .tint(BrandPalette.accent)
        }
    }

    private var service: any ScoresFetching {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-scores") {
            return PreviewScoresService()
        }
#endif
        return RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
    }
}

@MainActor
private struct TVScoreboard: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var scores: ScoresStore
    @AppStorage("tinysports.tv.wall") private var wallData = Data()
    @State private var showingWall = false
    @State private var selectedLeague: League?
    @State private var selectedDayOffset = 0

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 44), count: 3)
    private let wallLimit = 4

    init(service: any ScoresFetching) {
        _scores = StateObject(wrappedValue: ScoresStore(service: service, showsLive: true))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 30) {
                controls
                if selectedLeague != nil { dates }
                board
            }
            .padding(.horizontal, 42)
            .padding(.vertical, 24)
            .navigationDestination(for: WallGame.self) { entry in
                TVGameDetails(
                    entry: resolved(entry),
                    onWall: wall.contains { $0.id == entry.id },
                    wallIsFull: wall.count >= wallLimit
                ) { toggleWall(entry) }
            }
            .fullScreenCover(isPresented: $showingWall) {
                wallScreen
            }
        }
        .task(id: activeBoard) {
            guard let request = activeBoard else { return }
            await refreshBoard(request)
        }
    }

    private var wall: [WallGame] {
        (try? JSONDecoder().decode([WallGame].self, from: wallData)) ?? []
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("TinySports")
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .foregroundStyle(BrandPalette.accent)
                Spacer()
                Button {
                    showingWall = true
                } label: {
                    Label("Game Wall · \(wall.count)", systemImage: "square.grid.2x2")
                }
                Button {
                    Task { await reload() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            HStack(spacing: 18) {
                filter("Live", selected: selectedLeague == nil) { selectedLeague = nil }
                ForEach(League.allCases) { league in
                    filter(league.title, selected: selectedLeague == league) {
                        selectedDayOffset = 0
                        selectedLeague = league
                    }
                }
                Spacer()
            }
        }
        .focusSection()
    }

    private func filter(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.callout.bold())
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dateTitle: String {
        let calendar = Calendar.scoreboard
        let weekday = calendar.scoreboardWeekdayString(forOffset: selectedDayOffset)
        let date = calendar.scoreboardShortDateString(forOffset: selectedDayOffset)
        return "\(weekday), \(date)"
    }

    private var dates: some View {
        HStack(spacing: 18) {
            Button {
                selectedDayOffset -= 1
            } label: {
                Label("Previous date", systemImage: "chevron.left")
                    .labelStyle(.iconOnly)
            }
            .disabled(selectedDayOffset <= -7)
            Text(dateTitle)
                .font(.title3.bold())
                .frame(minWidth: 310)
            Button {
                selectedDayOffset += 1
            } label: {
                Label("Next date", systemImage: "chevron.right")
                    .labelStyle(.iconOnly)
            }
            .disabled(selectedDayOffset >= 7)
            Button("Today") { selectedDayOffset = 0 }
                .disabled(selectedDayOffset == 0)
            Spacer()
        }
        .focusSection()
    }

    @ViewBuilder
    private var board: some View {
        let entries = visibleGames
        let failure = selectedLeague.map { scores.fetchFailure(for: selectedDayOffset, league: $0) }
            ?? scores.liveFetchFailure

        if !entries.isEmpty {
            ScrollView {
                if let failure {
                    Label(
                        failure == .noInternet ? "Offline · showing saved scores" : "Some scores may be out of date",
                        systemImage: failure == .noInternet ? "wifi.slash" : "exclamationmark.circle"
                    )
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 18)
                }
                LazyVGrid(columns: columns, spacing: 40) {
                    ForEach(entries) { entry in
                        NavigationLink(value: entry) {
                            TVGameCard(entry: entry, onWall: wall.contains { $0.id == entry.id })
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(12)
                .focusSection()
            }
        } else if let failure {
            emptyBoard(
                failure.title,
                message: failure == .noInternet ? "Check this Apple TV’s network connection." : failure.message,
                icon: failure == .noInternet ? "wifi.slash" : "exclamationmark.circle"
            )
        } else if !hasLoadedBoard {
            ProgressView("Loading scores…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            emptyBoard(
                selectedLeague == nil ? "No games live right now" : "No games on this date",
                message: "Pick a league or another date to see the schedule.",
                icon: "sportscourt"
            )
        }
    }

    private var visibleGames: [WallGame] {
        guard let league = selectedLeague else {
            return scores.liveGames(for: [:]).map { WallGame(league: $0.league, game: $0.game) }
        }
        return scores.displayedGames(for: [], dayOffset: selectedDayOffset, league: league).map {
            WallGame(league: league, game: $0)
        }
    }

    private func emptyBoard(_ title: String, message: String, icon: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: icon).font(.largeTitle)
            Text(title).font(.title.bold())
            Text(message).foregroundStyle(.secondary)
            Button("Refresh scores") { Task { await reload() } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hasLoadedBoard: Bool {
        guard let league = selectedLeague else { return scores.hasLoadedLive }
        return scores.hasBoard(for: selectedDayOffset, league: league)
    }

    private var activeBoard: TVBoardRequest? {
        guard scenePhase == .active, !showingWall else { return nil }
        return TVBoardRequest(league: selectedLeague, dayOffset: selectedDayOffset)
    }

    private func reload() async {
        guard let request = activeBoard else { return }
        await fetch(request, force: true)
    }

    private func fetch(_ request: TVBoardRequest, force: Bool = false) async {
        if let league = request.league {
            await scores.refresh(league: league, dayOffset: request.dayOffset, force: force)
        } else {
            await scores.refreshSchedule(leagues: Set(League.allCases), offsets: [0, -1], force: force)
        }
    }

    private func refreshBoard(_ request: TVBoardRequest) async {
        while !Task.isCancelled {
            await fetch(request)
            let interval: Int
            if let league = request.league {
                interval = ScoresStore.activeRefreshIntervalSeconds(
                    for: scores.games(for: league, dayOffset: request.dayOffset),
                    dayOffset: request.dayOffset
                )
            } else {
                interval = RefreshPolicy.liveIntervalSeconds
            }
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch {
                return
            }
        }
    }

    private func toggleWall(_ entry: WallGame) {
        var result = wall
        if let index = result.firstIndex(where: { $0.id == entry.id }) {
            result.remove(at: index)
        } else {
            guard result.count < wallLimit else { return }
            result.append(entry)
        }
        if let data = try? JSONEncoder().encode(result) {
            wallData = data
        }
    }

    private var wallScreen: some View {
        VStack(alignment: .leading, spacing: 32) {
            HStack {
                Label("Game Wall", systemImage: "square.grid.2x2")
                    .font(.system(size: 52, weight: .bold))
                Spacer()
                Button("Close") { showingWall = false }
            }
            .focusSection()
            if wall.isEmpty {
                Text("Open a game and add it to the wall.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 44), count: 2), spacing: 38) {
                    ForEach(wall) { entry in
                        VStack(alignment: .leading, spacing: 14) {
                            TVGameCard(entry: resolved(entry), onWall: false)
                            if scores.fetchFailure(for: dayOffset(entry), league: entry.league) != nil {
                                Text("Scores may be out of date").foregroundStyle(.secondary)
                            }
                            Button("Remove from Wall") { toggleWall(entry) }
                                .accessibilityLabel("Remove \(entry.game.awayTeam.name) game from Wall")
                        }
                        .focusSection()
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(60)
        .task(id: WallRefreshKey(ids: wall.map(\.id), active: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            await refreshWall()
        }
    }

    private func refreshWall() async {
        while !wall.isEmpty && !Task.isCancelled {
            let byOffset = Dictionary(grouping: wall, by: dayOffset)
            for (offset, entries) in byOffset where (-7 ... 7).contains(offset) {
                guard !Task.isCancelled else { return }
                await scores.refreshSchedule(leagues: Set(entries.map(\.league)), offsets: [offset])
            }
            do {
                try await Task.sleep(for: .seconds(20))
            } catch {
                return
            }
        }
    }

    private func resolved(_ entry: WallGame) -> WallGame {
        let game = scores.games(for: entry.league, dayOffset: dayOffset(entry)).first { $0.id == entry.game.id }
        return WallGame(league: entry.league, game: game ?? entry.game)
    }

    private func dayOffset(_ entry: WallGame) -> Int {
        let calendar = Calendar.scoreboard
        let start = calendar.startOfDay(for: entry.game.startTime)
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: start).day ?? 0
    }
}

private struct TVBoardRequest: Equatable {
    let league: League?
    let dayOffset: Int
}

private struct WallRefreshKey: Equatable {
    let ids: [String]
    let active: Bool
}

private struct WallGame: Codable, Identifiable, Hashable {
    let league: League
    let game: GameSummary

    var id: String { "\(league.rawValue):\(game.id)" }
}

private struct TVGameCard: View {
    let entry: WallGame
    let onWall: Bool

    private var game: GameSummary { entry.game }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(entry.league.title)
                    .font(.headline.bold())
                Spacer()
                if onWall {
                    Image(systemName: "pin.fill").accessibilityLabel("On Game Wall")
                }
                if game.status == .live {
                    Label(game.statusText, systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("Live, \(game.statusText)")
                } else {
                    Text(game.statusText)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            team(game.awayTeam)
            team(game.homeTeam)
            Group {
                GameCardNotes(game: game, league: entry.league)
                if game.status == .live, let excitement = game.excitement, excitement.isFinite {
                    GameExcitementMeter(score: excitement)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private func team(_ team: TeamScore) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(team.rank.map { "#\($0) \(team.name)" } ?? team.name)
                    .font(.title3.bold())
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let record = team.record {
                    Text(record)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if game.status != .scheduled, entry.league != .ufc {
                Text("\(team.score)")
                    .font(.scoreboard(size: 62))
                    .foregroundStyle(BrandPalette.accent)
            } else if entry.league == .ufc, game.status == .final, team.winner == true {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(BrandPalette.win)
                    .accessibilityLabel("Winner")
            }
        }
    }
}

private struct TVGameDetails: View {
    let entry: WallGame
    let onWall: Bool
    let wallIsFull: Bool
    let toggleWall: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                TVGameCard(entry: entry, onWall: onWall)
                Button(onWall ? "Remove from Game Wall" : "Add to Game Wall", action: toggleWall)
                    .disabled(wallIsFull && !onWall)
                if wallIsFull && !onWall {
                    Text("Game Wall is full. Remove a game to make room.")
                        .foregroundStyle(.secondary)
                }
                if entry.league != .ufc, periodCount > 0 {
                    Text("Box Score").font(.title2.bold())
                    boxScore
                }
                if let details = entry.game.details {
                    field("Latest play", details.lastPlay)
                    field("Possession", details.possession)
                    field("Down & distance", details.downAndDistance)
                    field("Ball spot", details.ballSpot)
                    if details.downAndDistance == nil, details.ballSpot == nil {
                        field("Situation", details.situation)
                    }
                    field("Drive", details.drive)
                    if details.redZone == true { field("Field position", "Red zone") }
                    field("Result", details.result)
                    field("Event", details.event)
                    field("Series", details.series)
                    field("Venue", [details.venue, details.location].compactMap { $0 }.joined(separator: " · "))
                    if details.neutralSite == true { field("Site", "Neutral venue") }
                    if let rounds = details.scheduledRounds { field("Scheduled rounds", "\(rounds)") }
                    if let stats = details.teamStats, !stats.isEmpty {
                        Text("Team Stats").font(.title2.bold())
                        ForEach(stats, id: \.label) { stat in
                            let away = "\(entry.game.awayTeam.abbreviation) \(stat.away)"
                            let home = "\(entry.game.homeTeam.abbreviation) \(stat.home)"
                            field(stat.label, "\(away) · \(home)")
                        }
                    }
                    field("Broadcast", details.broadcast)
                    field("Recap", details.headline)
                    if let leaders = details.leaders, !leaders.isEmpty {
                        Text("Leaders").font(.title2.bold())
                        ForEach(leaders, id: \.self) { leader in
                            field(leader.label, "\(leader.name) · \(leader.detail)")
                        }
                    }
                }
            }
            .frame(maxWidth: 1050, alignment: .leading)
            .padding(40)
        }
        .navigationTitle(entry.league.title)
    }

    private var periodCount: Int {
        max(entry.game.awayTeam.linescores?.count ?? 0, entry.game.homeTeam.linescores?.count ?? 0)
    }

    private var boxScore: some View {
        let game = entry.game
        return ScrollView(.horizontal) {
            Grid(horizontalSpacing: 20, verticalSpacing: 8) {
                GridRow {
                    Text("Team")
                    ForEach(0 ..< periodCount, id: \.self) { Text(periodLabel($0)) }
                    Text(entry.league == .mlb ? "R" : "T")
                    if entry.league == .mlb {
                        Text("H")
                        Text("E")
                    }
                }
                .foregroundStyle(.secondary)
                ForEach([game.awayTeam, game.homeTeam]) { team in
                    GridRow {
                        Text(team.abbreviation).gridColumnAlignment(.leading)
                        ForEach(0 ..< periodCount, id: \.self) { index in
                            let scores = team.linescores ?? []
                            Text(index < scores.count ? scores[index] : "–")
                        }
                        Text(team.score, format: .number).fontWeight(.bold)
                        if entry.league == .mlb {
                            Text(team.hits.map(String.init) ?? "–")
                            Text(team.errors.map(String.init) ?? "–")
                        }
                    }
                }
            }
            .font(.callout.monospacedDigit())
        }
    }

    private func periodLabel(_ index: Int) -> String {
        let regulation = entry.league == .cbb ? 2 : 4
        guard entry.league != .mlb, index >= regulation else { return "\(index + 1)" }
        return index == regulation ? "OT" : "\(index - regulation + 1)OT"
    }

    @ViewBuilder
    private func field(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(.secondary)
                Text(value).font(.title3)
            }
        }
    }
}
