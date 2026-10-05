import ActivityKit
import Foundation

struct GameActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let game: GameSummary
        let updatedAt: Date
        var unavailable = false
    }

    let selectionID: String
    let league: League

    static func content(for followed: FollowedGame) -> ActivityContent<ContentState> {
        let interval = RefreshPolicy.interval(
            for: [followed.game], dayOffset: followed.dayOffset(from: followed.updatedAt),
            referenceDate: followed.updatedAt
        )
        return ActivityContent(
            state: ContentState(game: followed.game, updatedAt: followed.updatedAt),
            staleDate: followed.game.status == .final ? nil
                : followed.updatedAt.addingTimeInterval(TimeInterval(interval))
        )
    }
}
