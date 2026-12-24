// Canonical private-cloud protocol. Pure value transitions; storage is supplied by the native
// adapter, never by a local fallback. No game reducer or local SaveData is replaced here.
import Foundation

public struct CanonicalScope: Codable, Equatable, Sendable {
    public enum Environment: String, Codable, Sendable { case internalTest, production }
    public let cloudUser: String
    public let gamePlayer: String
    public let environment: Environment
    public init(cloudUser: String, gamePlayer: String, environment: Environment) {
        self.cloudUser = cloudUser
        self.gamePlayer = gamePlayer
        self.environment = environment
    }
    public var isValid: Bool { !cloudUser.isEmpty && !gamePlayer.isEmpty }
}

public enum CanonicalSyncError: Error, Equatable {
    case wrongAccount, unsupportedSchema, malformedState, staleRevision, staleWriter
    case writerOccupied, operationCollision, duplicateEvent, revisionExhausted
    case ambiguousCommit, missingState, pendingOperation, invalidIntent, expiredIntent
}

public struct CanonicalWriter: Codable, Equatable, Sendable {
    public let deviceID: UUID
    public let epoch: UInt64
}

public struct CanonicalIntent: Codable, Equatable, Sendable {
    public let scope: CanonicalScope
    public let id: UUID
    public let parentRevision: UInt64
    public let writer: CanonicalWriter
    /// Digest of the intent and proposed snapshot, from the native command encoder.
    /// The same ID must always refer to exactly this digest.
    public let fingerprint: Data
    /// Deterministic identities of irrevocable events (reward, debit, attempt, settlement).
    /// Replayed events must be rejected rather than merged or summed.
    public let eventIDs: Set<String>
    /// Competitive and day-bound intents may not be retried as fresh commands after expiry.
    public let notAfter: Date?
    public init(scope: CanonicalScope, id: UUID, parentRevision: UInt64,
                writer: CanonicalWriter, fingerprint: Data, eventIDs: Set<String>, notAfter: Date? = nil) {
        self.scope = scope
        self.id = id
        self.parentRevision = parentRevision
        self.writer = writer
        self.fingerprint = fingerprint
        self.eventIDs = eventIDs
        self.notAfter = notAfter
    }
}

public struct CanonicalReceipt: Codable, Equatable, Sendable {
    public let intent: CanonicalIntent
    public let committedRevision: UInt64
}

public struct CanonicalState: Codable, Equatable, Sendable {
    public static let currentSchema = 1
    public private(set) var schema: Int = currentSchema
    public private(set) var scope: CanonicalScope
    public private(set) var revision: UInt64 = 0
    public private(set) var writerEpoch: UInt64 = 0
    public private(set) var writer: CanonicalWriter?
    public private(set) var snapshot: Data
    /// Ledger is outside the replaceable progress snapshot. Never remove identities on restore.
    public private(set) var eventIDs: Set<String> = []
    public private(set) var receipts: [UUID: CanonicalReceipt] = [:]
    public private(set) var importedLegacyFingerprint: Data?

    public init(scope: CanonicalScope, snapshot: Data, importedLegacyFingerprint: Data? = nil) throws {
        guard scope.isValid, !snapshot.isEmpty else { throw CanonicalSyncError.malformedState }
        self.scope = scope
        self.snapshot = snapshot
        self.importedLegacyFingerprint = importedLegacyFingerprint
    }

    public func validate(scope expected: CanonicalScope) throws {
        guard scope == expected, scope.isValid else { throw CanonicalSyncError.wrongAccount }
        guard schema == Self.currentSchema else { throw CanonicalSyncError.unsupportedSchema }
        guard !snapshot.isEmpty, writerEpoch <= revision,
              writer.map({ $0.epoch == writerEpoch && $0.epoch > 0 }) ?? true else {
            throw CanonicalSyncError.malformedState
        }
        guard receipts.allSatisfy({ key, receipt in
            key == receipt.intent.id && receipt.intent.scope == scope &&
                receipt.intent.parentRevision < receipt.committedRevision &&
                receipt.committedRevision <= revision &&
                receipt.intent.eventIDs.isSubset(of: eventIDs)
        }) else { throw CanonicalSyncError.malformedState }
    }

    /// A normal start is allowed only on an unowned record. Contention needs an explicit
    /// user-approved transfer; no wall-clock lease expiry or automatic writer tug of war.
    public func acquire(deviceID: UUID, expectedRevision: UInt64,
                        takingOver: Bool = false) throws -> CanonicalState {
        try validate(scope: scope)
        guard revision == expectedRevision else { throw CanonicalSyncError.staleRevision }
        if writer?.deviceID == deviceID { return self }
        guard writer == nil || takingOver else { throw CanonicalSyncError.writerOccupied }
        var next = self
        guard writerEpoch < UInt64.max else { throw CanonicalSyncError.revisionExhausted }
        try next.advance()
        next.writerEpoch += 1
        next.writer = CanonicalWriter(deviceID: deviceID, epoch: next.writerEpoch)
        return next
    }

    public func release(writer expected: CanonicalWriter,
                        expectedRevision: UInt64) throws -> CanonicalState {
        try validate(scope: scope)
        guard revision == expectedRevision else { throw CanonicalSyncError.staleRevision }
        guard writer == expected else { throw CanonicalSyncError.staleWriter }
        var next = self
        try next.advance()
        next.writer = nil
        return next
    }

    /// Receipt lookup precedes fence validation: after an acknowledgement is lost the caller
    /// can confirm an earlier operation even if a later device has acquired the writer.
    public func receipt(for intent: CanonicalIntent) throws -> CanonicalReceipt? {
        guard intent.scope == scope else { throw CanonicalSyncError.wrongAccount }
        guard let receipt = receipts[intent.id] else { return nil }
        guard receipt.intent == intent else { throw CanonicalSyncError.operationCollision }
        return receipt
    }

    /// The future domain reducer is responsible for lawful puzzle/Photon deltas, seed identity,
    /// clock policy and event IDs; the protocol provides atomic persistence and replay protection.
    public func applying(_ intent: CanonicalIntent, snapshot proposed: Data) throws -> CanonicalState {
        try validate(scope: intent.scope)
        if try receipt(for: intent) != nil { return self }
        guard revision == intent.parentRevision else { throw CanonicalSyncError.staleRevision }
        guard writer == intent.writer else { throw CanonicalSyncError.staleWriter }
        guard !proposed.isEmpty, intent.fingerprint.count == 32,
              !intent.eventIDs.contains(where: { $0.isEmpty }) else {
            throw CanonicalSyncError.invalidIntent
        }
        guard eventIDs.isDisjoint(with: intent.eventIDs) else { throw CanonicalSyncError.duplicateEvent }
        var next = self
        try next.advance()
        next.snapshot = proposed
        next.eventIDs.formUnion(intent.eventIDs)
        next.receipts[intent.id] = CanonicalReceipt(intent: intent, committedRevision: next.revision)
        return next
    }

    /// Verify that the replacement is exactly one legal protocol transition, not
    /// just a larger revision with a superset of receipts. The native transport
    /// also verifies the command digest on progress mutations.
    public func validateTransition(from previous: CanonicalState) throws {
        try previous.validate(scope: scope)
        try validate(scope: previous.scope)
        guard previous.revision < UInt64.max, revision == previous.revision + 1,
              importedLegacyFingerprint == previous.importedLegacyFingerprint else {
            throw CanonicalSyncError.staleRevision
        }
        let expected: CanonicalState
        if writer != previous.writer {
            if let writer {
                expected = try previous.acquire(deviceID: writer.deviceID, expectedRevision: previous.revision, takingOver: true)
            } else if let old = previous.writer {
                expected = try previous.release(writer: old, expectedRevision: previous.revision)
            } else {
                throw CanonicalSyncError.invalidIntent
            }
        } else {
            let newReceipts = receipts.filter { previous.receipts[$0.key] == nil }
            guard writer != nil, newReceipts.count == 1, let receipt = newReceipts.values.first else {
                throw CanonicalSyncError.invalidIntent
            }
            expected = try previous.applying(receipt.intent, snapshot: snapshot)
        }
        guard expected == self else { throw CanonicalSyncError.invalidIntent }
    }

    private mutating func advance() throws {
        guard revision < UInt64.max else { throw CanonicalSyncError.revisionExhausted }
        revision += 1
    }
}

/// A transport's compare-and-swap must compare the actual server revision token, not an app
/// wall-clock timestamp. A failed/unknown acknowledgement never licenses a local commit.
public struct CanonicalRead: Equatable, Sendable {
    public let state: CanonicalState
    public let versionToken: String
    public init(state: CanonicalState, versionToken: String) {
        self.state = state
        self.versionToken = versionToken
    }
}

public protocol CanonicalStorage: Sendable {
    func load() async throws -> CanonicalRead?
    func compareAndSwap(expected: CanonicalRead?, replacing: CanonicalState) async throws -> CanonicalRead
}

public struct CanonicalPending: Codable, Equatable, Sendable {
    public let intent: CanonicalIntent
    public let proposedSnapshot: Data
    public init(intent: CanonicalIntent, proposedSnapshot: Data) {
        self.intent = intent
        self.proposedSnapshot = proposedSnapshot
    }

    private struct FingerprintInput: Encodable {
        let scope: CanonicalScope
        let id: UUID
        let parentRevision: UInt64
        let writer: CanonicalWriter
        let eventIDs: [String]
        let snapshot: Data
        let notAfter: Date?
    }

    /// Stable encoding: sort the unordered event set and exclude the digest itself.
    public func fingerprintInput() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(FingerprintInput(scope: intent.scope, id: intent.id,
            parentRevision: intent.parentRevision, writer: intent.writer, eventIDs: intent.eventIDs.sorted(),
            snapshot: proposedSnapshot, notAfter: intent.notAfter))
    }

    public func validateFingerprint(using digest: @Sendable (Data) -> Data) throws {
        guard intent.fingerprint.count == 32, try digest(fingerprintInput()) == intent.fingerprint else {
            throw CanonicalSyncError.invalidIntent
        }
    }
}

/// Persist before sending a transaction. Scope on disk, never reuse a different account's intent.
public protocol CanonicalJournal: Sendable {
    func read() async throws -> CanonicalPending?
    func write(_ pending: CanonicalPending) async throws
    func clear() async throws
}

/// One in-flight transaction per client. A crash or unknown server result leaves the same
/// durable intent for recovery. A stale intent is deliberately retained for investigation,
/// never replayed against a newer state and never minted as a fresh spend.
public actor CanonicalCommitter {
    private let scope: CanonicalScope
    private let storage: any CanonicalStorage
    private let journal: any CanonicalJournal
    private let digest: @Sendable (Data) -> Data
    private let confirmedTime: (@Sendable () async throws -> Date)?
    private var inFlight = false

    public init(scope: CanonicalScope, storage: any CanonicalStorage, journal: any CanonicalJournal,
                digest: @escaping @Sendable (Data) -> Data,
                confirmedTime: (@Sendable () async throws -> Date)? = nil) {
        self.scope = scope
        self.storage = storage
        self.journal = journal
        self.digest = digest
        self.confirmedTime = confirmedTime
    }

    public func commit(_ pending: CanonicalPending) async throws -> CanonicalRead {
        guard !inFlight else { throw CanonicalSyncError.pendingOperation }
        guard pending.intent.scope == scope else { throw CanonicalSyncError.wrongAccount }
        try pending.validateFingerprint(using: digest)
        inFlight = true
        defer { inFlight = false }
        if let existing = try await journal.read(), existing != pending {
            throw CanonicalSyncError.pendingOperation
        }
        try await journal.write(pending)
        return try await settle(pending)
    }

    public func recover() async throws -> CanonicalRead? {
        guard !inFlight else { throw CanonicalSyncError.pendingOperation }
        inFlight = true
        defer { inFlight = false }
        guard let pending = try await journal.read() else { return nil }
        guard pending.intent.scope == scope else { throw CanonicalSyncError.wrongAccount }
        try pending.validateFingerprint(using: digest)
        return try await settle(pending)
    }

    private func settle(_ pending: CanonicalPending) async throws -> CanonicalRead {
        guard let read = try await storage.load() else { throw CanonicalSyncError.missingState }
        try read.state.validate(scope: scope)
        if try read.state.receipt(for: pending.intent) != nil {
            try await journal.clear()
            return read
        }
        if let expiry = pending.intent.notAfter {
            guard let confirmedTime else { throw CanonicalSyncError.invalidIntent }
            let now = try await confirmedTime()
            guard now < expiry else {
                // The authoritative read had no receipt, so an expired candidate is not
                // replayed. A delayed old CAS still conflicts with any new revision.
                try await journal.clear()
                return read
            }
        }
        let next = try read.state.applying(pending.intent, snapshot: pending.proposedSnapshot)
        let confirmed = try await storage.compareAndSwap(expected: read, replacing: next)
        try confirmed.state.validate(scope: scope)
        guard confirmed.state == next else { throw CanonicalSyncError.ambiguousCommit }
        try await journal.clear()
        return confirmed
    }
}

// The browser intentionally keeps independent progress; WASI has no atomic file writing.
#if !os(WASI)
/// An atomic, scoped disk journal. The caller supplies a private account/environment-specific
/// file; a failed decode is an error (not an empty journal).
public actor FileCanonicalJournal: CanonicalJournal {
    private let file: URL
    public init(file: URL) { self.file = file }

    public func read() throws -> CanonicalPending? {
        do { return try JSONDecoder().decode(CanonicalPending.self, from: Data(contentsOf: file)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }
    public func write(_ pending: CanonicalPending) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(pending).write(to: file, options: .atomic)
    }
    public func clear() throws {
        do { try FileManager.default.removeItem(at: file) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
}

#endif
