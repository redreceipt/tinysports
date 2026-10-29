import Foundation
import OSLog
import UserNotifications

@MainActor
final class GameNotificationStore: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    struct RefreshKey: Equatable {
        let active: Bool
        let enabled: Bool
        let favorites: [League: Set<String>]
    }

    @Published private(set) var isEnabled: Bool
    @Published private(set) var message = "Alerts are off."
    @Published private(set) var isRequestingPermission = false

    private let center: UNUserNotificationCenter
    private let service: ScoresFetching
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "com.redreceipt.tinysports", category: "game-alerts")
    private static let preferenceKey = "notifications.gameStarts"
    static let prefix = "game-start."

    init(service: ScoresFetching, defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        center = .current()
        isEnabled = defaults.bool(forKey: Self.preferenceKey)
        super.init()
        message = isEnabled ? "Refreshing alerts…" : "Alerts are off."
        center.delegate = self
    }

    func setEnabled(_ enabled: Bool) async {
        guard !isRequestingPermission else { return }
        if enabled {
            isRequestingPermission = true
            defer { isRequestingPermission = false }
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    message = "Notifications are blocked. Allow TinySports notifications in Settings, then try again."
                    return
                }
            } catch {
                message = "Couldn't request notification permission. Try again."
                return
            }
        }
        defaults.set(enabled, forKey: Self.preferenceKey)
        isEnabled = enabled
    }

    func refresh(favorites: [League: Set<String>]) async {
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }
        guard !Task.isCancelled else { return }
        guard isEnabled, settings.authorizationStatus == .authorized else {
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier))
            message = settings.authorizationStatus == .denied
                ? "Notifications are blocked. Allow TinySports notifications in Settings." : "Alerts are off."
            return
        }

        // Remove unfavorited games even when the network is unavailable.
        var planned = pending.filter { Self.matchesFavorites($0, favorites: favorites) }
        center.removePendingNotificationRequests(withIdentifiers:
            pending.filter { !Self.matchesFavorites($0, favorites: favorites) }.map(\.identifier))
        var failed = false
        let today = Calendar.scoreboard.startOfDay(for: Date())
        // ponytail: fetch today/tomorrow on foreground or preference changes, not a new
        // polling loop. Push support is needed for changes while the app stays closed.
        for league in League.allCases where league != .ufc && !(favorites[league] ?? []).isEmpty {
            for offset in 0 ... 1 {
                do {
                    let date = Calendar.scoreboard.scoreboardDateString(forOffset: offset, from: today)
                    let board = try await service.fetchScores(for: league, dayOffset: offset)
                    try Task.checkCancellation()
                    guard board.league == league else { throw ScoresServiceError.invalidResponse }
                    // Offsets are relative to today; retry on the next activation if midnight passed.
                    guard Calendar.scoreboard.startOfDay(for: Date()) == today else { return }
                    planned.removeAll {
                        $0.content.userInfo["league"] as? String == league.rawValue
                            && $0.content.userInfo["date"] as? String == date
                    }
                    planned += Self.requests(for: board, date: date, favorites: favorites[league] ?? [])
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                    logger.error("Game alert schedule refresh failed for \(league.rawValue, privacy: .public)")
                }
            }
        }
        guard !Task.isCancelled else { return }
        await schedule(planned, replacing: pending, refreshFailed: failed)
    }

    private func schedule(
        _ planned: [UNNotificationRequest], replacing pending: [UNNotificationRequest], refreshFailed: Bool
    ) async {
        var failed = refreshFailed
        let requests = Self.nextRequests(planned)
        let identifiers = Set(requests.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers:
            pending.filter { !identifiers.contains($0.identifier) }.map(\.identifier))
        for request in requests {
            guard !Task.isCancelled else { return }
            do {
                try await center.add(request)
            } catch {
                failed = true
                logger.error("Couldn't schedule game alert: \(error.localizedDescription, privacy: .public)")
            }
        }
        guard !Task.isCancelled else { return }
        message = failed ? "Couldn't refresh all alerts. Open the app online to retry."
            : "\(requests.count) game alert\(requests.count == 1 ? "" : "s") scheduled."
        logger.info("Game alerts reconciled: \(requests.count) planned; refresh errors: \(failed)")
    }

    static func nextRequests(_ planned: [UNNotificationRequest]) -> [UNNotificationRequest] {
        // Stable IDs give one alert per game, even when both teams are favorites.
        let unique = Dictionary(planned.map { ($0.identifier, $0) }, uniquingKeysWith: { _, newer in newer })
        return Array(unique.values.filter { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() != nil }
            .sorted {
                let first = ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast
                let second = ($1.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast
                return first == second ? $0.identifier < $1.identifier : first < second
            }.prefix(64))
    }

    static func matchesFavorites(_ request: UNNotificationRequest, favorites: [League: Set<String>]) -> Bool {
        guard let rawLeague = request.content.userInfo["league"] as? String,
              let league = League(rawValue: rawLeague), league != .ufc,
              let teams = request.content.userInfo["teams"] as? [String] else { return false }
        return !(favorites[league] ?? []).isDisjoint(with: teams)
    }

    static func requests(
        for board: ScoreboardResponse, date: String, favorites: Set<String>, now: Date = Date()
    ) -> [UNNotificationRequest] {
        guard board.league != .ufc else { return [] } // Card times aren't reliable per-fight start times.
        return board.games.compactMap { game in
            let fireDate = game.startTime.addingTimeInterval(-5 * 60)
            guard game.status == .scheduled, game.startTimeConfirmed == true, fireDate > now,
                  Calendar.scoreboard.scoreboardDateString(forOffset: 0, from: game.startTime) == date,
                  favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id) else { return nil }
            let content = UNMutableNotificationContent()
            content.title = "\(board.league.title) starts in 5 minutes"
            content.body = "\(game.awayTeam.abbreviation) at \(game.homeTeam.abbreviation)"
            content.sound = .default
            content.userInfo = ["league": board.league.rawValue, "date": date,
                                "teams": [game.homeTeam.id, game.awayTeam.id]]
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let components = calendar.dateComponents(
                [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: fireDate)
            return UNNotificationRequest(
                identifier: "\(prefix)\(board.league.rawValue).\(game.id)", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
