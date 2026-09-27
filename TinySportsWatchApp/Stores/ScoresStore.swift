import Foundation
import OSLog

@MainActor
final class ScoresStore: ObservableObject {
    struct ScoreboardKey: Hashable {
        let league: League
        let dayOffset: Int
    }

    private static let defaultSelectedDayOffset = 0
    private static let liveRefreshIntervalSeconds = 20
    private static let scheduledSoonRefreshIntervalSeconds = 60
    private static let todayRefreshIntervalSeconds = 300
    private static let nearFutureRefreshIntervalSeconds = 900
    private static let quietRefreshIntervalSeconds = 3_600
    private static let scheduledSoonWindow: TimeInterval = 30 * 60
    private static let defaultPreviousDayOffset = -1
    private static let defaultFutureDayOffsets = Array(1 ... 7)

    @Published var selectedLeague: League {
        didSet {
            guard oldValue != selectedLeague else { return }

            userDefaults.set(selectedLeague.rawValue, forKey: Self.selectedLeagueKey)
            resetDiscoveredDayOffsets()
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
    @Published private(set) var boards: [ScoreboardKey: ScoreboardResponse] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: ScoresFetching
    private let userDefaults: UserDefaults
    private let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "scores")
    private var refreshTask: Task<Void, Never>?
    private var isActive = false
    private var suppressSelectedDayRefresh = false
    private var discoveredPreviousDayOffset: Int?
    private var discoveredFutureDayOffset: Int?
    private var didSearchExtendedPreviousDays = false
    private var didSearchExtendedFutureDays = false
    private var didFetchDefaultScoreboard = false

    private static let selectedLeagueKey = "scores.selectedLeague"

    init(service: ScoresFetching, userDefaults: UserDefaults = .standard) {
        self.service = service
        self.userDefaults = userDefaults
        selectedLeague = Self.loadSelectedLeague(userDefaults: userDefaults)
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

        refreshTask = Task { [weak self] in
            var shouldRefresh = refreshImmediately

            while !Task.isCancelled {
                if shouldRefresh {
                    await self?.refreshCurrentLeague()
                }

                let intervalSeconds = await self?.activeRefreshIntervalSeconds() ?? Self.quietRefreshIntervalSeconds

                do {
                    try await Task.sleep(for: .seconds(intervalSeconds))
                } catch {
                    break
                }

                shouldRefresh = true
            }
        }
    }

    func refreshCurrentLeague() async {
        let needsSpinner = games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty
        await refresh(league: selectedLeague, dayOffset: selectedDayOffset, showSpinner: needsSpinner)
    }

    func refreshVisibleRange(showSpinnerForSelectedDay: Bool = false) async {
        let selectedLeague = selectedLeague
        let selectedDayOffset = selectedDayOffset
        let dayOffsets = refreshDayOffsets

        await withTaskGroup(of: Void.self) { group in
            for dayOffset in dayOffsets {
                group.addTask { [weak self] in
                    let showSpinner = showSpinnerForSelectedDay && dayOffset == selectedDayOffset
                    await self?.refresh(league: selectedLeague, dayOffset: dayOffset, showSpinner: showSpinner)
                }
            }
        }

        await selectFirstAvailableDayIfNeeded()
    }

    func refresh(league: League, dayOffset: Int, showSpinner: Bool = false) async {
        if showSpinner {
            isLoading = true
        }

        errorMessage = nil

        do {
            let scoreboard = try await service.fetchScores(for: league, dayOffset: dayOffset)
            boards[ScoreboardKey(league: league, dayOffset: dayOffset)] = scoreboard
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
        Self.activeRefreshIntervalSeconds(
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
        if games.contains(where: { $0.status == .live }) {
            return liveRefreshIntervalSeconds
        }

        if dayOffset < 0 {
            return quietRefreshIntervalSeconds
        }

        let hasGameStartingSoon = games.contains { game in
            let secondsUntilStart = game.startTime.timeIntervalSince(referenceDate)
            return game.status == .scheduled
                && secondsUntilStart >= 0
                && secondsUntilStart <= scheduledSoonWindow
        }

        if hasGameStartingSoon {
            return scheduledSoonRefreshIntervalSeconds
        }

        if dayOffset == 0 {
            return todayRefreshIntervalSeconds
        }

        if dayOffset == 1 {
            return nearFutureRefreshIntervalSeconds
        }

        return quietRefreshIntervalSeconds
    }

    func displayedGames(for favorites: Set<String>, dayOffset: Int) -> [GameSummary] {
        let currentGames = games(for: selectedLeague, dayOffset: dayOffset)

        let (favoriteGames, remainingGames) = currentGames.reduce(
            into: ([GameSummary](), [GameSummary]())
        ) { partialResult, game in

            if favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id) {
                partialResult.0.append(game)
            } else {
                partialResult.1.append(game)
            }
        }

        return favoriteGames + remainingGames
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

    private var refreshDayOffsets: [Int] {
        var offsets = Set([Self.defaultPreviousDayOffset, Self.defaultSelectedDayOffset] + Self.defaultFutureDayOffsets)
        offsets.insert(selectedDayOffset)

        if let discoveredPreviousDayOffset {
            offsets.insert(discoveredPreviousDayOffset)
        }

        if let discoveredFutureDayOffset {
            offsets.insert(discoveredFutureDayOffset)
        }

        return offsets.sorted()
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
            boards[ScoreboardKey(league: league, dayOffset: dayOffset)] = ScoreboardResponse(
                league: league,
                updatedAt: scoreboard.updatedAt,
                games: games
            )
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
