import SwiftUI
import WidgetKit

struct ContentView: View {
    let service: any ScoresFetching
    @AppStorage("scores.selectedLeague") private var league: League = .nfl
    @State private var followedGame = FollowedGameStorage.shared.selection
    @State private var followError: String?
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var liveActivity = GameLiveActivityStore()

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

                if let game = followedGame?.game {
                    HStack {
                        Text("Following \(game.awayTeam.abbreviation) · \(game.homeTeam.abbreviation)")
                            .font(.caption)
                        Spacer()
                        Button("Stop following") { follow(nil) }
                    }
                    .padding(.horizontal)
                }
                if #available(iOS 18.0, *), followedGame != nil {
                    Button(liveActivity.isRequested ? "Stop Live Activity" : "Start Live Activity") {
                        liveActivity.isRequested.toggle()
                    }
                    .accessibilityIdentifier("toggleLiveActivity")
                    Text("Updates only while TinySports is open. Background delivery is not connected.")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                if let message = liveActivity.message {
                    Text(message).font(.caption)
                }
                if let followError {
                    Text(followError).font(.caption).foregroundStyle(.red)
                }
                TodayScoresView(league: league, service: service, followedGame: followedGame, onFollow: follow)
                    .id(league)
            }
            .navigationTitle("TinySports")
            .task(id: "\(scenePhase)-\(followedGame?.id ?? "")-\(liveActivity.isRequested)") {
                await liveActivity.run(selected: followedGame, active: scenePhase == .active, service: service)
            }
        }
    }

    private func follow(_ game: FollowedGame?) {
        do {
            try FollowedGameStorage.shared.select(game)
            followedGame = game
            followError = nil
            WidgetCenter.shared.reloadTimelines(ofKind: FollowedGameStorage.widgetKind)
        } catch {
            followError = "Couldn't save your followed game. Please try again."
        }
    }
}

private struct TodayScoresView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: TodayScoresStore
    @State private var retryCount = 0
    let followedGame: FollowedGame?
    let onFollow: (FollowedGame?) -> Void

    init(
        league: League, service: any ScoresFetching,
        followedGame: FollowedGame?, onFollow: @escaping (FollowedGame?) -> Void
    ) {
        _store = StateObject(wrappedValue: TodayScoresStore(league: league, service: service))
        self.followedGame = followedGame
        self.onFollow = onFollow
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
            let isFollowed = followedGame?.league == store.league && followedGame?.game.id == game.id
            Button(isFollowed ? "Unfollow game" : "Follow game", systemImage: isFollowed ? "star.fill" : "star") {
                guard let scoreboard = store.scoreboard else { return }
                onFollow(isFollowed ? nil : FollowedGame(
                    league: store.league, game: game, scoreboardDay: store.scoreboardDay,
                    updatedAt: scoreboard.updatedAt
                ))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(isFollowed ? "Unfollow" : "Follow") \(game.awayTeam.name) vs \(game.homeTeam.name)")
            .accessibilityIdentifier("follow-\(game.id)")
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    ContentView(service: PreviewScoresService())
}
