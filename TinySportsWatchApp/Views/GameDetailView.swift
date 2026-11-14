import SwiftUI

struct GameDetailView: View {
    let game: GameSummary
    let league: League

    private var details: GameDetails { game.details ?? GameDetails() }

    var body: some View {
        List {
            Section {
                header
            }

            if league != .ufc, hasLinescores {
                Section("Box Score") {
                    linescoreGrid
                }
            }

            if game.status == .live,
               details.situation != nil || details.lastPlay != nil || details.homeWinProbability != nil {
                Section("Now") {
                    VStack(alignment: .leading, spacing: 4) {
                        if let situation = details.situation {
                            Text(situation)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(details.redZone == true ? BrandPalette.live : .primary)
                        }

                        if let lastPlay = details.lastPlay {
                            Text(lastPlay)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if let drive = details.drive {
                            Text("Drive: \(drive)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if let winChance = favorite(details.homeWinProbability) {
                            Text("\(winChance) to win")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(BrandPalette.accent)
                        }
                    }
                }
            }

            if let leaders = details.leaders, !leaders.isEmpty {
                Section(leadersTitle) {
                    ForEach(leaders, id: \.self, content: leaderRow)
                }
            }

            if let headline = details.headline {
                Section("Recap") {
                    Text(headline)
                        .font(.footnote)
                }
            }

            Section("Info") {
                // Full names live here so the scoreboard header stays abbreviations only.
                if league != .ufc {
                    infoRow("Matchup", "\(game.awayTeam.name) at \(game.homeTeam.name)")
                }
                infoRow(league == .ufc ? "Card start" : "Start",
                        game.startTime.formatted(.dateTime.weekday(.abbreviated).month().day().hour().minute()))
                infoRow("Event", details.event)
                infoRow("Series", details.series)
                infoRow("Venue", [details.venue, details.location].compactMap { $0 }.joined(separator: "\n"))
                infoRow("TV", details.broadcast)
                infoRow("Line", details.odds)
                infoRow("Kalshi", favorite(details.marketHomeWinProbability))
            }
        }
        .navigationTitle(league.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func favorite(_ homeWinProbability: Double?) -> String? {
        guard let home = homeWinProbability else { return nil }
        let (team, chance) = home >= 0.5 ? (game.homeTeam, home) : (game.awayTeam, 1 - home)
        return "\(team.abbreviation) \(Int((chance * 100).rounded()))%"
    }

    private var leadersTitle: String {
        switch (league, game.status) {
        case (.mlb, .scheduled): return "Probable Pitchers"
        case (.mlb, _): return "Pitchers"
        case (_, .scheduled): return "Season Leaders"
        default: return "Leaders"
        }
    }

    @ViewBuilder
    private var header: some View {
        if league == .ufc {
            VStack(alignment: .leading, spacing: 6) {
                if let note = details.note {
                    Text(note)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                status
                competitorRow(game.awayTeam, opponent: game.homeTeam)
                competitorRow(game.homeTeam, opponent: game.awayTeam)
                result
            }
            .padding(.vertical, 2)
        } else {
            // The brand guide's single-game scoreboard: giant amber scores, team underneath.
            VStack(spacing: 4) {
                if let note = details.note {
                    Text(note)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                HStack(alignment: .top, spacing: 4) {
                    scoreColumn(game.awayTeam, opponent: game.homeTeam)
                    scoreColumn(game.homeTeam, opponent: game.awayTeam)
                }
                status
                result
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    private var status: some View {
        Text(statusText)
            .font(.footnote.weight(.semibold).width(.condensed).monospacedDigit())
            .foregroundStyle(statusColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var statusColor: Color {
        switch game.status {
        case .live: return BrandPalette.live
        case .scheduled: return .primary
        case .final: return .secondary
        }
    }

    @ViewBuilder
    private var result: some View {
        if let result = details.result {
            Text(result)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BrandPalette.accent)
                .multilineTextAlignment(league == .ufc ? .leading : .center)
        }
    }

    private func scoreColumn(_ team: TeamScore, opponent: TeamScore) -> some View {
        // Only a final result dims the loser; live scores stay amber like the stadium board.
        let lost = game.status == .final && team.score < opponent.score

        return VStack(spacing: 0) {
            if game.status != .scheduled {
                Text("\(team.score)")
                    .font(.scoreboard(size: 44))
                    .foregroundStyle(lost ? AnyShapeStyle(.secondary) : AnyShapeStyle(BrandPalette.accent))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(team.score)))
                    .animation(.snappy, value: team.score)
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if let rank = team.rank {
                    Text("\(rank)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(team.abbreviation)
                    .font((game.status == .scheduled ? Font.title2 : .headline).weight(.bold).width(.condensed))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            if let record = team.record {
                Text(record)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statusText: String {
        switch game.status {
        case .scheduled:
            // UFC bouts share the card start time, so it is shown under Info instead.
            return league == .ufc ? GameStatus.scheduled.label : game.statusText
        case .live, .final:
            return game.displayClock.isEmpty ? game.statusText : game.displayClock
        }
    }

    /// UFC header rows: no scores, so the winner flag decides emphasis.
    private func competitorRow(_ fighter: TeamScore, opponent: TeamScore) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(fighter.name)
                    .font(.headline.width(.condensed))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if let record = fighter.record {
                    Text(record)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if game.status == .final, fighter.winner == true {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(BrandPalette.win)
            }
        }
        .foregroundStyle(game.status != .scheduled && fighter.winner == false ? .secondary : .primary)
    }

    private var hasLinescores: Bool {
        !(game.awayTeam.linescores ?? []).isEmpty || !(game.homeTeam.linescores ?? []).isEmpty
    }

    @ViewBuilder
    private var linescoreGrid: some View {
        let periodCount = max(game.awayTeam.linescores?.count ?? 0, game.homeTeam.linescores?.count ?? 0)
        let periods = (0 ..< periodCount).map(periodLabel)
        let innings = { (team: TeamScore) -> [String] in
            let lines = team.linescores ?? []
            // Home teams skip the bottom of the 9th when already ahead.
            return (0 ..< periodCount).map { $0 < lines.count ? lines[$0] : (game.status == .final ? "X" : "") }
        }

        if league == .mlb, game.awayTeam.hits != nil {
            // R/H/E get their own grid so nine innings fit the watch width.
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    scoreGrid(periods, emphasizedFrom: periodCount, cells: innings)
                }
                scoreGrid(["R", "H", "E"], emphasizedFrom: 0) { team in
                    ["\(team.score)", team.hits.map(String.init) ?? "", team.errors.map(String.init) ?? ""]
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                scoreGrid(periods + ["T"], emphasizedFrom: periodCount) { team in
                    innings(team) + ["\(team.score)"]
                }
            }
        }
    }

    private func scoreGrid(
        _ headers: [String],
        emphasizedFrom: Int,
        cells: @escaping (TeamScore) -> [String]
    ) -> some View {
        Grid(horizontalSpacing: 5, verticalSpacing: 3) {
            GridRow {
                Text("")
                ForEach(headers.indices, id: \.self) { Text(headers[$0]) }
            }
            .foregroundStyle(.secondary)

            ForEach([game.awayTeam, game.homeTeam]) { team in
                GridRow {
                    Text(team.abbreviation)
                        .gridColumnAlignment(.leading)
                    let values = cells(team)
                    ForEach(values.indices, id: \.self) { index in
                        Text(values[index])
                            .fontWeight(index >= emphasizedFrom ? .semibold : nil)
                            .foregroundStyle(index >= emphasizedFrom ? .primary : .secondary)
                    }
                }
            }
        }
        .font(.caption2.monospacedDigit())
    }

    private func periodLabel(_ index: Int) -> String {
        let regulation = league == .cbb ? 2 : 4
        guard league != .mlb, index >= regulation else { return "\(index + 1)" }

        let overtime = index - regulation + 1
        return overtime == 1 ? "OT" : "\(overtime)OT"
    }

    private func leaderRow(_ leader: GameLeader) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(leader.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(BrandPalette.accent)
            Text(leader.name)
                .font(.footnote.weight(.semibold))
            Text(leader.detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func infoRow(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.footnote)
            }
        }
    }
}
