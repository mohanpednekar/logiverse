import Foundation

/// A first-create journal is separate from an existing revision's operation journal.
/// It preserves the exact original candidate across a lost creation acknowledgement.
public protocol CanonicalBootstrapJournal: Sendable {
    func read() async throws -> CanonicalState?
    func write(_ candidate: CanonicalState) async throws
    func clear() async throws
}

public actor CanonicalBootstrapper {
    private let scope: CanonicalScope
    private let storage: any CanonicalStorage
    private let journal: any CanonicalBootstrapJournal
    private let prepareImportedClaim: @Sendable (Data) async throws -> Void
    private var running = false

    public init(scope: CanonicalScope, storage: any CanonicalStorage, journal: any CanonicalBootstrapJournal,
                prepareImportedClaim: @escaping @Sendable (Data) async throws -> Void = { _ in throw CanonicalSyncError.invalidIntent }) {
        self.scope = scope
        self.storage = storage
        self.journal = journal
        self.prepareImportedClaim = prepareImportedClaim
    }

    /// Existing canonical state always wins, even if another device created it while
    /// this device had an approved legacy candidate. Never upload over that record.
    public func discover() async throws -> CanonicalRead? {
        guard !running else { throw CanonicalSyncError.pendingOperation }
        running = true
        defer { running = false }
        if let current = try await storage.load() {
            try current.state.validate(scope: scope)
            if let pending = try await journal.read() {
                try validateInitial(pending)
                try await journal.clear()
            }
            return current
        }
        guard let pending = try await journal.read() else { return nil }
        return try await createPending(pending)
    }

    public func create(_ candidate: CanonicalState) async throws -> CanonicalRead {
        guard !running else { throw CanonicalSyncError.pendingOperation }
        running = true
        defer { running = false }
        try validateInitial(candidate)
        if let current = try await storage.load() {
            try current.state.validate(scope: scope)
            if let pending = try await journal.read() {
                try validateInitial(pending)
                try await journal.clear()
            }
            return current
        }
        if let pending = try await journal.read(), pending != candidate {
            throw CanonicalSyncError.pendingOperation
        }
        try await journal.write(candidate)
        return try await createPending(candidate)
    }

    private func validateInitial(_ candidate: CanonicalState) throws {
        try candidate.validate(scope: scope)
        guard candidate.revision == 0, candidate.writer == nil, candidate.writerEpoch == 0,
              candidate.receipts.isEmpty, candidate.eventIDs.isEmpty,
              candidate.importedLegacyFingerprint.map({ $0.count == 32 }) ?? true else { throw CanonicalSyncError.invalidIntent }
    }

    private func createPending(_ candidate: CanonicalState) async throws -> CanonicalRead {
        try validateInitial(candidate)
        do {
            // The approved candidate is already durably journaled before reservation.
            // Relaunch can retry even when the claim acknowledgement was lost.
            if let fingerprint = candidate.importedLegacyFingerprint { try await prepareImportedClaim(fingerprint) }
            let acknowledged = try await storage.compareAndSwap(expected: nil, replacing: candidate)
            try acknowledged.state.validate(scope: scope)
            // Creation should return the exact candidate. Another device's subsequent
            // advancement is discovered by a fresh read, not trusted as this create result.
            guard acknowledged.state == candidate else { throw CanonicalSyncError.ambiguousCommit }
            try await journal.clear()
            return acknowledged
        } catch {
            // A CAS conflict or lost response may still mean the account already has state.
            // A failure to read or an absent record leaves the original journal intact.
            if let current = try await storage.load() {
                try current.state.validate(scope: scope)
                try await journal.clear()
                return current
            }
            throw error
        }
    }
}

/// Immutable first-owner reservation inside one Apple-private database. The key must
/// depend only on the source fingerprint, never on the Game Center account.
public protocol CanonicalLegacyClaimStorage: Sendable {
    func loadLegacyClaimOwner(fingerprint: Data) async throws -> Data?
    func insertLegacyClaim(fingerprint: Data, owner: Data) async throws
}

public enum CanonicalLegacyClaimPolicy {
    /// The first explicit claimant wins. An error is never treated as an empty
    /// record. Even successful insertion requires a fresh confirmed read.
    public static func reserve(fingerprint: Data, owner: Data, storage: any CanonicalLegacyClaimStorage) async throws {
        guard fingerprint.count == 32, owner.count == 32 else { throw CanonicalSyncError.invalidIntent }
        if let existing = try await storage.loadLegacyClaimOwner(fingerprint: fingerprint) {
            guard existing == owner else { throw CanonicalSyncError.wrongAccount }
            return
        }
        do {
            try await storage.insertLegacyClaim(fingerprint: fingerprint, owner: owner)
        } catch {
            // The save response can be lost after the server durably inserted the claim.
            guard let current = try await storage.loadLegacyClaimOwner(fingerprint: fingerprint) else { throw error }
            guard current == owner else { throw CanonicalSyncError.wrongAccount }
            return
        }
        guard let confirmed = try await storage.loadLegacyClaimOwner(fingerprint: fingerprint) else {
            throw CanonicalSyncError.ambiguousCommit
        }
        guard confirmed == owner else { throw CanonicalSyncError.wrongAccount }
    }
}

#if !os(WASI)
public actor FileCanonicalBootstrapJournal: CanonicalBootstrapJournal {
    private let file: URL
    public init(file: URL) { self.file = file }
    public func read() throws -> CanonicalState? {
        do { return try JSONDecoder().decode(CanonicalState.self, from: Data(contentsOf: file)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }
    public func write(_ candidate: CanonicalState) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(candidate).write(to: file, options: .atomic)
    }
    public func clear() throws {
        do { try FileManager.default.removeItem(at: file) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
}
#endif
