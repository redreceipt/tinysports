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

    private static let defaultSelectedDayOffset = 0
    private static let defaultPreviousDayOffset = -1
    private static let defaultFutureDayOffsets = Array(1 ... 7)

    @Published var selectedLeague: League {
        didSet {
            guard oldValue != selectedLeague else { return }

            userDefaults.set(selectedLeague.rawValue, forKey: Self.selectedLeagueKey)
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
    @Published private(set) var boards: [ScoreboardKey: ScoreboardResponse] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: ScoresFetching
    private let userDefaults: UserDefaults
    private let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "scores")
    private var refreshTask: Task<Void, Never>?
    private var inFlightRefreshes: Set<ScoreboardKey> = []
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
    static let liveCacheTTL: TimeInterval = 60
    static let todayCacheTTL: TimeInterval = 300
    static let futureCacheTTL: TimeInterval = 3_600
    static let finalHistoryCacheTTL: TimeInterval = 86_400

    struct CachedScoreboard: Codable {
        let response: ScoreboardResponse
        let dayOffset: Int
        let cachedAt: Date
    }

    init(service: ScoresFetching, userDefaults: UserDefaults = .standard, showsLive: Bool = false) {
        self.service = service
        self.userDefaults = userDefaults
        self.showsLive = showsLive
        selectedLeague = Self.loadSelectedLeague(userDefaults: userDefaults)
        hydrateFromCache()
    }

    static func cacheTTL(for response: ScoreboardResponse, dayOffset: Int) -> TimeInterval {
        if response.games.contains(where: { $0.status == .live }) {
            return liveCacheTTL
        }

        if dayOffset == 0 {
            return todayCacheTTL
        }

        if dayOffset < 0, response.games.allSatisfy({ $0.status == .final }) {
            return finalHistoryCacheTTL
        }

        return futureCacheTTL
    }

    static func loadCachedBoards(
        from userDefaults: UserDefaults,
        now: Date = Date()
    ) -> [ScoreboardKey: ScoreboardResponse] {
        guard let data = userDefaults.data(forKey: boardCacheKey),
              let cached = try? JSONDecoder.scoresAPI.decode([String: CachedScoreboard].self, from: data) else {
            return [:]
        }

        var boards: [ScoreboardKey: ScoreboardResponse] = [:]

        for entry in cached.values {
            // ponytail: day offsets are relative to the cache day; drop cross-day entries instead of remapping dates.
            guard Calendar.scoreboard.isDate(entry.cachedAt, inSameDayAs: now) else { continue }
            guard now.timeIntervalSince(entry.cachedAt)
                <= cacheTTL(for: entry.response, dayOffset: entry.dayOffset) else {
                continue
            }

            boards[ScoreboardKey(league: entry.response.league, dayOffset: entry.dayOffset)] = entry.response
        }

        return boards
    }

    private func hydrateFromCache(now: Date = Date()) {
        let hydrated = Self.loadCachedBoards(from: userDefaults, now: now)
        guard !hydrated.isEmpty else { return }

        boards = hydrated
        restoreDiscoveredOffsets(for: selectedLeague)
    }

    private func restoreDiscoveredOffsets(for league: League) {
        let leagueOffsets = boards.keys.filter { $0.league == league }.map(\.dayOffset)
        discoveredPreviousDayOffset = leagueOffsets.filter { $0 < Self.defaultPreviousDayOffset }.max()
        discoveredFutureDayOffset = leagueOffsets.filter { $0 > 0 && !isDefaultFutureDayOffset($0) }.min()
    }

    private func persistCachedBoard(_ response: ScoreboardResponse, dayOffset: Int) {
        var cached: [String: CachedScoreboard]
        if let data = userDefaults.data(forKey: Self.boardCacheKey),
           let decoded = try? JSONDecoder.scoresAPI.decode([String: CachedScoreboard].self, from: data) {
            cached = decoded
        } else {
            cached = [:]
        }

        cached["\(response.league.rawValue):\(dayOffset)"] = CachedScoreboard(
            response: response,
            dayOffset: dayOffset,
            cachedAt: Date()
        )

        if let data = try? JSONEncoder.scoresAPI.encode(cached) {
            userDefaults.set(data, forKey: Self.boardCacheKey)
        }
    }

    deinit {
        refreshTask?.cancel()
    }

    func setActive(_ isActive: Bool) {
        self.isActive = isActive

        guard isActive else {
            refreshTask?.cancel()
            refreshTask = nil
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

        // ponytail: launch races the visible-range fetch against scene activation;
        // skip the immediate refresh when the selected day just fetched (GH-111).
        let shouldRefreshInitially = refreshImmediately && !hasFreshSelectedDayFetch()

        refreshTask = Task { [weak self] in
            var shouldRefresh = shouldRefreshInitially

            while !Task.isCancelled {
                if shouldRefresh {
                    await self?.refreshCurrentLeague()
                }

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

    func showLive() {
        showsLive = true

        Task {
            await refreshLive()
            restartActiveRefreshLoopAfterSelectionChange()
        }
    }

    func show(_ league: League) {
        showsLive = false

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

    func refreshCurrentLeague() async {
        if showsLive {
            return await refreshLive()
        }

        let needsSpinner = games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty
        await refresh(league: selectedLeague, dayOffset: selectedDayOffset, showSpinner: needsSpinner, force: true)
    }

    func refreshVisibleRange(showSpinnerForSelectedDay: Bool = false) async {
        if showsLive {
            return await refreshLive()
        }

        let selectedLeague = selectedLeague
        let selectedDayOffset = selectedDayOffset

        // ponytail: staged fetch — selected day first (broad ESPN default only covers the
        // current week, so the -1...7 window is still needed to find the first available
        // day, but only when today is empty). Neighbors otherwise load on demand via
        // selectedDayOffset.didSet.
        await refresh(
            league: selectedLeague, dayOffset: selectedDayOffset,
            showSpinner: showSpinnerForSelectedDay, force: true
        )

        guard selectedLeague == self.selectedLeague, selectedDayOffset == self.selectedDayOffset else { return }

        if selectedDayOffset == Self.defaultSelectedDayOffset,
           games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty {
            await refreshFirstAvailableSearchWindow(league: selectedLeague)

            guard selectedLeague == self.selectedLeague, selectedDayOffset == self.selectedDayOffset else { return }
        }

        await selectFirstAvailableDayIfNeeded()
    }

    private func refreshFirstAvailableSearchWindow(league: League) async {
        let dayOffsets = [Self.defaultPreviousDayOffset] + Self.defaultFutureDayOffsets

        await withTaskGroup(of: Void.self) { group in
            for dayOffset in dayOffsets {
                group.addTask { [weak self] in
                    await self?.refresh(league: league, dayOffset: dayOffset, force: true)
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
        if inFlightRefreshes.contains(key) {
            return true
        }
        guard let loadedAt = fetchedAt[key] else { return false }
        return Date().timeIntervalSince(loadedAt) < TimeInterval(activeRefreshIntervalSeconds())
    }

    func refresh(league: League, dayOffset: Int, showSpinner: Bool = false, force: Bool = false) async {
        let key = ScoreboardKey(league: league, dayOffset: dayOffset)

        // ponytail: per-day TTL reuses RefreshPolicy tiers so swiping between
        // just-loaded days skips the network; force paths bypass it.
        if !force, inFlightRefreshes.contains(key) {
            return
        }

        if !force, let loadedAt = fetchedAt[key] {
            let ttl = TimeInterval(RefreshPolicy.interval(
                for: games(for: league, dayOffset: dayOffset),
                dayOffset: dayOffset
            ))
            if Date().timeIntervalSince(loadedAt) < ttl {
                return
            }
        }

        inFlightRefreshes.insert(key)
        defer { inFlightRefreshes.remove(key) }

        if showSpinner {
            isLoading = true
        }

        errorMessage = nil

        do {
            let scoreboard = try await service.fetchScores(for: league, dayOffset: dayOffset)
            boards[key] = scoreboard
            fetchedAt[key] = Date()
            persistCachedBoard(scoreboard, dayOffset: dayOffset)
        } catch {
            if !Self.isCancellation(error) {
                logger.error("Scores refresh failed: \(String(describing: error), privacy: .public)")
                if dayOffset == selectedDayOffset {
                    errorMessage = error.localizedDescription
                }
            }
        }

        if showSpinner {
            isLoading = false
        }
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

    func games(for league: League, dayOffset: Int) -> [GameSummary] {
        let key = ScoreboardKey(league: league, dayOffset: dayOffset)
        return (boards[key]?.games ?? []).sorted(by: { $0.startTime < $1.startTime })
    }

    func activeRefreshIntervalSeconds(referenceDate: Date = Date()) -> Int {
        if showsLive {
            return RefreshPolicy.liveIntervalSeconds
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

    func displayedGames(for favorites: Set<String>, dayOffset: Int) -> [GameSummary] {
        let currentGames = games(for: selectedLeague, dayOffset: dayOffset)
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
        League.allCases.allSatisfy {
            boards[ScoreboardKey(league: $0, dayOffset: Self.defaultSelectedDayOffset)] != nil
        }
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

        if !offsets.contains(selectedDayOffset) {
            offsets.append(selectedDayOffset)
        }

        return offsets.sorted()
    }

    private var shouldDisplayToday: Bool {
        let todayKey = ScoreboardKey(league: selectedLeague, dayOffset: Self.defaultSelectedDayOffset)

        guard boards[todayKey] != nil else { return true }
        guard games(for: selectedLeague, dayOffset: Self.defaultSelectedDayOffset).isEmpty else { return true }

        let nonTodayOffsets = [previousDayOffsetForDisplay] + futureDayOffsetsForDisplay
        return !nonTodayOffsets.contains {
            !games(for: selectedLeague, dayOffset: $0).isEmpty
        }
    }

    private var previousDayOffsetForDisplay: Int {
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
              games(for: league, dayOffset: dayOffset).isEmpty else {
            return
        }

        if dayOffset == Self.defaultPreviousDayOffset {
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

        do {
            let scoreboard = try await service.fetchScores(for: league)
            guard league == selectedLeague else { return }

            cache(scoreboard: scoreboard, for: league)
        } catch {
            guard league == selectedLeague else { return }

            if !Self.isCancellation(error) {
                logger.error("Default scoreboard discovery failed: \(String(describing: error), privacy: .public)")
            }
            didFetchDefaultScoreboard = false
            didSearchExtendedPreviousDays = false
            didSearchExtendedFutureDays = false

            if !Self.isCancellation(error), league == selectedLeague {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func cache(scoreboard: ScoreboardResponse, for league: League) {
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
            persistCachedBoard(dayBoard, dayOffset: dayOffset)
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
