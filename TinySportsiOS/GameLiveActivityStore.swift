import ActivityKit
import Combine
import Foundation

@MainActor
final class GameLiveActivityStore: ObservableObject {
    @Published var isRequested: Bool {
        didSet {
            if !isRequested { activityID = nil }
        }
    }
    @Published private(set) var message: String?
    private var activityID: String?

    private var activity: Activity<GameActivityAttributes>? {
        Activity<GameActivityAttributes>.activities.first { $0.id == activityID }
    }

    init() {
        let current = Activity<GameActivityAttributes>.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
        activityID = current?.id
        isRequested = current != nil
    }

    func run(selected: FollowedGame?, active: Bool, service: any ScoresFetching) async {
        await reconcile(selected: selected)
        guard !Task.isCancelled, let selected, isRequested, active else { return }
        message = nil
        while !Task.isCancelled && isRequested {
            var interval = RefreshPolicy.scheduledSoonIntervalSeconds
            do {
                let refreshed = try await selected.refreshed(using: service)
                try Task.checkCancellation()
                guard FollowedGameStorage.shared.selection?.id == selected.id else { return }
                try await apply(refreshed)
                interval = RefreshPolicy.interval(for: [refreshed.game], dayOffset: refreshed.dayOffset())
            } catch {
                guard !Task.isCancelled else { return }
                message = "Couldn't update the Live Activity. Please try again."
                guard let activity else {
                    isRequested = false
                    return
                }
                var state = activity.content.state
                state.unavailable = true
                await activity.update(ActivityContent(state: state, staleDate: Date()))
            }
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch {
                return
            }
        }
    }

    private func reconcile(selected: FollowedGame?) async {
        guard !Task.isCancelled else { return }
        for activity in Activity<GameActivityAttributes>.activities where
            activity.attributes.selectionID != selected?.id
                || (isRequested && activity.id != activityID)
                || (!isRequested && activity.activityState != .ended) {
            await activity.end(nil, dismissalPolicy: .immediate)
            guard !Task.isCancelled else { return }
            if activity.id == activityID { activityID = nil }
        }
        if selected == nil { isRequested = false }
    }

    private func apply(_ followed: FollowedGame) async throws {
        let content = GameActivityAttributes.content(for: followed)
        message = nil
        if let activity {
            guard activity.activityState == .active || activity.activityState == .stale else {
                isRequested = false // Respect expiry and user dismissal; never restart automatically.
                return
            }
            guard followed.updatedAt >= activity.content.state.updatedAt else { return }
            if followed.game.status == .final {
                await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(900)))
                guard !Task.isCancelled else { return }
                isRequested = false
                message = "Game finished."
            } else {
                await activity.update(content)
            }
        } else {
            guard activityID == nil else {
                isRequested = false
                return
            }
            try start(followed, content: content)
        }
    }

    private func start(
        _ followed: FollowedGame, content: ActivityContent<GameActivityAttributes.ContentState>
    ) throws {
        guard followed.game.status != .final else {
            isRequested = false
            message = "This game has finished."
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            isRequested = false
            message = "Live Activities are disabled. Enable them in Settings."
            return
        }
        // ponytail: foreground-only until APNs delivery is provisioned; no locked-update claim.
        let activity = try Activity.request(
            attributes: GameActivityAttributes(selectionID: followed.id, league: followed.league),
            content: content, pushType: nil
        )
        activityID = activity.id
    }
}
