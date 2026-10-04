import SwiftUI

struct ContentView: View {
    let service: any ScoresFetching
    @AppStorage("scores.selectedLeague") private var league: League = .nfl

    var body: some View {
        NavigationStack {
            VStack {
                Picker("League", selection: $league) {
                    ForEach(League.allCases) { league in
                        Text(league.title).tag(league)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("leaguePicker")

                TodayScoresView(league: league, service: service)
                    .id(league)
            }
            .navigationTitle("TinySports")
        }
    }
}

private struct TodayScoresView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: TodayScoresStore
    @State private var retryCount = 0

    init(league: League, service: any ScoresFetching) {
        _store = StateObject(wrappedValue: TodayScoresStore(league: league, service: service))
    }

    var body: some View {
        VStack {
            if let error = store.errorMessage {
                VStack(spacing: 8) {
                    Text(store.scoreboard == nil ? "Scores Unavailable" : "Scores may be out of date")
                        .font(.headline)
                    Text(error)
                        .font(.subheadline)
                    Button("Try Again") { retryCount += 1 }
                }
                .multilineTextAlignment(.center)
                .padding()
            }

            if let scoreboard = store.scoreboard {
                if scoreboard.games.isEmpty {
                    ContentUnavailableView("No games today", systemImage: "sportscourt")
                } else {
                    List(scoreboard.games.sorted { $0.startTime < $1.startTime }) { game in
                        gameRow(game)
                    }
                    .listStyle(.plain)
                }
                Text("Updated \(scoreboard.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom)
            } else if store.errorMessage == nil {
                ProgressView("Loading scores")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await store.run()
        }
        // Restart the one view-scoped task for retry; it also cancels on league
        // changes, backgrounding, and disappearance. No parallel refresh tasks.
        .id(retryCount)
    }

    private func gameRow(_ game: GameSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.league == .ufc && game.status == .scheduled ? "Scheduled" : game.statusText)
                .font(.caption)
                .foregroundStyle(game.status == .live ? .primary : .secondary)
            ForEach([game.awayTeam, game.homeTeam]) { team in
                HStack {
                    Text(team.name)
                    Spacer()
                    if store.league == .ufc {
                        if game.status == .final, team.winner == true {
                            Text("Winner").font(.caption)
                        }
                    } else if game.status != .scheduled {
                        Text(team.score, format: .number)
                            .monospacedDigit()
                            .bold()
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ContentView(service: PreviewScoresService())
}
