import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalMockCommerceTests: XCTestCase {
    private let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "player", environment: .internalTest)
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    func testAnnualExpiryRefundRetainsSeparateEternityAndNeverReplays() throws {
        var commerce = try CanonicalMockCommerce(scope: scope)
        let annual = UUID()
        try commerce.purchase(.eternity, receipt: UUID(), at: now)
        try commerce.purchase(.annual, receipt: annual, at: now)
        XCTAssertTrue(commerce.hasInfinity(at: now))
        XCTAssertTrue(commerce.hasEternity)
        XCTAssertFalse(commerce.hasInfinity(at: now.addingTimeInterval(365 * 86400)))
        XCTAssertTrue(commerce.hasEternity)
        try commerce.refundAnnual(at: now.addingTimeInterval(365 * 86400))
        XCTAssertTrue(commerce.hasEternity)
        XCTAssertFalse(commerce.annualEternity)
        XCTAssertThrowsError(try commerce.purchase(.annual, receipt: annual, at: now.addingTimeInterval(366 * 86400)))
    }

    func testWrongScopeOrProductionCannotUseMockState() throws {
        let commerce = try CanonicalMockCommerce(scope: scope)
        XCTAssertThrowsError(try commerce.validate(scope: .init(cloudUser: "cloud", gamePlayer: "other", environment: .internalTest)))
        XCTAssertThrowsError(try CanonicalMockCommerce(scope: .init(cloudUser: "cloud", gamePlayer: "player", environment: .production)))
    }

    func testAdCompletionIsUniqueAndRequiresInsufficientVaultAndFiveSeconds() throws {
        var commerce = try CanonicalMockCommerce(scope: scope)
        let empty = TokenBank(stored: 0, since: now)
        let id = UUID()
        let enoughVault = try XCTUnwrap(empty.addingPurchased(3, at: now))
        XCTAssertThrowsError(try commerce.startAd(id: id, cost: 3, bank: enoughVault, at: now))
        try commerce.startAd(id: id, cost: 3, bank: empty, at: now)
        XCTAssertThrowsError(try commerce.finishAd(id: id, bank: empty, at: now.addingTimeInterval(4)))
        let credited = try commerce.finishAd(id: id, bank: empty, at: now.addingTimeInterval(5))
        XCTAssertEqual(credited.stored, 5)
        XCTAssertThrowsError(try commerce.finishAd(id: id, bank: empty, at: now.addingTimeInterval(5)))
        try commerce.purchase(.monthly, receipt: UUID(), at: now.addingTimeInterval(5))
        XCTAssertThrowsError(try commerce.startAd(id: UUID(), cost: 1, bank: empty, at: now.addingTimeInterval(5)))
    }
}
