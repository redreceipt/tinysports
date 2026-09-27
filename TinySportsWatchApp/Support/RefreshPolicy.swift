import Foundation

/// Single refresh model for foreground, complications, and alerts (GH-17).
///
/// Foreground (`ScoresStore`) polls at the returned cadence. Future background
/// surfaces must reuse `interval(for:dayOffset:)` and schedule via
/// `nextRefreshDate(from:games:dayOffset:)` instead of inventing their own
/// tiers — clamping to the watchOS background budget where noted:
/// - live / starting-soon games are the only states worth background wakes;
///   everything else stays quiet (hourly at most) to protect battery.
/// - complications consume the same interval through a WidgetKit timeline
///   reload; alerts (game-start / score-change notifications) schedule off the
///   same game state, not a separate timer.
enum RefreshPolicy {
    static let liveIntervalSeconds = 20
    static let scheduledSoonIntervalSeconds = 60
    static let todayIntervalSeconds = 300
    static let nearFutureIntervalSeconds = 900
    static let quietIntervalSeconds = 3_600
    static let scheduledSoonWindow: TimeInterval = 30 * 60

    /// Floor for background wakes: watchOS throttles background refresh, so
    /// background callers clamp to at most one wake per 15 minutes and let
    /// live-score freshness come from the foreground loop.
    static let backgroundMinIntervalSeconds = 900

    static func interval(
        for games: [GameSummary],
        dayOffset: Int,
        referenceDate: Date = Date()
    ) -> Int {
        if games.contains(where: { $0.status == .live }) {
            return liveIntervalSeconds
        }

        if dayOffset < 0 {
            return quietIntervalSeconds
        }

        let hasGameStartingSoon = games.contains { game in
            let secondsUntilStart = game.startTime.timeIntervalSince(referenceDate)
            return game.status == .scheduled
                && secondsUntilStart >= 0
                && secondsUntilStart <= scheduledSoonWindow
        }

        if hasGameStartingSoon {
            return scheduledSoonIntervalSeconds
        }

        if dayOffset == 0 {
            return todayIntervalSeconds
        }

        if dayOffset == 1 {
            return nearFutureIntervalSeconds
        }

        return quietIntervalSeconds
    }

    /// Next wake for background scheduling (WKApplication background refresh /
    /// WidgetKit timeline reload). Same model as foreground, clamped to the
    /// background budget.
    static func nextRefreshDate(
        from referenceDate: Date = Date(),
        games: [GameSummary],
        dayOffset: Int
    ) -> Date {
        let seconds = max(interval(for: games, dayOffset: dayOffset, referenceDate: referenceDate),
                          backgroundMinIntervalSeconds)
        return referenceDate.addingTimeInterval(TimeInterval(seconds))
    }

    /// Worst-case requests/day at a fixed tier. Used to weigh freshness vs.
    /// battery (see README "Refresh strategy").
    static func maxRequestsPerDay(intervalSeconds: Int) -> Int {
        86_400 / intervalSeconds
    }
}
