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

            if details.situation != nil || details.lastPlay != nil {
                Section("Now") {
                    VStack(alignment: .leading, spacing: 4) {
                        if let situation = details.situation {
                            Text(situation)
                                .font(.footnote.weight(.semibold))
                        }

                        if let lastPlay = details.lastPlay {
                            Text(lastPlay)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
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
                infoRow(league == .ufc ? "Card start" : "Start",
                        game.startTime.formatted(.dateTime.weekday(.abbreviated).month().day().hour().minute()))
                infoRow("Event", details.event)
                infoRow("Series", details.series)
                infoRow("Venue", [details.venue, details.location].compactMap { $0 }.joined(separator: "\n"))
                infoRow("TV", details.broadcast)
                infoRow("Line", details.odds)
            }
        }
        .navigationTitle(league.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var leadersTitle: String {
        switch (league, game.status) {
        case (.mlb, .scheduled): return "Probable Pitchers"
        case (.mlb, _): return "Pitchers"
        case (_, .scheduled): return "Season Leaders"
        default: return "Leaders"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                if let note = details.note {
                    Text(note)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(statusText)
                    .font(.caption2.monospaced())
                    .foregroundStyle(game.status == .live ? BrandPalette.accent : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            competitorRow(game.awayTeam, opponent: game.homeTeam)
            competitorRow(game.homeTeam, opponent: game.awayTeam)

            if let result = details.result {
                Text(result)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BrandPalette.accent)
            }
        }
        .padding(.vertical, 2)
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

    private func competitorRow(_ team: TeamScore, opponent: TeamScore) -> some View {
        let isUFC = league == .ufc
        // UFC has no scores, so the winner flag decides emphasis; teams use the score.
        let isTrailing = game.status != .scheduled && (isUFC ? team.winner == false : team.score < opponent.score)

        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if let rank = team.rank {
                        Text("\(rank)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text(isUFC ? team.name : team.abbreviation)
                        .font(isUFC ? .headline : .headline.monospaced())
                        .lineLimit(1)
                        .minimumScaleFactor(isUFC ? 0.7 : 1)

                    if isUFC, game.status == .final, team.winner == true {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(BrandPalette.accent)
                    }

                    if !isUFC, let record = team.record {
                        Text(record)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(isUFC ? team.record ?? "" : team.name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Spacer(minLength: 4)

            if !isUFC, game.status != .scheduled {
                Text("\(team.score)")
                    .font(.title2.monospacedDigit().weight(.semibold))
            }
        }
        .foregroundStyle(isTrailing ? .secondary : .primary)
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
