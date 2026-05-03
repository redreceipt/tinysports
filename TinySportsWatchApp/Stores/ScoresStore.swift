import Foundation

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

    @Published var selectedLeague: League {
        didSet {
            guard oldValue != selectedLeague else { return }

            userDefaults.set(selectedLeague.rawValue, forKey: Self.selectedLeagueKey)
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
                restartActiveRefreshLoopAfterSelectionChange()
            }
        }
    }
    @Published private(set) var boards: [ScoreboardKey: ScoreboardResponse] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: ScoresFetching
    private let userDefaults: UserDefaults
    private var refreshTask: Task<Void, Never>?
    private var isActive = false
    private var suppressSelectedDayRefresh = false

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

        await withTaskGroup(of: Void.self) { group in
            for dayOffset in availableDayOffsets {
                group.addTask { [weak self] in
                    let showSpinner = showSpinnerForSelectedDay && dayOffset == selectedDayOffset
                    await self?.refresh(league: selectedLeague, dayOffset: dayOffset, showSpinner: showSpinner)
                }
            }
        }

        selectFirstAvailableDayIfNeeded()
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
            if !Self.isCancellation(error), dayOffset == selectedDayOffset {
                errorMessage = error.localizedDescription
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
            return dayLabel(for: dayOffset)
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
            dayDescription = dayLabel(for: dayOffset)
        }

        return "No games \(dayDescription)"
    }

    var availableDayOffsets: [Int] {
        Array(-1 ... 7)
    }

    private func selectFirstAvailableDayIfNeeded() {
        guard selectedDayOffset == Self.defaultSelectedDayOffset,
              games(for: selectedLeague, dayOffset: selectedDayOffset).isEmpty,
              let firstAvailableDayOffset = availableDayOffsets.first(where: {
                  !games(for: selectedLeague, dayOffset: $0).isEmpty
              }) else {
            return
        }

        selectedDayOffset = firstAvailableDayOffset
    }

    private func dayLabel(for dayOffset: Int) -> String {
        Calendar.scoreboard.scoreboardWeekdayString(forOffset: dayOffset)
    }

    private static func loadSelectedLeague(userDefaults: UserDefaults) -> League {
        guard let rawValue = userDefaults.string(forKey: selectedLeagueKey),
              let league = League(rawValue: rawValue) else {
            return .nfl
        }

        return league
    }
}
