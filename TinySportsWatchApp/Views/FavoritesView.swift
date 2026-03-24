import SwiftUI

struct FavoritesView: View {
    @ObservedObject var scoresStore: ScoresStore
    @ObservedObject var favoritesStore: FavoritesStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(League.allCases) { league in
                        Button {
                            scoresStore.selectedLeague = league
                        } label: {
                            Text(league.title)
                                .font(.footnote.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(scoresStore.selectedLeague == league ? Color.accentColor : Color.gray.opacity(0.2))
                                .foregroundStyle(scoresStore.selectedLeague == league ? Color.white : Color.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 4)

                Text("Favorite Teams")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(TeamCatalog.teams(for: scoresStore.selectedLeague)) { team in
                    Button {
                        favoritesStore.toggle(teamID: team.id, in: scoresStore.selectedLeague)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(team.id)
                                    .font(.headline)
                                Text(team.name)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: favoritesStore.isFavorite(teamID: team.id, in: scoresStore.selectedLeague) ? "star.fill" : "star")
                                .foregroundStyle(.yellow)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }
}
