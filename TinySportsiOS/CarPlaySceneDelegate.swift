import CarPlay
import Foundation

// Shared game formatting so the iPhone list and CarPlay templates read identically.
enum CarPlayText {
    static func title(for game: GameSummary) -> String {
        "\(game.awayTeam.abbreviation) @ \(game.homeTeam.abbreviation)"
    }

    static func detail(for game: GameSummary) -> String {
        if game.status == .scheduled {
            return game.statusText
        }
        let away = "\(game.awayTeam.abbreviation) \(game.awayTeam.score)"
        let home = "\(game.homeTeam.abbreviation) \(game.homeTeam.score)"
        return "\(game.statusText) • \(away) – \(home)"
    }

    static func leagueSummary(_ games: [GameSummary]) -> String {
        guard !games.isEmpty else { return "No games today" }
        let liveCount = games.filter { $0.status == .live }.count
        if liveCount > 0 {
            return "\(games.count) games • \(liveCount) live"
        }
        return "\(games.count) games"
    }
}

// CarPlay MVP: read-only browse of today's scores, one league list → one games list.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private let service: any ScoresFetching

    override init() {
        service = RemoteScoresService(baseURL: AppConfiguration.apiBaseURL)
        super.init()
    }

    init(service: any ScoresFetching) {
        self.service = service
        super.init()
    }

    func templateApplicationScene(
        _ scene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        interfaceController.setRootTemplate(leagueListTemplate(), animated: false, completion: nil)
    }

    func templateApplicationScene(
        _ scene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        self.interfaceController = nil
    }

    private func leagueListTemplate() -> CPListTemplate {
        // ponytail: fetch-on-tap — CPListItem/CPListSection are immutable after
        // creation, so rebuilding templates on every refresh is the only update
        // path; fetching one league on demand skips that entirely for the MVP.
        let items = League.allCases.map { league in
            let item = CPListItem(
                text: league.title,
                detailText: "Today's scores",
                image: nil,
                accessoryImage: nil,
                accessoryType: .disclosureIndicator
            )
            item.handler = { [weak self] _, completion in
                completion()
                self?.showGames(for: league)
            }
            return item
        }
        let section = CPListSection(items: items, header: "Leagues", sectionIndexTitle: nil)
        return CPListTemplate(title: "TinySports", sections: [section])
    }

    private func showGames(for league: League) {
        let loading = CPListSection(items: [
            CPListItem(text: "Loading…", detailText: nil, image: nil, accessoryImage: nil, accessoryType: .none)
        ])
        interfaceController?.pushTemplate(
            CPListTemplate(title: league.title, sections: [loading]), animated: true, completion: nil
        )

        Task { [weak self] in
            guard let self else { return }
            let games = ((try? await service.fetchScores(for: league, dayOffset: 0))?.games ?? [])
                .sorted { $0.startTime < $1.startTime }
            let empty = CPListItem(
                text: "No games today", detailText: nil, image: nil, accessoryImage: nil, accessoryType: .none
            )
            let items: [CPListItem] = games.isEmpty
                ? [empty]
                : games.map { game in
                    CPListItem(
                        text: CarPlayText.title(for: game),
                        detailText: CarPlayText.detail(for: game),
                        image: nil,
                        accessoryImage: nil,
                        accessoryType: .none
                    )
                }
            let section = CPListSection(items: items, header: league.title, sectionIndexTitle: nil)
            interfaceController?.popTemplate(animated: false, completion: nil)
            interfaceController?.pushTemplate(
                CPListTemplate(title: league.title, sections: [section]), animated: true, completion: nil
            )
        }
    }
}
