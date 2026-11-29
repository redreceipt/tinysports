import CloudKit
import SwiftUI

struct CloudSettingsDocument: Codable, Equatable {
    struct Favorite: Codable, Equatable {
        let league: League
        let teamID: String
        let name: String?
        var id: String { "\(league.rawValue):\(teamID)" }
    }

    struct Revision<Value: Codable & Equatable>: Codable, Equatable {
        let value: Value?
        let editedAt: Date
        let device: String

        func newer(than other: Self) -> Bool {
            if editedAt != other.editedAt { return editedAt > other.editedAt }
            // A deletion wins a same-time tie. Device IDs break other ties.
            if (value == nil) != (other.value == nil) { return value == nil }
            return device > other.device
        }
    }

    struct Pin: Codable, Equatable {
        let league: League
        let game: GameSummary
    }

    var favorites: [String: Revision<Favorite>] = [:]
    var pins: [String: Revision<Pin>] = [:]
    var league: Revision<League>?

    func merged(with remote: Self) -> Self {
        var merged = self
        merged.favorites.merge(remote.favorites) { current, incoming in
            incoming.newer(than: current) ? incoming : current
        }
        merged.pins.merge(remote.pins) { current, incoming in
            incoming.newer(than: current) ? incoming : current
        }
        if let incoming = remote.league, league.map({ incoming.newer(than: $0) }) ?? true {
            merged.league = incoming
        }
        return merged
    }

    var activePins: [Pin] {
        pins.sorted {
            if $0.value.editedAt != $1.value.editedAt {
                return $0.value.editedAt > $1.value.editedAt
            }
            return $0.key < $1.key
        }.compactMap(\.value.value)
    }
}

@MainActor
private final class CloudSettingsSync: ObservableObject {
    private static let identifier = "iCloud.com.redreceipt.tinysports"
    private static let cachedAccountKey = "cloudSettings.lastAccount.v1"
    private static let cachePrefix = "cloudSettings.document.v1."
    private static let localDeviceKey = "cloudSettings.device.v1"
    private static let recordID = CKRecord.ID(recordName: "scoreboard-settings-v1")

    private let defaults: UserDefaults
    private let device: String
    private lazy var container = CKContainer(identifier: Self.identifier)
    private var cachedAccount: String?
    private var document: CloudSettingsDocument
    private var lastRevisionDate: Date
    private var isSyncing = false
    private var hasQueuedSync = false
    private var isForeground = false
    private var scheduledSync: Task<Void, Never>?
    private weak var favorites: FavoritesStore?
    private weak var scores: ScoresStore?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        device = defaults.string(forKey: Self.localDeviceKey) ?? UUID().uuidString
        defaults.set(device, forKey: Self.localDeviceKey)
        let account = defaults.string(forKey: Self.cachedAccountKey)
        cachedAccount = account
        document = Self.load(defaults, account: account)
        lastRevisionDate = Self.latestRevision(in: document)
    }

    func connect(favorites: FavoritesStore, scores: ScoresStore) {
        if self.favorites === favorites, self.scores === scores { return }
        self.favorites = favorites
        self.scores = scores
        if cachedAccount == nil {
            seedCurrentPreferences(favorites, scores: scores)
        }
        favorites.onCloudFavoriteChange = { [weak self] league, id, name, selected in
            self?.setFavorite(league: league, id: id, name: name, selected: selected)
        }
        scores.onCloudPinChange = { [weak self] game, league, selected in
            self?.setPin(game, league: league, selected: selected)
        }
        scores.onCloudLeagueChange = { [weak self] league in
            guard let self else { return }
            self.document.league = self.revision(league)
            self.saveLocalAndScheduleSync()
        }
    }

    func setForeground(_ active: Bool) {
        isForeground = active
        if active {
            scheduleSync()
        } else {
            scheduledSync?.cancel()
        }
    }

    func pollWhileForeground() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                return
            }
            if isForeground { scheduleSync() }
        }
    }

    func scheduleSync() {
        guard isForeground else { return }
        if isSyncing {
            hasQueuedSync = true
            return
        }
        scheduledSync?.cancel()
        scheduledSync = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(450))
                await self?.synchronize()
            } catch { return }
        }
    }

    private func synchronize() async {
        guard isForeground, !isSyncing else { return }
        isSyncing = true
        defer {
            isSyncing = false
            if hasQueuedSync {
                hasQueuedSync = false
                scheduleSync()
            }
        }

        do {
            guard try await container.accountStatus() == .available else { return }
            try Task.checkCancellation()
            let identity = try await container.userRecordID().recordName
            let database = container.privateCloudDatabase
            for _ in 0 ..< 3 {
                try Task.checkCancellation()
                let record = try await fetchRecord(from: database)
                let remote = try decode(record)
                // Never apply or upload a snapshot fetched under an account that just changed.
                guard try await container.userRecordID().recordName == identity else {
                    hasQueuedSync = true
                    return
                }
                try Task.checkCancellation()
                adoptAccount(identity)
                let merged = document.merged(with: remote)
                document = merged
                lastRevisionDate = max(lastRevisionDate, Self.latestRevision(in: merged))
                persist()
                apply(merged)

                if merged == remote { return }
                let payload = try JSONEncoder().encode(merged)
                // Leave preferences usable locally if the document exceeds a conservative record budget.
                guard payload.count < 750_000 else { return }
                record["payload"] = payload as NSData
                do {
                    let result = try await database.modifyRecords(
                        saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true
                    )
                    if let saved = result.saveResults[Self.recordID] { _ = try saved.get() }
                    return
                } catch let error as CKError where error.code == .serverRecordChanged {
                    // Both devices edited independently; fetch the new change tag and merge entries again.
                    continue
                }
            }
        } catch {
            // Signed out, offline, or CloudKit unavailable: the local data remains usable.
        }
    }

    private func fetchRecord(from database: CKDatabase) async throws -> CKRecord {
        do {
            return try await database.record(for: Self.recordID)
        } catch let error as CKError where error.code == .unknownItem {
            return CKRecord(recordType: "ScoreboardSettings", recordID: Self.recordID)
        }
    }

    private func decode(_ record: CKRecord) throws -> CloudSettingsDocument {
        guard let payload = record["payload"] as? Data else { return CloudSettingsDocument() }
        return try JSONDecoder().decode(CloudSettingsDocument.self, from: payload)
    }

    private func adoptAccount(_ identity: String) {
        guard cachedAccount != identity else { return }
        // Keep the old account's pending snapshot in its own cache, not the new private database.
        if cachedAccount != nil {
            document = Self.load(defaults, account: identity)
            lastRevisionDate = Self.latestRevision(in: document)
        }
        cachedAccount = identity
        defaults.set(identity, forKey: Self.cachedAccountKey)
    }

    private func apply(_ merged: CloudSettingsDocument) {
        favorites?.applyCloudFavorites(merged.favorites.values.compactMap(\.value))
        scores?.applyCloudPins(merged.activePins.map { ScoresStore.PinnedGame(league: $0.league, game: $0.game) })
        scores?.applyCloudLeague(merged.league?.value)
    }

    private func seedCurrentPreferences(_ favorites: FavoritesStore, scores: ScoresStore) {
        // Migration uses an old timestamp so genuine changes or tombstones from another device win.
        let stamp = Date.distantPast
        for (league, ids) in favorites.selections {
            for id in ids {
                let item = CloudSettingsDocument.Favorite(league: league, teamID: id,
                    name: favorites.favoriteName(for: id, in: league))
                if document.favorites[item.id] == nil {
                    document.favorites[item.id] = .init(value: item, editedAt: stamp, device: device)
                }
            }
        }
        for pin in scores.pinnedGames where document.pins[pin.id] == nil {
            document.pins[pin.id] = .init(
                value: compactPin(pin.game, league: pin.league), editedAt: stamp, device: device
            )
        }
        if document.league == nil, defaults.string(forKey: "scores.selectedLeague") != nil {
            document.league = .init(value: scores.selectedLeague, editedAt: stamp, device: device)
        }
        persist()
    }

    private func setFavorite(league: League, id: String, name: String?, selected: Bool) {
        let item = CloudSettingsDocument.Favorite(league: league, teamID: id, name: name)
        document.favorites[item.id] = revision(selected ? item : nil)
        saveLocalAndScheduleSync()
    }

    private func setPin(_ game: GameSummary, league: League, selected: Bool) {
        let key = "\(league.rawValue):\(game.id)"
        document.pins[key] = revision(selected ? compactPin(game, league: league) : nil)
        saveLocalAndScheduleSync()
    }

    private func compactPin(_ game: GameSummary, league: League) -> CloudSettingsDocument.Pin {
        var snapshot = game
        snapshot.details = nil
        snapshot.excitement = nil
        return CloudSettingsDocument.Pin(league: league, game: snapshot)
    }

    private func revision<Value: Codable & Equatable>(_ value: Value?) -> CloudSettingsDocument.Revision<Value> {
        lastRevisionDate = max(Date(), lastRevisionDate.addingTimeInterval(0.001))
        return .init(value: value, editedAt: lastRevisionDate, device: device)
    }

    private func saveLocalAndScheduleSync() {
        persist()
        scheduleSync()
    }

    private func persist() {
        if let payload = try? JSONEncoder().encode(document) {
            defaults.set(payload, forKey: Self.cacheKey(account: cachedAccount))
        }
    }

    private static func cacheKey(account: String?) -> String {
        cachePrefix + (account ?? "pre-account")
    }

    private static func load(_ defaults: UserDefaults, account: String?) -> CloudSettingsDocument {
        guard let payload = defaults.data(forKey: cacheKey(account: account)),
              let document = try? JSONDecoder().decode(CloudSettingsDocument.self, from: payload) else {
            return CloudSettingsDocument()
        }
        return document
    }

    private static func latestRevision(in document: CloudSettingsDocument) -> Date {
        let favorites = document.favorites.values.map(\.editedAt).max() ?? .distantPast
        let pins = document.pins.values.map(\.editedAt).max() ?? .distantPast
        return max(favorites, pins, document.league?.editedAt ?? .distantPast)
    }
}

@MainActor
struct CloudSettingsSyncModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    private let favorites: FavoritesStore
    private let scores: ScoresStore
    @StateObject private var sync = CloudSettingsSync()

    init(favorites: FavoritesStore, scores: ScoresStore) {
        self.favorites = favorites
        self.scores = scores
    }

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                sync.connect(favorites: favorites, scores: scores)
                sync.setForeground(scenePhase == .active)
                if scenePhase == .active { await sync.pollWhileForeground() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
                sync.scheduleSync()
            }
    }
}
