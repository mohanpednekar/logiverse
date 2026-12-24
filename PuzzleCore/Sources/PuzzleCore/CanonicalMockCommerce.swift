import Foundation

/// An explicitly internal-only simulation. These records are not payment receipts and may
/// not be copied into a production account. Use the existing prices/product IDs at the UI.
public enum CanonicalMockProduct: String, Codable, CaseIterable, Sendable {
    case eternity, monthly, annual, glimmer, beam, flare
    public var photons: Int {
        switch self { case .glimmer: 50; case .beam: 250; case .flare: 1000; default: 0 }
    }
}

public struct CanonicalMockCommerce: Codable, Equatable, Sendable {
    public let scope: CanonicalScope
    public private(set) var receipts: [UUID: CanonicalMockProduct] = [:]
    public private(set) var eternity = false
    public private(set) var annualEternity = false
    public private(set) var monthlyUntil: Date?
    public private(set) var annualUntil: Date?
    public private(set) var pendingAd: Ad?
    public struct Ad: Codable, Equatable, Sendable {
        public let id: UUID
        public let cost: Int
        public let started: Date
    }

    public init(scope: CanonicalScope) throws {
        guard scope.isValid, scope.environment == .internalTest else { throw CanonicalSyncError.wrongAccount }
        self.scope = scope
    }

    public func validate(scope: CanonicalScope) throws {
        guard scope == self.scope, scope.isValid, scope.environment == .internalTest else {
            throw CanonicalSyncError.wrongAccount
        }
    }

    public func hasInfinity(at date: Date) -> Bool {
        [monthlyUntil, annualUntil].compactMap { $0 }.contains { $0 > date }
    }
    public var hasEternity: Bool { eternity || annualEternity }
    public var lastInfinityEnd: Date? { [monthlyUntil, annualUntil].compactMap { $0 }.max() }

    /// A second deliberate consumable order has a new receipt. The same receipt cannot
    /// credit again, even after expiry or refund. No auto-renewal is simulated.
    public mutating func purchase(_ product: CanonicalMockProduct, receipt: UUID, at date: Date) throws {
        guard receipts[receipt] == nil, date.timeIntervalSinceReferenceDate.isFinite else {
            throw CanonicalSyncError.duplicateEvent
        }
        switch product {
        case .eternity:
            guard !eternity, !annualEternity else { throw CanonicalSyncError.invalidIntent }
            eternity = true
        case .monthly:
            guard !hasInfinity(at: date) else { throw CanonicalSyncError.invalidIntent }
            monthlyUntil = date.addingTimeInterval(30 * 86400)
        case .annual:
            guard !hasInfinity(at: date) else { throw CanonicalSyncError.invalidIntent }
            annualUntil = date.addingTimeInterval(365 * 86400)
            annualEternity = true
        case .glimmer, .beam, .flare: break
        }
        receipts[receipt] = product
    }

    public mutating func refundAnnual(at date: Date) throws {
        guard annualEternity || annualUntil.map({ $0 > date }) == true else { throw CanonicalSyncError.invalidIntent }
        annualEternity = false
        if annualUntil.map({ $0 > date }) == true { annualUntil = date }
    }

    public mutating func startAd(id: UUID, cost: Int, bank: TokenBank, at date: Date) throws {
        guard (1...3).contains(cost), !hasInfinity(at: date), bank.canOfferAd(for: cost, at: date) else {
            throw CanonicalSyncError.invalidIntent
        }
        pendingAd = Ad(id: id, cost: cost, started: date)
    }

    public mutating func finishAd(id: UUID, bank: TokenBank, at date: Date) throws -> TokenBank {
        guard let ad = pendingAd, ad.id == id, (5.0...300.0).contains(date.timeIntervalSince(ad.started)),
              !hasInfinity(at: date), bank.canOfferAd(for: ad.cost, at: date) else {
            throw CanonicalSyncError.invalidIntent
        }
        pendingAd = nil
        return bank.addingAdTokens(at: date)
    }
}
