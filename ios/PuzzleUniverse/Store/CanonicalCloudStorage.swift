import CloudKit
import CryptoKit
import Foundation
import GameKit
import PuzzleCore
import UIKit

/// The transport is deliberately not constructed by the app yet. Signed iCloud/Game Center
/// capabilities, internal CloudKit schema, authenticated migration, domain reducer and Watch
/// handoff must be verified together before replacing the existing local store.
enum CanonicalCloudRollout {
    static let isEnabled = CanonicalOnlineRollout.isEnabled && DevMode.isCompiledIn
    /// Proposed isolated internal container; deliberately not registered/enabled by
    /// this source patch. The signed archive must provide this exact Info.plist value.
    static let internalContainerIdentifier = "iCloud.com.mohanpednekar.logiverse.canonical-internal"
}

@MainActor
final class CanonicalGameCenterIdentity {
    private var installed = false

    /// Call once from the native app lifecycle when the canonical rollout is enabled.
    /// The app supplies the currently visible controller presenter and a state observer.
    /// Existing ranking helpers must not overwrite this handler at activation.
    func authenticate(present: @escaping (UIViewController) -> Void,
                      changed: @escaping (String?) -> Void) {
        guard CanonicalCloudRollout.isEnabled, !installed else { return }
        installed = true
        GKLocalPlayer.local.authenticateHandler = { controller, _ in
            Task { @MainActor in
                if let controller { present(controller) }
                let player = GKLocalPlayer.local
                changed(Self.currentPlayerID())
            }
        }
    }

    static func currentPlayerID() -> String? {
        let player = GKLocalPlayer.local
        return player.isAuthenticated && player.scopedIDsArePersistent() && !player.gamePlayerID.isEmpty ? player.gamePlayerID : nil
    }
}

enum CanonicalCloudError: Error {
    case rolloutDisabled, accountUnavailable, changedAccount, notAcknowledged, invalidTransition, payloadTooLarge
}

/// Apple private custom record zone. One record contains the canonical state AND ledger;
/// CKRecord's change tag fences concurrent writers. A record snapshot is a CKAsset to avoid
/// inline-field limits. Never use changedKeys/allKeys or overwrite a remote conflict.
actor CloudKitCanonicalStorage: CanonicalStorage, CanonicalLegacyClaimStorage {
    private let container: CKContainer
    private let database: CKDatabase
    private let scope: CanonicalScope
    private let recordID: CKRecord.ID
    private let zoneID: CKRecordZone.ID
    private let claimOwner: Data
    // Refuse further commits safely when nearing a practical asset limit. Ledger archival is
    // a separate prerequisite; do not prune idempotency receipts to make a write succeed.
    private static let maxEncodedBytes = 20 * 1024 * 1024

    init(container: CKContainer, scope: CanonicalScope) throws {
        guard CanonicalCloudRollout.isEnabled else { throw CanonicalCloudError.rolloutDisabled }
        guard scope.isValid else { throw CanonicalSyncError.wrongAccount }
        self.container = container
        self.database = container.privateCloudDatabase
        self.scope = scope
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let owner = Data(SHA256.hash(data: try encoder.encode(scope)))
        let digest = owner.map { String(format: "%02x", Int($0)) }.joined()
        self.claimOwner = owner
        let zone = CKRecordZone.ID(zoneName: "LogiverseCanonicalV1", ownerName: CKCurrentUserDefaultName)
        self.zoneID = zone
        self.recordID = CKRecord.ID(recordName: "state-\(digest)", zoneID: zone)
    }

    /// Creation is separate from lookup; a missing/denied zone is not treated as a blank save.
    /// Run only in an approved first-import transaction after scope and provenance review.
    func prepareZoneForApprovedImport() async throws {
        try await checkIdentity()
        do { _ = try await database.recordZone(for: zoneID) }
        catch let error as CKError where error.code == .zoneNotFound {
            try await checkIdentity()
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }
        try await checkIdentity()
    }

    func load() async throws -> CanonicalRead? {
        try await checkIdentity()
        do {
            let record = try await database.record(for: recordID)
            try await checkIdentity()
            return try decode(record)
        } catch let error as CKError where error.code == .unknownItem {
            try await checkIdentity()
            return nil
        }
    }

    /// A real fresh server timestamp, not network reachability or local wall clock.
    /// The per-device probe does not change gameplay, currency, revision or writer. It must
    /// be supported by the private-zone schema before the dormant integration is enabled.
    func observeServerTime(deviceID: UUID) async throws -> Date {
        try await checkIdentity()
        let id = CKRecord.ID(recordName: recordID.recordName + "-clock-" + deviceID.uuidString, zoneID: zoneID)
        let record: CKRecord
        do { record = try await database.record(for: id) }
        catch let error as CKError where error.code == .unknownItem {
            record = CKRecord(recordType: "LogiverseCanonicalClockV1", recordID: id)
        }
        record["nonce"] = UUID().uuidString as NSString
        try await checkIdentity()
        let results = try await database.modifyRecords(saving: [record], deleting: [],
                                                       savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let result = results.saveResults[id], let date = try result.get().modificationDate else {
            throw CanonicalCloudError.notAcknowledged
        }
        try await checkIdentity()
        return date
    }

    private func legacyClaimID(_ fingerprint: Data) throws -> CKRecord.ID {
        guard fingerprint.count == 32 else { throw CanonicalSyncError.invalidIntent }
        let key = fingerprint.map { String(format: "%02x", Int($0)) }.joined()
        return CKRecord.ID(recordName: "legacy-" + key, zoneID: zoneID)
    }

    func loadLegacyClaimOwner(fingerprint: Data) async throws -> Data? {
        try await checkIdentity()
        let id = try legacyClaimID(fingerprint)
        do {
            let record = try await database.record(for: id)
            try await checkIdentity()
            guard record.recordID == id, record.recordType == "LogiverseLegacyClaimV1",
                  record.recordChangeTag != nil, let owner = record["ownerScope"] as? Data,
                  owner.count == 32 else { throw CanonicalCloudError.notAcknowledged }
            return owner
        } catch let error as CKError where error.code == .unknownItem {
            try await checkIdentity()
            return nil
        }
    }

    func canClaimLegacy(fingerprint: Data) async throws -> Bool {
        let owner = try await loadLegacyClaimOwner(fingerprint: fingerprint)
        return owner == nil || owner == claimOwner
    }

    /// Only called after the regular-player migration confirmation. Never fetch
    /// and modify an existing claim; first creation has no server change tag.
    func reserveLegacyClaim(fingerprint: Data) async throws {
        try await CanonicalLegacyClaimPolicy.reserve(fingerprint: fingerprint, owner: claimOwner, storage: self)
    }

    func insertLegacyClaim(fingerprint: Data, owner: Data) async throws {
        try await checkIdentity()
        guard owner == claimOwner else { throw CanonicalSyncError.wrongAccount }
        let id = try legacyClaimID(fingerprint)
        let record = CKRecord(recordType: "LogiverseLegacyClaimV1", recordID: id)
        record["ownerScope"] = owner as NSData
        let results = try await database.modifyRecords(saving: [record], deleting: [],
                                                       savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let result = results.saveResults[id] else { throw CanonicalCloudError.notAcknowledged }
        _ = try result.get()
        try await checkIdentity()
    }

    func compareAndSwap(expected: CanonicalRead?, replacing: CanonicalState) async throws -> CanonicalRead {
        try await checkIdentity()
        try replacing.validate(scope: scope)
        let record: CKRecord
        if let expected {
            let latestRecord = try await database.record(for: recordID)
            let latest = try decode(latestRecord)
            guard latest == expected else { throw CanonicalSyncError.staleRevision }
            try replacing.validateTransition(from: expected.state)
            if let receipt = replacing.receipts.first(where: { expected.state.receipts[$0.key] == nil })?.value {
                try CanonicalPending(intent: receipt.intent, proposedSnapshot: replacing.snapshot)
                    .validateFingerprint(using: Self.digest)
                if let expiry = receipt.intent.notAfter {
                    guard try await observeServerTime(deviceID: receipt.intent.writer.deviceID) < expiry else {
                        throw CanonicalSyncError.expiredIntent
                    }
                }
            }
            record = latestRecord
        } else {
            // Initialization has no writer, ledger or receipts yet. A competing creation with
            // this same zone/record ID must conflict through the server's unchanged-tag policy.
            guard replacing.revision == 0, replacing.writerEpoch == 0, replacing.writer == nil,
                  replacing.eventIDs.isEmpty, replacing.receipts.isEmpty else {
                throw CanonicalCloudError.invalidTransition
            }
            guard try await load() == nil else { throw CanonicalSyncError.staleRevision }
            // Also enforced on first-create journal recovery: no imported candidate
            // can initialize canonical state without the confirmed immutable claim.
            if let fingerprint = replacing.importedLegacyFingerprint {
                guard let owner = try await loadLegacyClaimOwner(fingerprint: fingerprint),
                      owner == claimOwner else { throw CanonicalSyncError.wrongAccount }
            }
            record = CKRecord(recordType: "LogiverseCanonicalStateV1", recordID: recordID)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payload = try encoder.encode(replacing)
        guard payload.count <= Self.maxEncodedBytes else { throw CanonicalCloudError.payloadTooLarge }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try payload.write(to: temporary, options: .atomic)
        defer { try? FileManager.default.removeItem(at: temporary) }

        record["payload"] = CKAsset(fileURL: temporary)
        record["schema"] = NSNumber(value: replacing.schema)
        try await checkIdentity()
        let results = try await database.modifyRecords(saving: [record], deleting: [],
                                                       savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let result = results.saveResults[recordID] else { throw CanonicalCloudError.notAcknowledged }
        let saved = try result.get()
        try await checkIdentity()
        return try decode(saved)
    }

    nonisolated static func digest(_ data: Data) -> Data { Data(SHA256.hash(data: data)) }

    private func checkIdentity() async throws {
        let status = try await container.accountStatus()
        guard status == .available else { throw CanonicalCloudError.accountUnavailable }
        let cloudUser = try await container.userRecordID().recordName
        let player = await CanonicalGameCenterIdentity.currentPlayerID()
        guard cloudUser == scope.cloudUser, player == scope.gamePlayer else { throw CanonicalCloudError.changedAccount }
    }

    private func decode(_ record: CKRecord) throws -> CanonicalRead {
        guard record.recordID == recordID, let changeTag = record.recordChangeTag,
              let schema = record["schema"] as? NSNumber,
              schema.intValue == CanonicalState.currentSchema,
              let asset = record["payload"] as? CKAsset, let url = asset.fileURL else {
            throw CanonicalCloudError.notAcknowledged
        }
        let bytes = try Data(contentsOf: url)
        guard bytes.count <= Self.maxEncodedBytes else { throw CanonicalCloudError.payloadTooLarge }
        let state = try JSONDecoder().decode(CanonicalState.self, from: bytes)
        try state.validate(scope: scope)
        return CanonicalRead(state: state, versionToken: changeTag)
    }
}
