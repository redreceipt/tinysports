import Foundation

@MainActor
final class TeamCatalogStore: ObservableObject {
    @Published private(set) var catalogs: [League: [TeamOption]] = [:]

    private var loadTask: Task<Void, Never>?

    func teams(for league: League) -> [TeamOption]? {
        catalogs[league]
    }

    func load(service: any TeamsFetching) async {
        if !catalogs.isEmpty { return }
        if let loadTask {
            await loadTask.value
            return
        }
        let task = Task { await fetchAll(service: service) }
        loadTask = task
        await task.value
        loadTask = nil
    }

    private func fetchAll(service: any TeamsFetching) async {
        var loaded: [League: [TeamOption]] = [:]
        await withTaskGroup(of: (League, [TeamOption]?).self) { group in
            for league in League.allCases {
                group.addTask {
                    do {
                        let response = try await service.fetchTeams(for: league)
                        return (league, response.teams)
                    } catch {
                        return (league, nil)
                    }
                }
            }
            for await (league, teams) in group {
                if let teams {
                    loaded[league] = teams
                }
            }
        }
        if !loaded.isEmpty {
            catalogs = loaded
        }
    }
}
