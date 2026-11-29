import ActivityKit

struct GameActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let awayScore: Int?
        let homeScore: Int?
        let status: String
    }

    let key: String
    let league: String
    let gameID: String
    let away: String
    let home: String
    let awayID: String?
    let homeID: String?
}
