import CryptoKit
import Foundation
import PuzzleCore

/// The old save has no Apple-account provenance or trusted economy history. This imports a
/// deliberately narrow history subset only after the owner confirms it belongs to this
/// account. The exact original player blob is never modified, erased or uploaded.
@MainActor
enum CanonicalLegacyImport {
    struct Eligible {
        let fingerprint: Data
        let progress: SaveData
    }

    enum Source {
        case fresh
        case eligible(Eligible)
        case blocked(String)
    }

    static func inspect(defaults: UserDefaults = .standard) -> Source {
        // Never consult an active save key, Dev snapshot, UI-test sample or Watch container.
        let arguments = ProcessInfo.processInfo.arguments
        guard !arguments.contains(where: { $0.hasPrefix("-sample") || $0.hasPrefix("-replay") || $0 == "-dev-mode" ||
            $0 == "-reset-test-store" || $0 == "-player-seed" }) else {
            return .blocked("Test or sample progress cannot be imported.")
        }
        let object = defaults.object(forKey: ProgressStore.playerSaveKey)
        guard object != nil else { return .fresh }
        guard let bytes = object as? Data, bytes.count <= 20 * 1024 * 1024,
              let saved = try? JSONDecoder().decode(SaveData.self, from: bytes) else {
            return .blocked("The existing player save cannot be safely read.")
        }
        // A regular player key can still contain Test Store purchases. Do not treat
        // mock ownership as real or transplant any progress whose provenance is suspect.
        let owned = defaults.object(forKey: "logiverse.test-purchases")
        let pending = defaults.object(forKey: "logiverse.test-photon-receipts")
        let hasMock = (owned != nil && (owned as? [String])?.isEmpty != true) ||
            defaults.bool(forKey: "logiverse.test-annual-earned") ||
            (pending != nil && ((pending as? Data).flatMap { try? JSONDecoder().decode([MockPhotonReceipt].self, from: $0) }?.isEmpty != true)) ||
            !(saved.creditedPhotonReceipts ?? []).isEmpty ||
            (saved.tokens?.purchased ?? 0) > 0 || saved.tokens?.plan == .infinity ||
            !(saved.dailyPrecleared ?? [:]).values.allSatisfy { $0.isEmpty }
        guard !hasMock, saved.canonicalConfirmedAt == nil, saved.canonicalAttemptIDs == nil,
              saved.canonicalHintOpenAttempts == nil, saved.canonicalTimeZoneID == nil, saved.canonicalLeagueScores == nil, saved.canonicalLeagueSettlementProofs == nil, saved.canonicalLeagueExpiredProofs == nil, saved.canonicalTinyPractice == nil, saved.canonicalMockCommerce == nil else {
            return .blocked("This save has test purchase or unsupported online provenance. It will stay on this device.")
        }
        // A seed/settings-only first launch is also verified empty. Any played or
        // ambiguous history requires explicit confirmation, never an automatic reset.
        if clearlyNew(saved) { return .fresh }
        guard let clean = sanitized(saved) else { return .blocked("The player history is not valid for this version.") }
        return .eligible(Eligible(fingerprint: Data(SHA256.hash(data: bytes)), progress: clean))
    }

    private static func clearlyNew(_ saved: SaveData) -> Bool {
        saved.stats.isEmpty && saved.dailyCompleted.isEmpty && saved.inProgress.isEmpty &&
        saved.recentIDs.isEmpty && (saved.hiddenFromContinue ?? []).isEmpty &&
        (saved.packsSolved ?? [:]).isEmpty && (saved.dailySolvedOn ?? [:]).isEmpty &&
        (saved.dailyStarOn ?? [:]).isEmpty && (saved.keyedLevels ?? []).isEmpty &&
        (saved.journeysFlown ?? []).isEmpty && (saved.attemptedFixedPuzzles ?? []).isEmpty &&
        (saved.paidSessionIDs ?? []).isEmpty && (saved.freeAttemptsUsed ?? [:]).isEmpty &&
        (saved.dailyAssisted ?? []).isEmpty && (saved.achievements == nil || saved.achievements == AchievementProgress()) &&
        saved.league == nil && saved.expeditionCosmosHistory == nil && saved.expeditionLocation == nil &&
        (saved.rewardedVoyages ?? []).isEmpty && (saved.journeyHonors ?? [:]).isEmpty && saved.latestVoyageStart == nil &&
        (saved.expeditionCosmosLocations ?? [:]).isEmpty && (saved.rulesSeen ?? []).isEmpty &&
        (saved.tokens.map { $0.plan == .standard && $0.stored == $0.capacity && $0.reserve == 0 && $0.leagueBonus == 0 } ?? true)
    }

    /// Preserve the exact source in a distinct local archive before either explicit choice.
    /// Never overwrite an existing archived blob, and never include it in canonical state.
    static func archiveOriginal(in directory: URL, defaults: UserDefaults = .standard) throws {
        guard let original = defaults.data(forKey: ProgressStore.playerSaveKey) else { return }
        let name = SHA256.hash(data: original).map { String(format: "%02x", Int($0)) }.joined()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(name + ".legacy")
        if FileManager.default.fileExists(atPath: destination.path) {
            guard try Data(contentsOf: destination) == original else { throw CanonicalSyncError.malformedState }
        } else {
            try original.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Copy only ordinary mastery and contiguous free World collection history. No raw
    /// sessions, timestamps/best times, league/ranking, rewards, dailies/streak eligibility,
    /// purchased/earned Vault, keys, journey, achievements or generated Cosmos history.
    /// Even legitimate legacy reward state is unverified; the old local source remains intact.
    static func sanitized(_ saved: SaveData) -> SaveData? {
        var clean = SaveData()
        clean.playerSeed = saved.playerSeed
        for (kind, stats) in saved.stats {
            guard stats.started >= 0, stats.solved >= 0, stats.started >= stats.solved,
                  stats.solved <= 1_000_000, stats.totalTime.isFinite, stats.totalTime >= 0,
                  stats.bestTimes.values.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
            var mastery: [Difficulty: DifficultyStats] = [:]
            for (difficulty, old) in stats.byDifficulty ?? [:] {
                guard old.solved >= 0, old.solved <= stats.solved,
                      old.unaided >= 0, old.unaided <= old.solved,
                      old.totalTime.isFinite, old.totalTime >= 0 else { return nil }
                if old.solved > 0 { mastery[difficulty] = DifficultyStats(solved: 1) }
            }
            // Older records used a best-time index as mastery. Carry only one completion,
            // not the old unverified timing, speed achievement or statistical total.
            for difficulty in stats.bestTimes.keys where stats.solved > 0 {
                mastery[difficulty] = DifficultyStats(solved: 1)
            }
            if !mastery.isEmpty {
                clean.stats[kind] = KindStats(started: mastery.count, solved: mastery.count, byDifficulty: mastery)
            }
        }
        let old = saved.packsSolved ?? [:]
        guard old.count <= 10_000 else { return nil }
        var solved: [String: Set<Int>] = [:]
        for base in PackCatalog.bundled.packs {
            // No skipping a preceding collection or an unfinished level. Only ids from
            // the actual bundled free World catalog, not paid Expedition systems.
            for cycle in 0...min(old.count, 1000) {
                guard let pack = PackCatalog.bundled.collection(baseID: base.id, cycle: cycle),
                      let levels = old[pack.id], !levels.isEmpty else { break }
                guard levels.allSatisfy({ pack.levels.indices.contains($0) }) else { return nil }
                let contiguous = Set(pack.levels.prefix(while: { levels.contains($0.ref.index) }).map(\.ref.index))
                if !contiguous.isEmpty { solved[pack.id] = contiguous }
                if contiguous.count != pack.levels.count { break }
            }
        }
        // Preserve only the ordinary introductory curated star system, not a previously
        // paid/test-unlocked system or a Voyage whose reward cannot be established.
        let curated = ExpeditionCosmos(id: .curated)
        if let first = curated.systems.first {
            let free = AccessPolicy(entitlements: .none)
            if free.access(to: first).isPlayable {
                for kind in first.kinds {
                    let id = curated.packID(for: kind)
                    guard let levels = old[id] else { continue }
                    let valid = curated.siteDifficulties(for: kind).indices
                    guard levels.allSatisfy({ valid.contains($0) }) else { return nil }
                    let prefix = Set(valid.prefix(while: levels.contains))
                    if !prefix.isEmpty { solved[id] = prefix }
                }
            }
        }
        clean.packsSolved = solved.isEmpty ? nil : solved
        return clean
    }

    static func candidate(scope: CanonicalScope, date: Date, eligible: Eligible?) throws -> CanonicalState {
        guard date.timeIntervalSinceReferenceDate.isFinite else { throw CanonicalSyncError.invalidIntent }
        var save = eligible?.progress ?? SaveData()
        save.playerSeed = save.playerSeed ?? UInt64.random(in: 1...UInt64.max)
        save.canonicalTimeZoneID = TimeZone.current.identifier
        save.canonicalConfirmedAt = date
        // Standard initial grant, never copy old balances or replay old rewards.
        save.tokens = TokenBank(since: date, plan: .standard)
        // Avoid legacy catch-up minting achievements from ambiguous imported stats.
        save.achievements = AchievementProgress()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try CanonicalState(scope: scope, snapshot: encoder.encode(save),
                                  importedLegacyFingerprint: eligible?.fingerprint)
    }
}

/// A local, scope-independent claim file. The same legacy source cannot be confirmed into
/// a second account on this install, including after a crash or account switch mid-import.
/// The private CloudKit claim is also required and protects identical restored copies
/// across installations using the same Apple iCloud account.
actor CanonicalLegacyClaims {
    private let file: URL
    init(file: URL) { self.file = file }
    func canBind(fingerprint: Data, scope: CanonicalScope) throws -> Bool {
        let (source, scopeKey) = try keys(fingerprint: fingerprint, scope: scope)
        let known = try readClaims()[source]
        return known == nil || known == scopeKey
    }

    func bind(fingerprint: Data, scope: CanonicalScope) throws {
        let (source, scopeKey) = try keys(fingerprint: fingerprint, scope: scope)
        var claims = try readClaims()
        if let known = claims[source], known != scopeKey { throw CanonicalSyncError.wrongAccount }
        claims[source] = scopeKey
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(claims).write(to: file, options: .atomic)
    }

    private func readClaims() throws -> [String: String] {
        do { return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return [:] }
    }

    private func keys(fingerprint: Data, scope: CanonicalScope) throws -> (String, String) {
        guard fingerprint.count == 32, scope.isValid else { throw CanonicalSyncError.invalidIntent }
        let source = fingerprint.map { String(format: "%02x", Int($0)) }.joined()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let scopeKey = SHA256.hash(data: try encoder.encode(scope)).map { String(format: "%02x", Int($0)) }.joined()
        return (source, scopeKey)
    }
}
