import Foundation
import Combine

@MainActor
final class TodayScoresStore: ObservableObject {
    let league: League
    private let service: any ScoresFetching
    @Published private(set) var scoreboard: ScoreboardResponse?
    private(set) var scoreboardDay = Calendar.scoreboard.startOfDay(for: Date())
    @Published private(set) var errorMessage: String?

    init(league: League, service: any ScoresFetching) {
        self.league = league
        self.service = service
    }

    func refresh() async {
        do {
            let requestedDay = Calendar.scoreboard.startOfDay(for: Date())
            let response = try await service.fetchScores(for: league, dayOffset: 0)
            try Task.checkCancellation()
            guard response.league == league else { throw ScoresServiceError.invalidResponse }
            scoreboardDay = requestedDay
            scoreboard = response
            errorMessage = nil
        } catch {
            // URLSession cancellation can be wrapped by RemoteScoresService.
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    func run() async {
        while !Task.isCancelled {
            await refresh()
            let interval = errorMessage == nil
                ? RefreshPolicy.interval(for: scoreboard?.games ?? [], dayOffset: 0)
                : RefreshPolicy.scheduledSoonIntervalSeconds
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch {
                return
            }
        }
    }
}
