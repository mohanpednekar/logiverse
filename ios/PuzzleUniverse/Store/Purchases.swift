import Foundation
import Observation
import PuzzleCore
import StoreKit

/// Three repeatable consumable offers. The mock names date from the test store, which DEBUG
/// builds and UI tests still use.
enum PhotonPack: String, CaseIterable, Codable, Hashable, Sendable {
    case glimmer, beam, flare
    var name: String { rawValue.capitalized }
    var amount: Int {
        switch self { case .glimmer: 50; case .beam: 250; case .flare: 1000 }
    }
    var mockPrice: String {
        switch self { case .glimmer: "$0.99"; case .beam: "$3.99"; case .flare: "$9.99" }
    }
    var productID: String { "com.mohanpednekar.logiverse.photons." + rawValue }
    init?(productID: String) {
        guard let pack = Self.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = pack
    }
    var symbol: String {
        switch self { case .glimmer: "sparkle"; case .beam: "sun.max"; case .flare: "sun.max.fill" }
    }
}

/// Pending mock receipt survives relaunch until the target save durably credits it.
struct MockPhotonReceipt: Codable, Identifiable, Sendable {
    let id: UUID
    let pack: PhotonPack
    let saveKey: String
}

/// Something the player can buy, as the store shows it.
struct StoreItem: Identifiable, Hashable {
    enum Kind: Hashable {
        case plusMonthly, plusYearly
        /// Logiverse Eternity: every Expedition system, bought once.
        case odyssey
        case pack(String)
        case photons(PhotonPack)
    }

    let id: String
    let kind: Kind
    let displayPrice: String
}

enum PurchaseOutcome: Equatable {
    case purchased
    /// Waiting on approval, such as Ask to Buy.
    case pending
    case cancelled
    case failed(String)
}

/// Where purchases come from: the App Store, or the test store (free, on this device only).
@MainActor
protocol PurchaseBackend: AnyObject {
    var isTestStore: Bool { get }
    var sellsPhotons: Bool { get }
    /// Why the last Photon purchase gave no receipt.
    var photonOutcome: PurchaseOutcome? { get }
    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem]
    func ownedProductIDs() async -> Set<String>
    func hasMockPermanentEternity() async -> Bool
    func purchaseMockPhotons(_ pack: PhotonPack, saveKey: String) async -> MockPhotonReceipt?
    func pendingMockPhotons() async -> [MockPhotonReceipt]
    func finishMockPhotons(_ id: UUID) async
    func purchase(_ item: StoreItem) async -> PurchaseOutcome
    /// Returns a message for the player if restoring failed.
    func restore() async -> String?
    func observeUpdates(_ changed: @escaping @MainActor () async -> Void)
}

extension PurchaseBackend {
    var sellsPhotons: Bool { isTestStore }
    var photonOutcome: PurchaseOutcome? { nil }
    func hasMockPermanentEternity() async -> Bool { false }
    func purchaseMockPhotons(_ pack: PhotonPack, saveKey: String) async -> MockPhotonReceipt? {
        nil
    }
    func pendingMockPhotons() async -> [MockPhotonReceipt] { [] }
    func finishMockPhotons(_ id: UUID) async {}
}

/// What the player owns, and buying more. Every lock in the app asks `policy(for:)`, so the
/// free and paid split stays in `StoreRules`.
@MainActor
@Observable
final class Purchases {
    private(set) var rules: StoreRules
    private(set) var items: [String: StoreItem] = [:]
    private(set) var owned: Set<String> = []
    /// What the player owns is known. Prices arrive separately (`hasLoadedItems`).
    private(set) var hasLoaded = false
    /// The first price lookup has finished, with or without prices.
    private(set) var hasLoadedItems = false
    /// Counts transactions arriving outside a purchase here, such as an approved Ask to Buy.
    private(set) var updateCount = 0
    @ObservationIgnored private var requestingItems = false
    private var annualEternity = false
    private(set) var buyingPhotons = false
    @ObservationIgnored private var photonResetEpoch = 0
    @ObservationIgnored private let backend: PurchaseBackend
    private var onlineAuthority: CanonicalSoloAuthority?
    private var onlineStore: ProgressStore?

    static var canonicalMockAllowed: Bool {
        DevMode.isCompiledIn && Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }

    static func canonical() -> Purchases {
        if canonicalMockAllowed { return Purchases(backend: CanonicalMockCatalogBackend(), rules: .bundled) }
        return Purchases(backend: DisabledPurchaseBackend(), rules: .bundled)
    }

    func bindCanonical(_ authority: CanonicalSoloAuthority?, store: ProgressStore?) {
        onlineAuthority = authority
        onlineStore = store
    }

    var isCanonicalMock: Bool { backend is CanonicalMockCatalogBackend }
    var mockActionsAvailable: Bool { !isCanonicalMock || onlineAuthority?.mayMockCommerce == true }
    var testStoreDescription: String {
        isCanonicalMock ? "Internal mock store: no charge. Test purchases sync with this account." : "Test store: no charge. Purchases remain on this device."
    }
    var canRefundCanonicalAnnual: Bool { isCanonicalMock && onlineStore?.canonicalMockHasAnnual == true }


    init(backend: PurchaseBackend, rules: StoreRules = StoreRulesSource.current()) {
        self.backend = backend
        self.rules = rules
    }

    /// The App Store (its sandbox in TestFlight, which charges nothing). DEBUG builds and UI
    /// tests use the test store.
    static func live() -> Purchases {
        #if DEBUG
        let purchases = Purchases(backend: TestStoreBackend())
        if ProcessInfo.processInfo.arguments.contains("-sample-infinity") {
            purchases.devPlus = true
        }
        if ProcessInfo.processInfo.arguments.contains("-sample-eternity") {
            purchases.devOdyssey = true
        }
        return purchases
        #else
        return Purchases(backend: StoreKitBackend())
        #endif
    }

    /// Dev mode (internal TestFlight builds) and UI tests only: pretend Plus is on or off, whatever is owned.
    var devPlus: Bool?
    /// Dev mode only: pretend Odyssey is owned or not, whatever was bought.
    var devOdyssey: Bool?
    /// Dev mode only: pretend every pack is owned.
    var devAllPacks = false

    var isTestStore: Bool { backend.isTestStore }
    var sellsPhotons: Bool { backend.sellsPhotons }
    var hasPlus: Bool { isCanonicalMock ? (onlineStore?.canonicalMockEntitlements.hasPlus ?? false) : (devPlus ?? owned.contains { rules.plusProductIDs.contains($0) }) }
    /// Bought Logiverse Eternity itself. Infinity includes it too: ask `policy(for:)` what's open.
    var ownsOdyssey: Bool { isCanonicalMock ? (onlineStore?.canonicalMockEntitlements.ownsOdyssey ?? false) : (devOdyssey ?? (owned.contains(rules.odysseyProductID) || annualEternity)) }
    var ownedPacks: Set<String> {
        if devAllPacks { return Set(PackCatalog.bundled.packs.map(\.id)) }
        return Set(owned.compactMap { rules.packID(forProduct: $0) })
    }
    var plusYearly: StoreItem? { items[rules.products.plusYearly] }
    var plusMonthly: StoreItem? { items[rules.products.plusMonthly] }
    var odyssey: StoreItem? { items[rules.odysseyProductID] }
    func item(forPack packID: String) -> StoreItem? { items[rules.productID(forPack: packID)] }

    func entitlements(keyedLevels: Set<PackLevelRef>) -> Entitlements {
        Entitlements(hasPlus: hasPlus, ownsOdyssey: ownsOdyssey, ownedPacks: ownedPacks,
                     keyedLevels: keyedLevels)
    }

    /// What this player can open right now.
    func policy(for store: ProgressStore) -> AccessPolicy {
        AccessPolicy(rules: rules, entitlements: entitlements(keyedLevels: store.keyedLevels))
    }

    func load() async {
        await loadOwnership()
        await loadItems()
        await StoreRulesSource.refresh()
    }

    /// Reads what's owned without waiting for the App Store's prices, so play never waits on them.
    func loadOwnership() async {
        await refreshOwned()
        hasLoaded = true
        backend.observeUpdates { [weak self] in
            await self?.refreshOwned()
            self?.updateCount += 1
        }
    }

    /// Asks for prices until some arrive: an offline launch tries again from each store screen.
    func loadItems() async {
        guard items.isEmpty, !requestingItems else { return }
        requestingItems = true
        defer {
            requestingItems = false
            hasLoadedItems = true
        }
        var kinds: [String: StoreItem.Kind] = [rules.products.plusMonthly: .plusMonthly,
                                               rules.products.plusYearly: .plusYearly,
                                               rules.odysseyProductID: .odyssey]
        // Legacy pack receipts still decode, but collections are not sold separately.
        if backend.sellsPhotons {
            for pack in PhotonPack.allCases { kinds[pack.productID] = .photons(pack) }
        }
        let loaded = await backend.loadItems(Array(kinds.keys).sorted(), kinds: kinds)
        items = Dictionary(loaded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func refreshOwned() async {
        owned = await backend.ownedProductIDs()
        annualEternity = await backend.hasMockPermanentEternity()
    }

    @discardableResult
    func buy(_ item: StoreItem) async -> PurchaseOutcome {
        if case .photons = item.kind { return .failed("Use the Photon shop.") }
        if isCanonicalMock {
            let product: CanonicalMockProduct
            switch item.kind {
            case .odyssey: product = .eternity
            case .plusMonthly: product = .monthly
            case .plusYearly: product = .annual
            default: return .failed("This mock product is unavailable.")
            }
            guard items[item.id] == item else { return .failed("This mock product is unavailable.") }
            return await buyCanonical(product)
        }
        let outcome = await backend.purchase(item)
        if outcome == .purchased {
            await refreshOwned()
            // Something new is the player's: the reward moment (see HAPTICS.md).
            Haptics.shared.play(.reward)
        }
        return outcome
    }

    func buyPhotons(_ pack: PhotonPack, store: ProgressStore) async -> PurchaseOutcome {
        guard sellsPhotons, !buyingPhotons, items[pack.productID]?.kind == .photons(pack) else {
            return .failed("This pack is not available.")
        }
        buyingPhotons = true
        defer { buyingPhotons = false }
        if isCanonicalMock {
            guard let product = CanonicalMockProduct(rawValue: pack.rawValue) else { return .failed("Unavailable mock pack.") }
            return await buyCanonical(product)
        }
        let key = store.saveKey
        let generation = store.saveGeneration
        let epoch = photonResetEpoch
        guard let receipt = await backend.purchaseMockPhotons(pack, saveKey: key) else {
            return backend.photonOutcome ?? .failed("The Photon purchase could not be recorded.")
        }
        guard photonResetEpoch == epoch, store.saveKey == key, store.saveGeneration == generation else { return .pending }
        await recoverMockPhotons(in: store)
        guard photonResetEpoch == epoch, store.saveKey == key, store.saveGeneration == generation,
              store.hasCreditedMockPhoton(receipt.id) else { return .pending }
        Haptics.shared.play(.reward)
        return .purchased
    }

    private func buyCanonical(_ product: CanonicalMockProduct) async -> PurchaseOutcome {
        guard let authority = onlineAuthority, let store = onlineStore, authority.mayMockCommerce else {
            return .failed("Reconnect before making a mock purchase.")
        }
        let receipt = UUID()
        let success = await authority.perform(.mockPurchase(product, receipt: receipt), in: store)
        guard onlineAuthority === authority else { return .pending }
        if success {
            Haptics.shared.play(.reward)
            return .purchased
        }
        return authority.mayMutate ? .failed("The mock purchase is unavailable.") : .pending
    }

    func refundCanonicalAnnual() async -> Bool {
        guard let authority = onlineAuthority, let store = onlineStore, canRefundCanonicalAnnual else { return false }
        return await authority.perform(.mockRefundAnnual, in: store)
    }

    /// Replaying a durable pending receipt after an interruption is harmless: the
    /// save's credited IDs are flushed with its reserve before the receipt is finished.
    func recoverMockPhotons(in store: ProgressStore) async {
        guard sellsPhotons, !isCanonicalMock else { return }
        let key = store.saveKey
        let generation = store.saveGeneration
        let epoch = photonResetEpoch
        let pending = await backend.pendingMockPhotons()
        for receipt in pending where receipt.saveKey == key {
            guard photonResetEpoch == epoch, store.saveKey == key, store.saveGeneration == generation else { return }
            if store.creditMockPhotons(receipt) { await backend.finishMockPhotons(receipt.id) }
        }
    }

    func restore() async -> String? {
        if isCanonicalMock {
            guard let authority = onlineAuthority, let store = onlineStore else { return "Reconnect first." }
            await authority.reconnect(in: store)
            return authority.mayMutate ? nil : "Could not confirm the account's mock purchases."
        }
        let message = await backend.restore()
        await refreshOwned()
        return message
    }

    /// Restores, and says how it went in a line for the player.
    func restoreAndDescribe() async -> String {
        if let failure = await restore() { return failure }
        return hasPlus || ownsOdyssey || !ownedPacks.isEmpty
            ? "Your purchases are restored." : "No purchases were found for this Apple Account."
    }

    /// Test store only: forget every test purchase.
    func resetTestPurchases(store: ProgressStore? = nil) async {
        guard isTestStore, !isCanonicalMock, !buyingPhotons else { return }
        photonResetEpoch &+= 1
        (backend as? TestStoreBackend)?.reset()
        store?.resetMockPhotonReserve()
        await refreshOwned()
    }
}

/// Sells nothing: the online (canonical) host outside its internal mock.
@MainActor
final class DisabledPurchaseBackend: PurchaseBackend {
    let isTestStore = false
    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem] { [] }
    func ownedProductIDs() async -> Set<String> { [] }
    func purchase(_ item: StoreItem) async -> PurchaseOutcome { .failed("Purchases are not available in this version.") }
    func restore() async -> String? { "Purchases are not available in this version." }
    func observeUpdates(_ changed: @escaping @MainActor () async -> Void) {}
}

/// Catalog only. Canonical mock purchases never call the device-local backend.
@MainActor
final class CanonicalMockCatalogBackend: PurchaseBackend {
    let isTestStore = true
    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem] {
        TestStoreBackend.catalog(ids, kinds: kinds)
    }
    func ownedProductIDs() async -> Set<String> { [] }
    func purchase(_ item: StoreItem) async -> PurchaseOutcome { .failed("Use the confirmed online mock store.") }
    func restore() async -> String? { "Use the confirmed online mock store." }
    func observeUpdates(_ changed: @escaping @MainActor () async -> Void) {}
}

/// The App Store, through StoreKit 2.
@MainActor
final class StoreKitBackend: PurchaseBackend {
    let isTestStore = false
    let sellsPhotons = true
    private(set) var photonOutcome: PurchaseOutcome?
    private var products: [String: Product] = [:]
    private var updates: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem] {
        guard let loaded = try? await Product.products(for: ids) else { return [] }
        for product in loaded { products[product.id] = product }
        return loaded.compactMap { product in
            kinds[product.id].map { StoreItem(id: product.id, kind: $0, displayPrice: product.displayPrice) }
        }
    }

    func ownedProductIDs() async -> Set<String> {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil {
                ids.insert(transaction.productID)
            }
        }
        return ids
    }

    /// A year of Infinity bought once, and not refunded, keeps Eternity for good.
    func hasMockPermanentEternity() async -> Bool {
        let yearly = StoreRules.bundled.products.plusYearly
        for await result in Transaction.all {
            if case .verified(let transaction) = result, transaction.productID == yearly,
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    /// A consumable stays unfinished until its Photons are saved, so an interrupted purchase is
    /// delivered again. Its receipt ID comes from the transaction, so it is credited once.
    private static func receiptID(_ transaction: Transaction) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        withUnsafeBytes(of: transaction.id.bigEndian) { bytes.replaceSubrange(8..<16, with: $0) }
        return NSUUID(uuidBytes: bytes) as UUID
    }

    private static func saveKeyName(_ token: UUID) -> String { "logiverse.photon-save." + token.uuidString }

    private func receipt(for transaction: Transaction) -> MockPhotonReceipt? {
        guard let pack = PhotonPack(productID: transaction.productID), transaction.revocationDate == nil else { return nil }
        let saveKey = transaction.appAccountToken.flatMap { defaults.string(forKey: Self.saveKeyName($0)) }
        return MockPhotonReceipt(id: Self.receiptID(transaction), pack: pack,
                                 saveKey: saveKey ?? ProgressStore.playerSaveKey)
    }

    func purchaseMockPhotons(_ pack: PhotonPack, saveKey: String) async -> MockPhotonReceipt? {
        photonOutcome = nil
        guard let product = products[pack.productID] else {
            photonOutcome = .failed("This isn't available right now. Please try again later.")
            return nil
        }
        let token = UUID()
        defaults.set(saveKey, forKey: Self.saveKeyName(token))
        do {
            switch try await product.purchase(options: [.appAccountToken(token)]) {
            case .success(.verified(let transaction)):
                return receipt(for: transaction)
            case .success(.unverified):
                photonOutcome = .failed("The App Store couldn't confirm this purchase.")
            case .pending:
                photonOutcome = .pending
            case .userCancelled:
                photonOutcome = .cancelled
            @unknown default:
                photonOutcome = .cancelled
            }
        } catch {
            photonOutcome = .failed(error.localizedDescription)
        }
        return nil
    }

    func pendingMockPhotons() async -> [MockPhotonReceipt] {
        var pending: [MockPhotonReceipt] = []
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result, let receipt = receipt(for: transaction) {
                pending.append(receipt)
            }
        }
        return pending
    }

    func finishMockPhotons(_ id: UUID) async {
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result, Self.receiptID(transaction) == id {
                await transaction.finish()
                if let token = transaction.appAccountToken { defaults.removeObject(forKey: Self.saveKeyName(token)) }
            }
        }
    }

    func purchase(_ item: StoreItem) async -> PurchaseOutcome {
        guard let product = products[item.id] else { return .failed("This isn't available right now. Please try again later.") }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                return .purchased
            case .success(.unverified):
                return .failed("The App Store couldn't confirm this purchase.")
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func restore() async -> String? {
        do {
            try await AppStore.sync()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func observeUpdates(_ changed: @escaping @MainActor () async -> Void) {
        guard updates == nil else { return }
        updates = Task {
            for await result in Transaction.updates {
                // Photons are finished only after they're saved (see `finishMockPhotons`).
                if case .verified(let transaction) = result,
                   PhotonPack(productID: transaction.productID) == nil || transaction.revocationDate != nil {
                    await transaction.finish()
                }
                await changed()
            }
        }
    }
}

/// A store that charges nothing, for TestFlight and UI tests until the real products exist.
/// Purchases stay on this device and can be reset in Settings.
@MainActor
final class TestStoreBackend: PurchaseBackend {
    let isTestStore = true
    private let defaults: UserDefaults
    private let key = "logiverse.test-purchases"
    private let annualKey = "logiverse.test-annual-earned"
    private let photonKey = "logiverse.test-photon-receipts"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if ProcessInfo.processInfo.arguments.contains("-reset-test-store") { reset() }
    }

    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem] {
        let catalog = Self.catalog(ids, kinds: kinds)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sample-photon-packs-unavailable") {
            return catalog.filter { item in
                if case .photons = item.kind { return false }
                return true
            }
        }
        #endif
        return catalog
    }

    static func catalog(_ ids: [String], kinds: [String: StoreItem.Kind]) -> [StoreItem] {
        ids.compactMap { id in
            kinds[id].map { kind in
                let price = switch kind {
                case .plusMonthly: "$2.99"
                case .plusYearly: "$24.99"
                case .odyssey: "$9.99"
                case .pack: "$0.99"
                case .photons(let pack): pack.mockPrice
                }
                return StoreItem(id: id, kind: kind, displayPrice: price)
            }
        }
    }

    func ownedProductIDs() async -> Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }
    func hasMockPermanentEternity() async -> Bool {
        defaults.bool(forKey: annualKey) || (defaults.stringArray(forKey: key) ?? []).contains(StoreRules.bundled.products.plusYearly)
    }
    func expireMockAnnual() {
        var owned = Set(defaults.stringArray(forKey: key) ?? [])
        if owned.remove(StoreRules.bundled.products.plusYearly) != nil { defaults.set(true, forKey: annualKey) }
        defaults.set(owned.sorted(), forKey: key)
    }
    func refundMockAnnual() {
        expireMockAnnual()
        defaults.removeObject(forKey: annualKey)
    }

    func purchase(_ item: StoreItem) async -> PurchaseOutcome {
        if case .photons = item.kind { return .failed("Use the Photon shop.") }
        var owned = Set(defaults.stringArray(forKey: key) ?? [])
        owned.insert(item.id)
        if item.kind == .plusYearly { defaults.set(true, forKey: annualKey) }
        defaults.set(owned.sorted(), forKey: key)
        return .purchased
    }

    private func readPhotonReceipts() -> [MockPhotonReceipt]? {
        guard let data = defaults.data(forKey: photonKey) else { return [] }
        return try? JSONDecoder().decode([MockPhotonReceipt].self, from: data)
    }

    func purchaseMockPhotons(_ pack: PhotonPack, saveKey: String) async -> MockPhotonReceipt? {
        guard var receipts = readPhotonReceipts() else { return nil }
        let receipt = MockPhotonReceipt(id: UUID(), pack: pack, saveKey: saveKey)
        receipts.append(receipt)
        guard let data = try? JSONEncoder().encode(receipts) else { return nil }
        defaults.set(data, forKey: photonKey)
        return receipt
    }

    func pendingMockPhotons() async -> [MockPhotonReceipt] { readPhotonReceipts() ?? [] }

    func finishMockPhotons(_ id: UUID) async {
        guard var receipts = readPhotonReceipts() else { return }
        receipts.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(receipts) { defaults.set(data, forKey: photonKey) }
    }

    func restore() async -> String? { nil }

    func observeUpdates(_ changed: @escaping @MainActor () async -> Void) {}

    func reset() { defaults.removeObject(forKey: key); defaults.removeObject(forKey: annualKey); defaults.removeObject(forKey: photonKey) }
}

/// The free and paid split: the bundled `store.json`, or a newer copy downloaded on an earlier
/// launch. A download only takes effect on the next launch, so locks never change mid-game.
enum StoreRulesSource {
    /// Set `LogiverseStoreRulesURL` in Info.plist to serve the rules remotely. Unset today.
    static var remoteURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "LogiverseStoreRulesURL") as? String).flatMap(URL.init(string:))
    }

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("store-rules.json")
    }

    static func current() -> StoreRules {
        guard let url = cacheURL, let data = try? Data(contentsOf: url), let rules = try? StoreRules.decode(data) else {
            return .bundled
        }
        return rules
    }

    static func refresh() async {
        guard let remote = remoteURL, let cache = cacheURL,
              let (data, _) = try? await URLSession.shared.data(from: remote),
              (try? StoreRules.decode(data)) != nil
        else { return }
        try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cache, options: .atomic)
    }
}
