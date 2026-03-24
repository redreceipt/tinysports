import Foundation

@MainActor
final class ScoresStore: ObservableObject {
    @Published var selectedLeague: League = .nfl {
        didSet {
            Task {
                await refreshCurrentLeague()
            }
        }
    }

    @Published var filter: ScoreFilter = .all
    @Published private(set) var boards: [League: ScoreboardResponse] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: ScoresFetching
    private var refreshTask: Task<Void, Never>?

    init(service: ScoresFetching) {
        self.service = service
    }

    deinit {
        refreshTask?.cancel()
    }

    func setActive(_ isActive: Bool) {
        refreshTask?.cancel()

        guard isActive else {
            refreshTask = nil
            return
        }

        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshCurrentLeague()

                do {
                    try await Task.sleep(for: .seconds(60))
                } catch {
                    break
                }
            }
        }
    }

    func refreshCurrentLeague() async {
        let needsSpinner = games(for: selectedLeague).isEmpty
        await refresh(league: selectedLeague, showSpinner: needsSpinner)
    }

    func refresh(league: League, showSpinner: Bool = false) async {
        if showSpinner {
            isLoading = true
        }

        errorMessage = nil

        do {
            boards[league] = try await service.fetchScores(for: league)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    func games(for league: League) -> [GameSummary] {
        (boards[league]?.games ?? []).sorted(by: { $0.startTime < $1.startTime })
    }

    func displayedGames(for favorites: Set<String>) -> [GameSummary] {
        let currentGames = games(for: selectedLeague)

        guard filter == .favorites else {
            return currentGames
        }

        return currentGames.filter { game in
            favorites.contains(game.homeTeam.id) || favorites.contains(game.awayTeam.id)
        }
    }

    func lastUpdated(for league: League) -> String? {
        boards[league]?.updatedAt.formatted(date: .omitted, time: .shortened)
    }
}
