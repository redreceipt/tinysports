import SwiftUI

@main
struct TinySportsPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            PhoneScoreboard(service: RemoteScoresService(baseURL: AppConfiguration.apiBaseURL))
                .tint(BrandPalette.accent)
        }
    }
}

private enum ScoreDay: Int, CaseIterable, Identifiable {
    case live = 1
    case today = 0
    case yesterday = -1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .live: return "Live"
        case .today: return "Today"
        case .yesterday: return "Yesterday"
        }
    }
}

private struct ScoreSelection: Equatable {
    var league: League = .nfl
    var day: ScoreDay = .live
}

private struct PhoneScoreboard: View {
    let service: any ScoresFetching
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = ScoreSelection()
    @State private var state: LoadState = .loading
    @State private var requestID: UUID?

    private enum LoadState {
        case loading
        case loaded([GameSummary])
        case failed(ScoreFetchFailure)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Day", selection: $selection.day) {
                    ForEach(ScoreDay.allCases) { day in
                        Text(day.title).tag(day)
                    }
                }
                .pickerStyle(.segmented)
                .padding()
                scoreboard
            }
            .navigationTitle("TinySports")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("League", selection: $selection.league) {
                        ForEach(League.allCases) { league in
                            Text(league.title).tag(league)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .task(id: selection) {
            await reload(showLoading: true)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(45))
                } catch {
                    return
                }
                if selection.day == .live, requestID == nil {
                    await reload()
                }
            }
        }
    }

    @ViewBuilder
    private var scoreboard: some View {
        switch state {
        case .loading:
            ProgressView("Loading scores…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let games):
            List(games) { game in
                GameScoreRow(game: game, isFight: selection.league == .ufc)
            }
            .listStyle(.plain)
            .overlay {
                if games.isEmpty {
                    ContentUnavailableView(
                        selection.day == .live ? "No Live Games" : "No Games",
                        systemImage: "sportscourt",
                        description: Text("Try another league or day.")
                    )
                    .allowsHitTesting(false)
                }
            }
            .refreshable { await reload() }
        case .failed(let failure):
            ContentUnavailableView {
                Label(failure.title, systemImage: "wifi.exclamationmark")
            } description: {
                Text(failure == .noInternet ? "Check your iPhone’s connection and try again." : failure.message)
            } actions: {
                Button("Try Again") { Task { await reload(showLoading: true) } }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    @MainActor
    private func reload(showLoading: Bool = false) async {
        let requested = selection
        let id = UUID()
        requestID = id
        defer {
            if requestID == id { requestID = nil }
        }
        if showLoading { state = .loading }

        do {
            let offset = requested.day == .yesterday ? -1 : 0
            let response = try await service.fetchScores(for: requested.league, dayOffset: offset)
            guard !Task.isCancelled, selection == requested, requestID == id else { return }
            state = .loaded(requested.day == .live ? response.games.filter { $0.status == .live } : response.games)
        } catch {
            guard !Task.isCancelled, selection == requested, requestID == id else { return }
            state = .failed(ScoreFetchFailure(error))
        }
    }
}

private struct GameScoreRow: View {
    let game: GameSummary
    let isFight: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(game.statusText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(game.status == .live ? BrandPalette.live : Color.secondary)
            teamLine(game.awayTeam)
            teamLine(game.homeTeam)
            if isFight, let result = game.details?.result {
                Text(result).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func teamLine(_ team: TeamScore) -> some View {
        HStack {
            Text(team.name)
            Spacer()
            if !isFight, game.status != .scheduled {
                Text(team.score, format: .number)
                    .font(.headline.monospacedDigit())
            }
        }
    }
}
