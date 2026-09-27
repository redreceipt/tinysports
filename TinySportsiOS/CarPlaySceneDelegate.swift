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
        didDisconnect interfaceController: CPInterfaceController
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
        let loading = CPListTemplate(
            title: league.title,
            sections: [CPListSection(items: [
                CPListItem(text: "Loading…", detailText: nil, image: nil, accessoryImage: nil, accessoryType: .none)
            ], header: league.title, sectionIndexTitle: nil)]
        )
        interfaceController?.pushTemplate(loading, animated: true, completion: nil)

        Task { [weak self, weak loading] in
            guard let self else { return }
            let result: Result<[GameSummary], Error>
            do {
                let games = try await service.fetchScores(for: league, dayOffset: 0).games
                    .sorted { $0.startTime < $1.startTime }
                result = .success(games)
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                // Only replace the loading screen if the user hasn't navigated away.
                guard let interfaceController = self.interfaceController,
                      let loading,
                      interfaceController.topTemplate === loading else { return }
                interfaceController.popTemplate(animated: false, completion: nil)
                interfaceController.pushTemplate(
                    self.gamesTemplate(for: league, result: result), animated: true, completion: nil
                )
            }
        }
    }

    private func gamesTemplate(
        for league: League,
        result: Result<[GameSummary], Error>,
        page: Int = 0
    ) -> CPListTemplate {
        let items: [CPListItem]
        var header = league.title
        switch result {
        case .success(let games) where !games.isEmpty:
            // ponytail: paginate — CarPlay only displays the first
            // CPListTemplate.maximumItemCount items per template; page the
            // rest behind a More item instead of silently dropping games.
            let pageSize = max(1, Int(CPListTemplate.maximumItemCount) - 1)
            let start = min(page * pageSize, games.count)
            let end = min(start + pageSize, games.count)
            let slice = Array(games[start..<end])
            if games.count > pageSize {
                header = "\(league.title) (\(start + 1)–\(end) of \(games.count))"
            }
            items = slice.map { game in
                CPListItem(
                    text: CarPlayText.title(for: game),
                    detailText: CarPlayText.detail(for: game),
                    image: nil,
                    accessoryImage: nil,
                    accessoryType: .none
                )
            } + moreItemIfNeeded(for: league, result: result, page: page, end: end, total: games.count)
        case .success:
            items = [CPListItem(
                text: "No games today", detailText: nil, image: nil, accessoryImage: nil, accessoryType: .none
            )]
        case .failure(let error):
            let retry = CPListItem(
                text: "Couldn't load scores",
                detailText: error.localizedDescription,
                image: nil,
                accessoryImage: nil,
                accessoryType: .disclosureIndicator
            )
            retry.handler = { [weak self] _, completion in
                completion()
                self?.interfaceController?.popTemplate(animated: false, completion: nil)
                self?.showGames(for: league)
            }
            items = [retry]
        }
        let section = CPListSection(items: items, header: header, sectionIndexTitle: nil)
        return CPListTemplate(title: league.title, sections: [section])
    }

    private func moreItemIfNeeded(
        for league: League,
        result: Result<[GameSummary], Error>,
        page: Int,
        end: Int,
        total: Int
    ) -> [CPListItem] {
        guard end < total else { return [] }
        let more = CPListItem(
            text: "More games (\(total - end) more)",
            detailText: nil,
            image: nil,
            accessoryImage: nil,
            accessoryType: .disclosureIndicator
        )
        more.handler = { [weak self] _, completion in
            completion()
            guard let self else { return }
            interfaceController?.pushTemplate(
                gamesTemplate(for: league, result: result, page: page + 1),
                animated: true,
                completion: nil
            )
        }
        return [more]
    }
}
