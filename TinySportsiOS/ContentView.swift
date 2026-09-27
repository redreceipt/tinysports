import SwiftUI

// iPhone companion for the CarPlay MVP: same today's-scores data the CarPlay
// scene shows, so the full path is verifiable without a car.
struct ContentView: View {
    let service: any ScoresFetching

    @State private var league: League = .nfl
    @State private var games: [GameSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack {
                Picker("League", selection: $league) {
                    ForEach(League.allCases) { league in
                        Text(league.title).tag(league)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                if isLoading, games.isEmpty {
                    ProgressView("Loading scores")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, games.isEmpty {
                    ContentUnavailableView {
                        Label("Scores Unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try Again") {
                            Task { await load() }
                        }
                    }
                } else if games.isEmpty {
                    Text("No games today")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(games) { game in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(CarPlayText.title(for: game))
                                .font(.headline)
                            Text(CarPlayText.detail(for: game))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("TinySports")
        }
        .task(id: league) {
            await load()
        }
    }

    private func load() async {
        let requested = league
        isLoading = true
        errorMessage = nil
        defer { if requested == league { isLoading = false } }
        do {
            let response = try await service.fetchScores(for: requested, dayOffset: 0)
            try Task.checkCancellation()
            guard requested == league else { return }
            games = response.games.sorted { $0.startTime < $1.startTime }
        } catch is CancellationError {
            return
        } catch {
            guard requested == league else { return }
            games = []
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ContentView(service: PreviewScoresService())
}
