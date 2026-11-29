import Foundation
import OSLog

@MainActor
final class ScoresStore: ObservableObject {
    struct ScoreboardKey: Hashable {
        let league: League
        let dayOffset: Int
    }

    struct LiveGame: Identifiable {
        let league: League
        let game: GameSummary

        var id: String { "\(league.rawValue):\(game.id)" }
    }

    struct PinnedGame: Codable, Identifiable {
        let league: League
        let game: GameSummary

        var id: String { "\(league.rawValue):\(game.id)" }
    }

    @Published private(set) var pinnedGames: [PinnedGame] = []
    private static let pinsKey = "scores.pinnedGames.v1"

    private static let defaultSelectedDayOffset = 0
    private static let defaultPreviousDayOffset = -1
    private static let defaultFutureDayOffsets = Array(1 ... 7)

    @Published var selectedLeague: League {
        didSet {
            guard oldValue != selectedLeague, !applyingCloudLeague else { return }

            userDefaults.set(selectedLeague.rawValue, forKey: Self.selectedLeagueKey)
            onCloudLeagueChange?(selectedLeague)
            resetDiscoveredDayOffsets()
            restoreDiscoveredOffsets(for: selectedLeague)
            suppressSelectedDayRefresh = true
            selectedDayOffset = Self.defaultSelectedDayOffset
            suppressSelectedDayRefresh = false

            Task {
                await refreshVisibleRange(showSpinnerForSelectedDay: true)
                restartActiveRefreshLoopAfterSelectionChange()
            }
        }
    }

    @Published var selectedDayOffset = defaultSelectedDayOffset {
        didSet {
            guard oldValue != selectedDayOffset else { return }
            guard !suppressSelectedDayRefresh else { return }

            let selectedLeague = selectedLeague
            let selectedDayOffset = selectedDayOffset
            let needsSpinner = games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty

            Task {
                await refresh(league: selectedLeague, dayOffset: selectedDayOffset, showSpinner: needsSpinner)
                await resolveSelectedEmptyAdjacentDay(league: selectedLeague, dayOffset: selectedDayOffset)
                restartActiveRefreshLoopAfterSelectionChange()
            }
        }
    }
    @Published private(set) var showsLive: Bool
    @Published private(set) var favoriteScheduleLeagues: Set<League>?
    private let showsLeagueSchedule: Bool
    @Published private(set) var boards: [ScoreboardKey: ScoreboardResponse] = [:]
    @Published private(set) var isLoading = false
    @Published private var failures: [ScoreboardKey: ScoreFetchFailure] = [:]

    private let service: ScoresFetching
    private let userDefaults: UserDefaults
    var onCloudPinChange: ((GameSummary, League, Bool) -> Void)?
    var onCloudLeagueChange: ((League) -> Void)?
    private var applyingCloudLeague = false
    private let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "scores")
    private var refreshTask: Task<Void, Never>?
    @Published private var inFlightRefreshes: [ScoreboardKey: Date] = [:]
    private var boardTasks: [ScoreboardKey: Task<Void, Never>] = [:]
    private var scoreboardDay = Calendar.scoreboard.startOfDay(for: Date())
    private var isActive = false
    private var fetchedAt: [ScoreboardKey: Date] = [:]
    private var suppressSelectedDayRefresh = false
    private var discoveredPreviousDayOffset: Int?
    private var discoveredFutureDayOffset: Int?
    private var didSearchExtendedPreviousDays = false
    private var didSearchExtendedFutureDays = false
    private var didFetchDefaultScoreboard = false

    private static let selectedLeagueKey = "scores.selectedLeague"
    static let boardCacheKey = "scores.boardCache.v1"

    struct CachedScoreboard: Codable {
        let response: ScoreboardResponse
        let dayOffset: Int
        let cachedAt: Date
    }

    init(
        service: ScoresFetching,
        userDefaults: UserDefaults = .standard,
        showsLive: Bool = false,
        showsLeagueSchedule: Bool = false
    ) {
        self.service = service
        self.userDefaults = userDefaults
        self.showsLive = showsLive
        self.showsLeagueSchedule = showsLeagueSchedule
        selectedLeague = Self.loadSelectedLeague(userDefaults: userDefaults)
        if let data = userDefaults.data(forKey: Self.pinsKey),
           let pins = try? JSONDecoder().decode([PinnedGame].self, from: data) {
            pinnedGames = pins
        }
        hydrateFromCache()
    }

    static func loadCachedBoards(
        from userDefaults: UserDefaults,
        now: Date = Date()
    ) -> [ScoreboardKey: CachedScoreboard] {
        guard let data = userDefaults.data(forKey: boardCacheKey),
              let cached = try? JSONDecoder.scoresAPI.decode([String: CachedScoreboard].self, from: data) else {
            return [:]
        }

        var boards: [ScoreboardKey: CachedScoreboard] = [:]

        for entry in cached.values {
            let calendar = Calendar.scoreboard
            let cacheDay = calendar.startOfDay(for: entry.cachedAt)
            let today = calendar.startOfDay(for: now)
            let daysElapsed = calendar.dateComponents([.day], from: cacheDay, to: today).day ?? 0
            guard daysElapsed >= 0, daysElapsed <= 1 else { continue }
            let offset = entry.dayOffset - daysElapsed
            if daysElapsed > 0, offset < Self.defaultPreviousDayOffset || entry.response.games.isEmpty {
                continue
            }

            let key = ScoreboardKey(league: entry.response.league, dayOffset: offset)
            if let previous = boards[key], previous.cachedAt >= entry.cachedAt { continue }
            boards[key] = CachedScoreboard(response: entry.response, dayOffset: offset, cachedAt: entry.cachedAt)
        }

        return boards
    }

    // Shows last-known scores at launch even if stale; seeding fetchedAt lets
    // refresh()'s RefreshPolicy TTL refetch exactly the stale ones.
    private func hydrateFromCache(now: Date = Date()) {
        let hydrated = Self.loadCachedBoards(from: userDefaults, now: now)
        guard !hydrated.isEmpty else { return }

        boards = hydrated.mapValues(\.response)
        fetchedAt = hydrated.mapValues(\.cachedAt)
        restoreDiscoveredOffsets(for: selectedLeague)
    }

    private func restoreDiscoveredOffsets(for league: League) {
        let leagueOffsets = boards.keys.filter { $0.league == league }.map(\.dayOffset)
        discoveredPreviousDayOffset = leagueOffsets.filter { $0 < Self.defaultPreviousDayOffset }.max()
        discoveredFutureDayOffset = leagueOffsets.filter { $0 > 0 && !isDefaultFutureDayOffset($0) }.min()
    }

    // Written once when leaving the foreground: re-encoding the whole cache per fetch
    // blocked the main thread for every response.
    private func persistCache() {
        var cached: [String: CachedScoreboard] = [:]

        for (key, response) in boards {
            guard let cachedAt = fetchedAt[key] else { continue }
            let calendar = Calendar.scoreboard
            let daysElapsed = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: cachedAt), to: scoreboardDay
            ).day ?? 0
            cached["\(key.league.rawValue):\(key.dayOffset)"] = CachedScoreboard(
                response: response,
                dayOffset: key.dayOffset + daysElapsed,
                cachedAt: cachedAt
            )
        }

        if let data = try? JSONEncoder.scoresAPI.encode(cached) {
            userDefaults.set(data, forKey: Self.boardCacheKey)
        }
    }

    deinit {
        refreshTask?.cancel()
    }

    func setActive(_ isActive: Bool) {
        rollOverScoreboardDayIfNeeded()
        if self.isActive && isActive { return }
        self.isActive = isActive

        guard isActive else {
            refreshTask?.cancel()
            refreshTask = nil
            persistCache()
            return
        }

        startActiveRefreshLoop(refreshImmediately: true)
    }

    private func restartActiveRefreshLoopAfterSelectionChange() {
        guard isActive else { return }

        startActiveRefreshLoop(refreshImmediately: false)
    }

    private func startActiveRefreshLoop(refreshImmediately: Bool) {
        refreshTask?.cancel()

        // Scene activation owns startup. Reuse a fresh or in-progress selected board.
        let overview = showsLive || favoriteScheduleLeagues != nil
        let shouldRefreshInitially = refreshImmediately
            && (overview || showsLeagueSchedule || !hasFreshSelectedDayFetch())

        refreshTask = Task { [weak self] in
            var shouldRefresh = shouldRefreshInitially
            var isFirstPass = true

            while !Task.isCancelled {
                if shouldRefresh {
                    if isFirstPass {
                        await self?.refreshVisibleRange(showSpinnerForSelectedDay: true)
                    } else {
                        await self?.refreshCurrentLeague()
                    }
                }

                isFirstPass = false
                let intervalSeconds = await self?.activeRefreshIntervalSeconds() ?? RefreshPolicy.quietIntervalSeconds

                do {
                    try await Task.sleep(for: .seconds(intervalSeconds))
                } catch {
                    break
                }

                shouldRefresh = true
            }
        }
    }

    enum Filter: Hashable {
        case live
        case favorites
        case league(League)

        static let ordered: [Filter] = [.live, .favorites] + League.allCases.map(Self.league)

        // Give the native pager real content to reveal on either side, without constructing every list.
        func isNear(_ selected: Filter) -> Bool {
            guard let index = Self.ordered.firstIndex(of: self),
                  let selectedIndex = Self.ordered.firstIndex(of: selected) else { return false }
            return abs(index - selectedIndex) <= 1
        }
    }

    var currentFilter: Filter {
        if showsLive { return .live }
        if favoriteScheduleLeagues != nil { return .favorites }
        return .league(selectedLeague)
    }

    func selectFilter(_ filter: Filter, favoriteLeagues: Set<League>) {
        guard filter != currentFilter else { return }

        switch filter {
        case .live:
            showLive()
        case .favorites:
            showFavorites(leagues: favoriteLeagues)
        case .league(let league):
            show(league)
        }
    }

    func showLive() {
        favoriteScheduleLeagues = nil
        showsLive = true

        Task {
            await refreshLive()
            restartActiveRefreshLoopAfterSelectionChange()
        }
    }

    func showFavorites(leagues: Set<League>) {
        guard favoriteScheduleLeagues != leagues else { return }
        favoriteScheduleLeagues = leagues
        showsLive = false
        if isActive {
            startActiveRefreshLoop(refreshImmediately: true)
        }
    }

    func show(_ league: League) {
        let wasOverview = showsLive || favoriteScheduleLeagues != nil
        favoriteScheduleLeagues = nil
        showsLive = false
        if wasOverview {
            suppressSelectedDayRefresh = true
            selectedDayOffset = Self.defaultSelectedDayOffset
            suppressSelectedDayRefresh = false
        }

        // A new league refreshes through selectedLeague.didSet.
        guard league == selectedLeague else {
            selectedLeague = league
            return
        }

        Task {
            await refreshVisibleRange(showSpinnerForSelectedDay: true)
            restartActiveRefreshLoopAfterSelectionChange()
        }
    }

    func isPinned(_ game: GameSummary, league: League) -> Bool {
        pinnedGames.contains { $0.league == league && $0.game.id == game.id }
    }

    func togglePin(_ game: GameSummary, league: League) {
        if let index = pinnedGames.firstIndex(where: { $0.league == league && $0.game.id == game.id }) {
            pinnedGames.remove(at: index)
            onCloudPinChange?(game, league, false)
        } else {
            let key = ScoreboardKey(league: league, dayOffset: dayOffset(for: game.startTime))
            let latest = boards[key]?.games.first { $0.id == game.id } ?? game
            pinnedGames.insert(PinnedGame(league: league, game: latest), at: 0)
            onCloudPinChange?(latest, league, true)
        }
        persistPins()
    }

    func applyCloudPins(_ incoming: [PinnedGame]) {
        // Do not replace a device's home-screen snapshot with older cloud scores.
        let local = Dictionary(pinnedGames.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pins = incoming.map { local[$0.id] ?? $0 }
        if pins.map(\.id) != pinnedGames.map(\.id) {
            pinnedGames = pins
            persistPins()
        }
    }

    func applyCloudLeague(_ league: League?) {
        if let league {
            userDefaults.set(league.rawValue, forKey: Self.selectedLeagueKey)
        } else {
            userDefaults.removeObject(forKey: Self.selectedLeagueKey)
        }

        // Don't pull a user away from the scoreboard they're already browsing.
        if case .league = currentFilter { return }
        applyingCloudLeague = true
        selectedLeague = league ?? .nfl
        applyingCloudLeague = false
    }

    private func persistPins() {
        if let data = try? JSONEncoder().encode(pinnedGames) {
            userDefaults.set(data, forKey: Self.pinsKey)
        }
    }

    private func updatePins(from board: ScoreboardResponse, league: League) {
        guard !pinnedGames.isEmpty, board.league == league else { return }
        var updated = pinnedGames
        for index in updated.indices where updated[index].league == league {
            let previous = updated[index].game
            guard let game = board.games.first(where: { $0.id == previous.id }), game != previous else { continue }
            // The same game can land in two boards during the midnight crossover.
            // Do not let a delayed scheduled/live response undo its completed state.
            guard !(previous.status == .final && game.status != .final),
                  !(previous.status == .live && game.status == .scheduled) else { continue }
            updated[index] = PinnedGame(league: league, game: game)
        }
        if updated.map(\.game) != pinnedGames.map(\.game) {
            pinnedGames = updated
            persistPins()
        }
    }

    private var pinnedRefreshKeys: Set<ScoreboardKey> {
        Set(pinnedGames.compactMap { pin in
            let offset = dayOffset(for: pin.game.startTime)
            guard pin.game.status != .final, (-1 ... 14).contains(offset) else { return nil }
            return ScoreboardKey(league: pin.league, dayOffset: offset)
        })
    }

    var pinnedFetchFailure: ScoreFetchFailure? {
        let keys = pinnedRefreshKeys
        let relevant = failures.filter { keys.contains($0.key) }
        return relevant.values.first { $0 == .noInternet } ?? relevant.values.first
    }

    // Favorites is the home for every pin. Live and league boards show only relevant pins.
    func pinnedGames(for filter: Filter, dayOffset offset: Int? = nil) -> [PinnedGame] {
        pinnedGames.filter { pin in
            switch filter {
            case .live:
                return pin.game.status == .live
            case .favorites:
                return true
            case .league(let league):
                return pin.league == league && (offset == nil || offset == dayOffset(for: pin.game.startTime))
            }
        }
    }

    func refreshFavorites(
        leagues: Set<League>, offsets: [Int] = ScoresStore.scheduleOffsets, force: Bool = false
    ) async {
        async let favorites: Void = refreshSchedule(leagues: leagues, offsets: offsets, force: force)
        async let pins: Void = refreshPinnedGames(force: force)
        _ = await (favorites, pins)
    }

    func refreshPinnedGames(force: Bool = false) async {
        rollOverScoreboardDayIfNeeded()
        for key in pinnedRefreshKeys {
            guard !Task.isCancelled else { return }
            await refresh(league: key.league, dayOffset: key.dayOffset, force: force)
        }
    }

    func refreshCurrentLeague() async {
        rollOverScoreboardDayIfNeeded()
        if showsLive {
            return await refreshLive()
        }

        if let leagues = favoriteScheduleLeagues {
            return await refreshFavorites(leagues: leagues, offsets: [0, -1])
        }
        if showsLeagueSchedule {
            return await refreshSchedule(leagues: [selectedLeague], offsets: [0, -1])
        }

        let needsSpinner = games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty
        await refresh(league: selectedLeague, dayOffset: selectedDayOffset, showSpinner: needsSpinner, force: true)
    }

    func refreshVisibleRange(showSpinnerForSelectedDay: Bool = false) async {
        rollOverScoreboardDayIfNeeded()
        if showsLive {
            return await refreshLive()
        }

        if let leagues = favoriteScheduleLeagues {
            return await refreshFavorites(leagues: leagues)
        }
        if showsLeagueSchedule {
            return await refreshSchedule(leagues: [selectedLeague])
        }

        let selectedLeague = selectedLeague
        let selectedDayOffset = selectedDayOffset

        // ponytail: staged fetch — selected day first (broad ESPN default only covers the
        // current week, so the -1...7 window is still needed to find the first available
        // day, but only when today is empty). Neighbors otherwise load on demand via
        // selectedDayOffset.didSet. Unforced: boards the Live screen just loaded are reused.
        await refresh(league: selectedLeague, dayOffset: selectedDayOffset, showSpinner: showSpinnerForSelectedDay)

        guard selectedLeague == self.selectedLeague, selectedDayOffset == self.selectedDayOffset else { return }

        if keepsFootballDatesVisible, selectedDayOffset == Self.defaultSelectedDayOffset {
            await refresh(league: selectedLeague, dayOffset: Self.defaultPreviousDayOffset)
            return
        }

        if selectedDayOffset == Self.defaultSelectedDayOffset,
           hasBoard(for: selectedDayOffset), fetchFailure(for: selectedDayOffset) == nil,
           games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty {
            await refreshFirstAvailableSearchWindow(league: selectedLeague)

            guard selectedLeague == self.selectedLeague, selectedDayOffset == self.selectedDayOffset else { return }
        }

        if hasBoard(for: selectedDayOffset), fetchFailure(for: selectedDayOffset) == nil {
            await selectFirstAvailableDayIfNeeded()
        }
    }

    nonisolated static let scheduleOffsets = Array(0 ... 7) + [-1]

    struct ScheduleSection: Identifiable {
        let offset: Int
        let games: [LiveGame]

        var id: Int { offset }
    }

    func refreshSchedule(
        leagues: Set<League>,
        offsets: [Int] = ScoresStore.scheduleOffsets,
        force: Bool = false
    ) async {
        rollOverScoreboardDayIfNeeded()
        // Stage requests by date so today's games land first and fan-out stays bounded.
        for offset in offsets {
            guard !Task.isCancelled else { return }
            await withTaskGroup(of: Void.self) { group in
                for league in leagues {
                    group.addTask { [weak self] in
                        await self?.refresh(league: league, dayOffset: offset, force: force)
                    }
                }
            }
        }
    }

    func scheduleSections(leagues: Set<League>, favorites: [League: Set<String>]? = nil) -> [ScheduleSection] {
        var seen = Set<String>()
        return Self.scheduleOffsets.compactMap { offset in
            var rows: [LiveGame] = []
            for league in League.allCases where leagues.contains(league) {
                for game in games(for: league, dayOffset: offset) {
                    if let favorites {
                        let teams = favorites[league, default: []]
                        guard teams.contains(game.awayTeam.id) || teams.contains(game.homeTeam.id) else { continue }
                    }
                    let row = LiveGame(league: league, game: game)
                    if seen.insert(row.id).inserted { rows.append(row) }
                }
            }
            rows.sort { $0.game.startTime == $1.game.startTime ? $0.id < $1.id : $0.game.startTime < $1.game.startTime }
            return rows.isEmpty ? nil : ScheduleSection(offset: offset, games: rows)
        }
    }

    func scheduleFetchFailure(leagues: Set<League>) -> ScoreFetchFailure? {
        let relevant = failures.filter {
            leagues.contains($0.key.league) && Self.scheduleOffsets.contains($0.key.dayOffset)
        }
        return relevant.values.first { $0 == .noInternet } ?? relevant.values.first
    }

    func hasLoadedSchedule(leagues: Set<League>) -> Bool {
        leagues.allSatisfy { league in
            Self.scheduleOffsets.allSatisfy { boards[ScoreboardKey(league: league, dayOffset: $0)] != nil }
        }
    }

    private func refreshFirstAvailableSearchWindow(league: League) async {
        let dayOffsets = [Self.defaultPreviousDayOffset] + Self.defaultFutureDayOffsets

        await withTaskGroup(of: Void.self) { group in
            for dayOffset in dayOffsets {
                group.addTask { [weak self] in
                    await self?.refresh(league: league, dayOffset: dayOffset)
                }
            }
        }
    }

    // Yesterday catches games still live past midnight Eastern. Unforced, so each
    // board's RefreshPolicy TTL keeps leagues without live games off the network.
    private func refreshLive() async {
        await withTaskGroup(of: Void.self) { group in
            for league in League.allCases {
                for dayOffset in [Self.defaultPreviousDayOffset, Self.defaultSelectedDayOffset] {
                    group.addTask { [weak self] in
                        await self?.refresh(league: league, dayOffset: dayOffset)
                    }
                }
            }
        }
    }

    private func hasFreshSelectedDayFetch() -> Bool {
        let key = ScoreboardKey(league: selectedLeague, dayOffset: selectedDayOffset)
        if inFlightRefreshes[key] != nil {
            return true
        }
        guard let loadedAt = fetchedAt[key] else { return false }
        return Date().timeIntervalSince(loadedAt) < TimeInterval(activeRefreshIntervalSeconds())
    }

    func refresh(league: League, dayOffset: Int, showSpinner: Bool = false, force: Bool = false) async {
        rollOverScoreboardDayIfNeeded()
        let key = ScoreboardKey(league: league, dayOffset: dayOffset)
        if let existing = boardTasks[key] {
            // Live and a league page can need the same response. Wait rather than
            // treating an in-flight board as empty or starting another request.
            await existing.value
            return
        }

        guard shouldFetch(key, force: force) else { return }
        let requestDay = scoreboardDay
        inFlightRefreshes[key] = requestDay
        // The network request survives cancellation of its original UI caller.
        let task = Task { [weak self] in
            guard let self else { return }
            await self.fetchBoard(key, requestDay: requestDay, showSpinner: showSpinner)
        }
        boardTasks[key] = task
        await task.value
    }

    private func fetchBoard(_ key: ScoreboardKey, requestDay: Date, showSpinner: Bool) async {
        defer { finishRefresh(key, requestDay: requestDay, showSpinner: showSpinner) }
        let (league, dayOffset) = (key.league, key.dayOffset)

        if showSpinner {
            isLoading = true
        }

        do {
            let scoreboard = try await service.fetchScores(for: league, dayOffset: dayOffset)
            guard isCurrentScoreboardDay(requestDay) else { return }
            boards[key] = scoreboard
            updatePins(from: scoreboard, league: league)
            fetchedAt[key] = Date()
            failures.removeValue(forKey: key)
        } catch {
            guard isCurrentScoreboardDay(requestDay) else { return }
            if !Self.isCancellation(error) {
                logger.error("Scores refresh failed: \(String(describing: error), privacy: .public)")
                failures[key] = ScoreFetchFailure(error)
            }
        }
    }

    private func shouldFetch(_ key: ScoreboardKey, force: Bool) -> Bool {
        guard !force, let loadedAt = fetchedAt[key] else { return true }
        let ttl = TimeInterval(RefreshPolicy.interval(
            for: games(for: key.league, dayOffset: key.dayOffset),
            dayOffset: key.dayOffset
        ))
        return Date().timeIntervalSince(loadedAt) >= ttl
    }

    private func finishRefresh(_ key: ScoreboardKey, requestDay: Date, showSpinner: Bool) {
        guard inFlightRefreshes[key] == requestDay else { return }
        inFlightRefreshes.removeValue(forKey: key)
        boardTasks.removeValue(forKey: key)
        if showSpinner { isLoading = false }
    }

    private func isCurrentScoreboardDay(_ day: Date) -> Bool {
        day == Calendar.scoreboard.startOfDay(for: Date())
    }

    private func rollOverScoreboardDayIfNeeded(now: Date = Date()) {
        let currentDay = Calendar.scoreboard.startOfDay(for: now)
        guard currentDay != scoreboardDay else { return }

        persistCache()
        scoreboardDay = currentDay
        boardTasks.values.forEach { $0.cancel() }
        boardTasks.removeAll()
        inFlightRefreshes.removeAll()
        isLoading = false
        failures.removeAll()
        resetDiscoveredDayOffsets()
        boards.removeAll()
        fetchedAt.removeAll()
        hydrateFromCache(now: now)
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }

        if let urlError = error as? URLError {
            return urlError.code == .cancelled
        }

        if case ScoresServiceError.connectivity(let urlError) = error {
            return urlError.code == .cancelled
        }

        return false
    }

    func fetchFailure(for dayOffset: Int, league: League? = nil) -> ScoreFetchFailure? {
        failures[ScoreboardKey(league: league ?? selectedLeague, dayOffset: dayOffset)]
    }

    func hasBoard(for dayOffset: Int, league: League? = nil) -> Bool {
        boards[ScoreboardKey(league: league ?? selectedLeague, dayOffset: dayOffset)] != nil
    }

    var liveFetchFailure: ScoreFetchFailure? {
        let liveFailures = failures.filter { $0.key.dayOffset == 0 || $0.key.dayOffset == -1 }
        return liveFailures.values.first { $0 == .noInternet } ?? liveFailures.values.first
    }

    func isFetchingSelectedDay(_ dayOffset: Int) -> Bool {
        dayOffset == selectedDayOffset && inFlightRefreshes[ScoreboardKey(
            league: selectedLeague, dayOffset: dayOffset
        )] != nil
    }

    func games(for league: League, dayOffset: Int) -> [GameSummary] {
        let key = ScoreboardKey(league: league, dayOffset: dayOffset)
        return (boards[key]?.games ?? []).sorted(by: { $0.startTime < $1.startTime })
    }

    func activeRefreshIntervalSeconds(referenceDate: Date = Date()) -> Int {
        if showsLive {
            return RefreshPolicy.liveIntervalSeconds
        }
        if let leagues = favoriteScheduleLeagues {
            let intervals = leagues.map {
                Self.activeRefreshIntervalSeconds(for: games(for: $0, dayOffset: 0), dayOffset: 0,
                                                  referenceDate: referenceDate)
            }
            let keys = pinnedRefreshKeys
            let pinIntervals = pinnedGames.compactMap { pin -> Int? in
                let offset = dayOffset(for: pin.game.startTime)
                guard keys.contains(ScoreboardKey(league: pin.league, dayOffset: offset)) else { return nil }
                return Self.activeRefreshIntervalSeconds(
                    for: [pin.game], dayOffset: offset, referenceDate: referenceDate
                )
            }
            return (intervals + pinIntervals).min() ?? RefreshPolicy.quietIntervalSeconds
        }

        return Self.activeRefreshIntervalSeconds(
            for: games(for: selectedLeague, dayOffset: selectedDayOffset),
            dayOffset: selectedDayOffset,
            referenceDate: referenceDate
        )
    }

    static func activeRefreshIntervalSeconds(
        for games: [GameSummary],
        dayOffset: Int,
        referenceDate: Date = Date()
    ) -> Int {
        RefreshPolicy.interval(for: games, dayOffset: dayOffset, referenceDate: referenceDate)
    }

    func displayedGames(for favorites: Set<String>, dayOffset: Int, league: League? = nil) -> [GameSummary] {
        let currentGames = games(for: league ?? selectedLeague, dayOffset: dayOffset)
        let isFavorite = { (game: GameSummary) in
            favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id)
        }
        let otherGames = currentGames.filter { !isFavorite($0) }
        let liveGames = otherGames.filter { $0.status == .live }.sorted(by: Self.isMoreExciting)

        // Favorites, then live (most exciting first), then everything else in start-time order.
        return currentGames.filter(isFavorite) + liveGames + otherGames.filter { $0.status != .live }
    }

    static func isMoreExciting(_ game: GameSummary, than other: GameSummary) -> Bool {
        let (excitement, otherExcitement) = (game.excitement ?? -1, other.excitement ?? -1)
        return excitement != otherExcitement ? excitement > otherExcitement : game.startTime < other.startTime
    }

    var hasLoadedLive: Bool {
        League.allCases.allSatisfy { league in
            [Self.defaultSelectedDayOffset, Self.defaultPreviousDayOffset].allSatisfy { offset in
                boards[ScoreboardKey(league: league, dayOffset: offset)] != nil
            }
        }
    }

    func activityCandidates(favorites: [League: Set<String>], pinnedIDs: Set<String>) -> [LiveGame] {
        let matching = liveGames(for: favorites).filter { entry in
            let followed = favorites[entry.league, default: []]
            return pinnedIDs.contains(entry.id) || followed.contains(entry.game.awayTeam.id)
                || followed.contains(entry.game.homeTeam.id)
        }
        return matching.filter { pinnedIDs.contains($0.id) } + matching.filter { !pinnedIDs.contains($0.id) }
    }

    func liveGames(for favorites: [League: Set<String>]) -> [LiveGame] {
        var seenIDs: Set<String> = []
        var liveGames: [LiveGame] = []
        for league in League.allCases {
            for dayOffset in [Self.defaultPreviousDayOffset, Self.defaultSelectedDayOffset] {
                for game in games(for: league, dayOffset: dayOffset) where game.status == .live {
                    let liveGame = LiveGame(league: league, game: game)
                    if seenIDs.insert(liveGame.id).inserted {
                        liveGames.append(liveGame)
                    }
                }
            }
        }
        liveGames.sort { Self.isMoreExciting($0.game, than: $1.game) }

        let isFavorite = { (liveGame: LiveGame) in
            let favorites = favorites[liveGame.league] ?? []
            return favorites.contains(liveGame.game.homeTeam.id) || favorites.contains(liveGame.game.awayTeam.id)
        }

        return liveGames.filter(isFavorite) + liveGames.filter { !isFavorite($0) }
    }

    func title(for dayOffset: Int) -> String {
        switch dayOffset {
        case -1:
            return "Yesterday"
        case 0:
            return "Today"
        case 1:
            return "Tomorrow"
        default:
            return isDefaultFutureDayOffset(dayOffset) ? dayLabel(for: dayOffset) : dateLabel(for: dayOffset)
        }
    }

    func emptyMessage(for dayOffset: Int) -> String {
        let dayDescription: String
        switch dayOffset {
        case -1:
            dayDescription = "yesterday"
        case 0:
            dayDescription = "today"
        case 1:
            dayDescription = "tomorrow"
        default:
            dayDescription = isDefaultFutureDayOffset(dayOffset)
                ? dayLabel(for: dayOffset)
                : "on \(dateLabel(for: dayOffset))"
        }

        return "No games \(dayDescription)"
    }

    var availableDayOffsets: [Int] {
        var offsets = [previousDayOffsetForDisplay]

        if shouldDisplayToday {
            offsets.append(Self.defaultSelectedDayOffset)
        }

        offsets.append(contentsOf: futureDayOffsetsForDisplay)
        let pinOffsets = pinnedGames(for: .league(selectedLeague)).map { dayOffset(for: $0.game.startTime) }
        offsets.append(contentsOf: pinOffsets.filter { Self.scheduleOffsets.contains($0) })

        if !offsets.contains(selectedDayOffset) {
            offsets.append(selectedDayOffset)
        }

        return Set(offsets).sorted()
    }

    private var keepsFootballDatesVisible: Bool {
        selectedLeague == .nfl || selectedLeague == .cfb
    }

    private var shouldDisplayToday: Bool {
        if keepsFootballDatesVisible { return true }

        let todayKey = ScoreboardKey(league: selectedLeague, dayOffset: Self.defaultSelectedDayOffset)

        guard boards[todayKey] != nil else { return true }
        guard games(for: selectedLeague, dayOffset: Self.defaultSelectedDayOffset).isEmpty else { return true }

        let nonTodayOffsets = [previousDayOffsetForDisplay] + futureDayOffsetsForDisplay
        return !nonTodayOffsets.contains {
            !games(for: selectedLeague, dayOffset: $0).isEmpty
        }
    }

    private var previousDayOffsetForDisplay: Int {
        if keepsFootballDatesVisible { return Self.defaultPreviousDayOffset }

        guard games(for: selectedLeague, dayOffset: Self.defaultPreviousDayOffset).isEmpty,
              let discoveredPreviousDayOffset else {
            return Self.defaultPreviousDayOffset
        }

        return discoveredPreviousDayOffset
    }

    private var futureDayOffsetsForDisplay: [Int] {
        let dayOffsetsWithGames = Self.defaultFutureDayOffsets.filter {
            !games(for: selectedLeague, dayOffset: $0).isEmpty
        }

        if !dayOffsetsWithGames.isEmpty {
            return dayOffsetsWithGames
        }

        if let discoveredFutureDayOffset {
            return [discoveredFutureDayOffset]
        }

        if didSearchExtendedFutureDays || didLoadDefaultFutureRange {
            return []
        }

        return Self.defaultFutureDayOffsets
    }

    private var didLoadDefaultFutureRange: Bool {
        Self.defaultFutureDayOffsets.allSatisfy {
            boards[ScoreboardKey(league: selectedLeague, dayOffset: $0)] != nil
        }
    }

    private func selectFirstAvailableDayIfNeeded() async {
        guard selectedDayOffset == Self.defaultSelectedDayOffset,
              games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty else {
            return
        }

        if Self.defaultFutureDayOffsets.allSatisfy({ games(for: selectedLeague, dayOffset: $0).isEmpty }) {
            await discoverFutureDayIfNeeded(for: selectedLeague)
        }

        let firstAvailableDayOffset = (Self.defaultFutureDayOffsets
            + [discoveredFutureDayOffset, discoveredPreviousDayOffset, Self.defaultPreviousDayOffset].compactMap { $0 })
            .first { !games(for: selectedLeague, dayOffset: $0).isEmpty }

        guard let firstAvailableDayOffset else { return }

        selectedDayOffset = firstAvailableDayOffset
    }

    private func dayLabel(for dayOffset: Int) -> String {
        Calendar.scoreboard.scoreboardWeekdayString(forOffset: dayOffset)
    }

    private func dateLabel(for dayOffset: Int) -> String {
        Calendar.scoreboard.scoreboardShortDateString(forOffset: dayOffset)
    }

    private func isDefaultFutureDayOffset(_ dayOffset: Int) -> Bool {
        Self.defaultFutureDayOffsets.contains(dayOffset)
    }

    private func resolveSelectedEmptyAdjacentDay(league: League, dayOffset: Int) async {
        guard league == selectedLeague,
              dayOffset == selectedDayOffset,
              hasBoard(for: dayOffset),
              fetchFailure(for: dayOffset) == nil,
              games(for: league, dayOffset: dayOffset).isEmpty else {
            return
        }

        if dayOffset == Self.defaultPreviousDayOffset {
            guard !keepsFootballDatesVisible else { return }
            await discoverPreviousDayIfNeeded(for: league)

            if let discoveredPreviousDayOffset,
               selectedDayOffset == dayOffset,
               games(for: league, dayOffset: Self.defaultPreviousDayOffset).isEmpty {
                selectedDayOffset = discoveredPreviousDayOffset
            }
        } else if Self.defaultFutureDayOffsets.contains(dayOffset) {
            await discoverFutureDayIfNeeded(for: league)

            if let discoveredFutureDayOffset,
               selectedDayOffset == dayOffset,
               Self.defaultFutureDayOffsets.allSatisfy({ games(for: league, dayOffset: $0).isEmpty }) {
                selectedDayOffset = discoveredFutureDayOffset
            }
        }
    }

    private func discoverPreviousDayIfNeeded(for league: League) async {
        guard league == selectedLeague,
              discoveredPreviousDayOffset == nil,
              games(for: league, dayOffset: Self.defaultPreviousDayOffset).isEmpty,
              !didSearchExtendedPreviousDays else {
            return
        }

        didSearchExtendedPreviousDays = true

        await refreshDefaultScoreboardIfNeeded(for: league)
    }

    private func discoverFutureDayIfNeeded(for league: League) async {
        guard league == selectedLeague,
              discoveredFutureDayOffset == nil,
              Self.defaultFutureDayOffsets.allSatisfy({ games(for: league, dayOffset: $0).isEmpty }),
              !didSearchExtendedFutureDays else {
            return
        }

        didSearchExtendedFutureDays = true

        await refreshDefaultScoreboardIfNeeded(for: league)
    }

    private func refreshDefaultScoreboardIfNeeded(for league: League) async {
        guard league == selectedLeague,
              !didFetchDefaultScoreboard else {
            return
        }

        didFetchDefaultScoreboard = true
        let requestDay = scoreboardDay

        do {
            let scoreboard = try await service.fetchScores(for: league)
            guard league == selectedLeague, isCurrentScoreboardDay(requestDay) else { return }

            cache(scoreboard: scoreboard, for: league)
        } catch {
            guard league == selectedLeague, isCurrentScoreboardDay(requestDay) else { return }

            if !Self.isCancellation(error) {
                logger.error("Default scoreboard discovery failed: \(String(describing: error), privacy: .public)")
            }
            didFetchDefaultScoreboard = false
            didSearchExtendedPreviousDays = false
            didSearchExtendedFutureDays = false
        }
    }

    private func cache(scoreboard: ScoreboardResponse, for league: League) {
        updatePins(from: scoreboard, league: league)
        let gamesByDayOffset = Dictionary(grouping: scoreboard.games) { game in
            dayOffset(for: game.startTime)
        }

        for (dayOffset, games) in gamesByDayOffset {
            let dayBoard = ScoreboardResponse(
                league: league,
                updatedAt: scoreboard.updatedAt,
                games: games
            )
            boards[ScoreboardKey(league: league, dayOffset: dayOffset)] = dayBoard
            fetchedAt[ScoreboardKey(league: league, dayOffset: dayOffset)] = Date()
        }

        discoveredPreviousDayOffset = gamesByDayOffset.keys
            .filter { $0 < Self.defaultSelectedDayOffset }
            .max()

        discoveredFutureDayOffset = gamesByDayOffset.keys
            .filter { $0 > Self.defaultSelectedDayOffset }
            .min()
    }

    private func dayOffset(for date: Date) -> Int {
        let calendar = Calendar.scoreboard
        let today = calendar.startOfDay(for: Date())
        let gameDay = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: today, to: gameDay).day ?? Self.defaultSelectedDayOffset
    }

    private func resetDiscoveredDayOffsets() {
        discoveredPreviousDayOffset = nil
        discoveredFutureDayOffset = nil
        didSearchExtendedPreviousDays = false
        didSearchExtendedFutureDays = false
        didFetchDefaultScoreboard = false
    }

    private static func loadSelectedLeague(userDefaults: UserDefaults) -> League {
        guard let rawValue = userDefaults.string(forKey: selectedLeagueKey),
              let league = League(rawValue: rawValue) else {
            return .nfl
        }

        return league
    }
}
