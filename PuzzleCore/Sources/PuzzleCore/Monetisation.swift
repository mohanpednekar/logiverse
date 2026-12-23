import Foundation

// What's free and what's paid in Logiverse. Pure rules, no store code: the app asks these
// types what a player may open, and its purchase layer only reports what they own.
//
// Paid access changes solo convenience and puzzle eligibility; competitive play stays equal.

/// The free and paid split. Bundled as `Resources/store.json` and decodable from a downloaded
/// copy, so the split can change without an app release. Prices live in the App Store.
public struct StoreRules: Codable, Hashable, Sendable {
    /// The first day of the daily archive. No dailies exist before it.
    public var launchDay: DayKey
    /// How many days of dailies, today included, everyone can play. Older days need Plus.
    public var freeArchiveDays: Int
    /// The opening levels of every pack that everyone can play.
    public var freeLevelsPerPack: Int
    /// Packs that are free in full (none at launch).
    public var freePacks: [String]
    /// Quick-play difficulties that need Plus, by raw value. Unknown names are ignored, so a
    /// newer file still loads in an older app.
    public var plusDifficulties: [String]
    /// Skies in Plus, by id. Missing means the standard three. Streak skies are earned and
    /// can't be put in Plus.
    public var plusSkies: [String]?
    /// Whether the by-difficulty stats are in Plus. Missing means yes.
    public var plusStats: Bool?
    /// Expedition star systems that are free, by id. Every other system, new ones included, is in
    /// Logiverse Eternity. Missing means the standard one.
    public var freeSystems: [String]?
    public var streak: StreakRules
    public var products: ProductIDs

    public struct ProductIDs: Codable, Hashable, Sendable {
        public var plusMonthly: String
        public var plusYearly: String
        /// A pack's product is this prefix plus its id, with hyphens as underscores.
        public var packPrefix: String
        /// The one-time purchase that opens every Expedition system. Missing means the standard id.
        public var odyssey: String?
    }

    public var plusProductIDs: [String] { [products.plusYearly, products.plusMonthly] }

    /// The product id of Logiverse Eternity: every Expedition system, bought once.
    public var odysseyProductID: String { products.odyssey ?? Self.standardOdysseyProductID }

    /// Whether an Expedition system is sold in Logiverse Eternity rather than free.
    public func needsOdyssey(_ system: Expedition.StarSystem) -> Bool {
        !(freeSystems ?? Self.standardFreeSystems).contains(system.id)
    }

    /// The App Store product that unlocks a pack. App Store product ids allow letters,
    /// digits, dots and underscores only.
    public func productID(forPack packID: String) -> String {
        products.packPrefix + packID.replacingOccurrences(of: "-", with: "_")
    }

    /// The pack a product id unlocks, if it is a pack product.
    public func packID(forProduct productID: String) -> String? {
        guard productID.hasPrefix(products.packPrefix) else { return nil }
        let id = productID.dropFirst(products.packPrefix.count).replacingOccurrences(of: "_", with: "-")
        return id.isEmpty ? nil : id
    }

    public func needsPlus(_ difficulty: Difficulty) -> Bool { plusDifficulties.contains(difficulty.rawValue) }

    public static let standardPlusSkies = ["deep-ocean", "ember", "eclipse"]
    public static let standardFreeSystems = ["lumen"]
    public static let standardOdysseyProductID = "com.mohanpednekar.logiverse.odyssey"

    public func needsPlus(_ feature: PlusFeature) -> Bool {
        switch feature {
        case .sky(let id): (plusSkies ?? Self.standardPlusSkies).contains(id)
        case .deepStats: plusStats ?? true
        case .dailyExtras: true
        }
    }

    /// The bundled rules. Never fails at runtime: `MonetisationTests` checks the shipped file,
    /// and a broken file falls back to `standard`.
    public static let bundled: StoreRules = {
        guard let url = Bundle.module.url(forResource: "store", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rules = try? decode(data)
        else { return standard }
        return rules
    }()

    public static func decode(_ data: Data) throws -> StoreRules {
        let rules = try JSONDecoder().decode(StoreRules.self, from: data)
        guard rules.freeArchiveDays >= 1, rules.freeLevelsPerPack >= 0 else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "free allowances must not be negative"))
        }
        return rules
    }

    /// The split Mohan chose on 21 Dec 2026 (Odyssey added on 22 Dec), also used if the bundled file can't load.
    public static let standard = StoreRules(
        launchDay: DayKey(year: 2026, month: 12, day: 21),
        freeArchiveDays: 7,
        freeLevelsPerPack: 3,
        freePacks: [],
        plusDifficulties: [],
        plusSkies: standardPlusSkies,
        plusStats: true,
        freeSystems: standardFreeSystems,
        streak: .standard,
        products: ProductIDs(plusMonthly: "com.mohanpednekar.logiverse.plus.monthly",
                             plusYearly: "com.mohanpednekar.logiverse.plus.yearly",
                             packPrefix: "com.mohanpednekar.logiverse.pack.",
                             odyssey: standardOdysseyProductID)
    )
}

/// What a player owns, as the purchase layer reports it.
public struct Entitlements: Hashable, Sendable {
    /// Has Logiverse Infinity, the subscription. Code, `store.json` keys and product ids keep its
    /// older name, Plus; players never see that name.
    public var hasPlus: Bool
    /// Bought Logiverse Eternity, the one-time purchase that opens every Expedition system.
    public var ownsOdyssey: Bool
    public var ownedPacks: Set<String>
    /// Single pack levels opened with streak keys.
    public var keyedLevels: Set<PackLevelRef>

    public init(hasPlus: Bool = false, ownsOdyssey: Bool = false, ownedPacks: Set<String> = [],
                keyedLevels: Set<PackLevelRef> = []) {
        self.hasPlus = hasPlus
        self.ownsOdyssey = ownsOdyssey
        self.ownedPacks = ownedPacks
        self.keyedLevels = keyedLevels
    }

    public var tokenPlan: TokenPlan { hasPlus ? .infinity : .standard }
    public var ownsAllContent: Bool { hasPlus || ownsOdyssey }

    public static let none = Entitlements()
}

/// Whether something can be played, and if not, what would open it.
public enum Access: Hashable, Sendable {
    /// Free for everyone.
    case free
    /// Open because the player bought it, has Plus, or used a streak key on it.
    case unlocked
    case locked(Lock)

    public var isPlayable: Bool {
        if case .locked = self { return false }
        return true
    }
}

public enum Lock: Hashable, Sendable {
    /// The rest of a pack: buy the pack, get Plus, or use a streak key on one level.
    case pack(String)
    /// A daily older than the free window.
    case archive
    /// A quick-play difficulty in Plus.
    case difficulty
    /// A day before launch or after today: there is nothing to play.
    case unavailable
    /// A daily ladder level that isn't open yet that day: clear the level named here first (or
    /// master it on three days in a row).
    case ladder(Difficulty)
    case prerequisite(Difficulty)
    /// A look or an extra in Plus.
    case feature(PlusFeature)
    /// An Expedition system in Logiverse Eternity: buy Odyssey, or have Infinity.
    case odyssey
}

/// Looks and extras that the store rules can put in Plus. None of them changes play.
public enum PlusFeature: Hashable, Sendable {
    /// A sky behind every screen, by id.
    case sky(String)
    /// Solves, average time and hint-free share by difficulty.
    case deepStats
    /// The rest of a cleared daily tier's puzzle types, played for fun with no reward.
    case dailyExtras
}

public struct AccessPolicy: Sendable {
    public let rules: StoreRules
    public let entitlements: Entitlements

    public init(rules: StoreRules = .bundled, entitlements: Entitlements) {
        self.rules = rules
        self.entitlements = entitlements
    }

    public func access(to level: PackLevelRef) -> Access {
        PackCatalog.bundled.level(level) == nil ? .locked(.unavailable) : .free
    }

    /// Whether the whole pack is open to this player.
    public func ownsAll(of pack: PuzzlePack) -> Bool {
        pack.levels.allSatisfy { access(to: $0.ref).isPlayable }
    }

    public func access(to feature: PlusFeature) -> Access {
        guard rules.needsPlus(feature) else { return .free }
        if feature == .dailyExtras && entitlements.ownsAllContent { return .unlocked }
        return entitlements.hasPlus ? .unlocked : .locked(.feature(feature))
    }

    /// Dailies: today and the rest of the free window are free; older days back to launch
    /// are in Plus. Every daily keeps its own difficulty, Hard included.
    public func access(toDaily day: DayKey, today: DayKey) -> Access {
        // Today's dailies are always free, even on a device whose clock is before launch.
        if day == today { return .free }
        guard day < today, day >= rules.launchDay else { return .locked(.unavailable) }
        if day.days(to: today) < rules.freeArchiveDays { return .free }
        return entitlements.ownsAllContent ? .unlocked : .locked(.archive)
    }

    /// Quick play and daily ladder tiers. Lunar to Stellar are free; Galactic and Cosmic are in Plus.
    public func access(to difficulty: Difficulty) -> Access {
        .free
    }

    public func attemptCost(_ difficulty: Difficulty, retry: Bool = false) -> Int {
        if entitlements.hasPlus && [.beginner, .easy, .medium].contains(difficulty) { return 0 }
        if entitlements.ownsOdyssey && difficulty == .beginner { return 0 }
        if retry || entitlements.ownsAllContent { return 1 }
        return TokenBank.cost(for: difficulty) ?? 1
    }

    /// Expedition systems: the first is free; the rest are in Logiverse Eternity, which Infinity
    /// includes. This is only whether the player may enter a system. The route
    /// (`Expedition.openSystems`) still has to reach it, and each site keeps its own difficulty gate.
    public func access(to system: Expedition.StarSystem) -> Access {
        guard rules.needsOdyssey(system) else { return .free }
        return entitlements.hasPlus || entitlements.ownsOdyssey ? .unlocked : .locked(.odyssey)
    }

    /// An Expedition landing site that the route has opened. A site the player has `started`
    /// (explored, or with a game under way) stays theirs, whatever they own now.
    public func access(toSite site: PackLevel, started: Bool) -> Access {
        if !started {
            guard let parsed = ExpeditionCosmos.ID.parse(packID: site.ref.packID),
                  parsed.kind == site.kind,
                  let system = ExpeditionCosmos(id: parsed.id).system(of: parsed.kind) else { return .locked(.unavailable) }
            let entry = access(to: system)
            guard entry.isPlayable else { return entry }
        }
        return .free
    }

    /// Whether rewarded ads can replenish the token bank.
    public var hintNeedsAd: Bool { !entitlements.hasPlus }

    /// Days in the archive, newest first: every day from launch to today.
    public func archiveDays(today: DayKey) -> [DayKey] {
        guard today >= rules.launchDay else { return [] }
        return (0...rules.launchDay.days(to: today)).map { today.offset(by: -$0) }
    }
}

/// Shared solo token bank; Infinity trades ad access for faster, larger refills.
public enum TokenPlan: String, Codable, Hashable, Sendable {
    case standard, infinity
    public var capacity: Int { self == .infinity ? 30 : 10 }
    public var refill: TimeInterval { self == .infinity ? 1200 : 3600 }
}

public struct TokenBank: Codable, Hashable, Sendable {
    public static let capacity = 10
    public static let refill: TimeInterval = 3600
    /// Tokens for one hint.
    public static let perHint = 1
    /// Tokens for one Check (clearing mistakes, or stepping back in a move puzzle).
    public static let perCheck = 1
    /// Tokens one ad gives.
    public static let perAd = 5

    /// First-attempt cost for a standard free player.
    public static func cost(for difficulty: Difficulty) -> Int? {
        switch difficulty {
        case .hard: 2
        case .expert: 3
        default: 1
        }
    }

    /// Regenerated balance, including retained excess after a plan downgrade.
    public var stored: Int
    public var since: Date
    private var refillPlan: TokenPlan?
    /// Optional for older saves. Paid Photons never expire.
    private var purchasedReserve: Int?
    private var earnedReserve: Int?
    private var automaticReserveCapacity: Int?
    public var plan: TokenPlan { refillPlan ?? .standard }
    public var reserveCapacity: Int { max(0, min(automaticReserveCapacity ?? 0, 100)) }
    public var purchased: Int { max(0, min(purchasedReserve ?? 0, Int.max - TokenPlan.infinity.capacity)) }
    public var earned: Int { max(0, min(earnedReserve ?? 0, Int.max - TokenPlan.infinity.capacity - purchased)) }
    public var reserve: Int { purchased + earned }
    public var total: Int { min(max(stored, 0), TokenPlan.infinity.capacity) + reserve }
    private var vacancies: Int { max(0, plan.capacity - stored) + min(max(0, reserveCapacity - earned), Int.max - TokenPlan.infinity.capacity - reserve) }

    public init(stored: Int? = nil, since: Date, plan: TokenPlan = .standard, purchased: Int = 0,
                earned: Int = 0, reserveCapacity: Int = 0) {
        self.stored = min(max(stored ?? plan.capacity, 0), TokenPlan.infinity.capacity)
        self.since = since
        self.refillPlan = plan
        let paid = min(max(purchased, 0), Int.max - TokenPlan.infinity.capacity)
        self.purchasedReserve = paid
        self.earnedReserve = min(max(earned, 0), Int.max - TokenPlan.infinity.capacity - paid)
        self.automaticReserveCapacity = min(max(reserveCapacity, 0), 100)
    }

    /// One refill clock: fill active first, then the earned reserve up to the league cap.
    /// Paid reserve never blocks overflow. A cap reduction never deletes existing Photons.
    public func settled(at now: Date) -> TokenBank {
        guard now >= since else { return self }
        guard vacancies > 0 else {
            return TokenBank(stored: stored, since: now, plan: plan, purchased: purchased, earned: earned, reserveCapacity: reserveCapacity)
        }
        let gained = Int(min(now.timeIntervalSince(since) / plan.refill, Double(vacancies)))
        let activeGain = min(max(0, plan.capacity - stored), gained)
        let reserveGain = gained - activeGain
        return TokenBank(stored: stored + activeGain,
                         since: gained >= vacancies ? now : since.addingTimeInterval(Double(gained) * plan.refill),
                         plan: plan, purchased: purchased, earned: earned + reserveGain, reserveCapacity: reserveCapacity)
    }

    public func changingPlan(to next: TokenPlan, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        guard next != plan else { return bank }
        return TokenBank(stored: bank.stored, since: max(now, bank.since), plan: next,
                         purchased: bank.purchased, earned: bank.earned, reserveCapacity: bank.reserveCapacity)
    }

    /// Settle the old capacity at the actual change boundary before changing it.
    public func changingReserveCapacity(to next: Int, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan,
                         purchased: bank.purchased, earned: bank.earned, reserveCapacity: next)
    }

    public func available(at now: Date) -> Int { settled(at: now).stored }
    public func nextRefill(at now: Date) -> Date? {
        let bank = settled(at: now)
        return bank.vacancies == 0 ? nil : bank.since.addingTimeInterval(plan.refill)
    }

    /// Gameplay spends active Photons only. Neither reserve is ever used automatically.
    public func spending(_ count: Int = 1, at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        guard count > 0, bank.stored >= count else { return nil }
        return TokenBank(stored: bank.stored-count, since: bank.since,
                         plan: plan, purchased: bank.purchased, earned: bank.earned, reserveCapacity: bank.reserveCapacity)
    }

    /// Deliberate manual refill: use earned Photons before purchased ones.
    public func refillingFromReserve(at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        let amount = min(max(plan.capacity - bank.stored, 0), bank.reserve)
        guard amount > 0 else { return nil }
        let fromEarned = min(amount, bank.earned)
        return TokenBank(stored: bank.stored + amount, since: bank.since,
                         plan: plan, purchased: bank.purchased - (amount - fromEarned),
                         earned: bank.earned - fromEarned, reserveCapacity: bank.reserveCapacity).settled(at: now)
    }

    public func addingAdTokens(at now: Date) -> TokenBank {
        let bank = settled(at: now)
        guard plan == .standard, bank.stored < plan.capacity else { return bank }
        return TokenBank(stored: min(plan.capacity, bank.stored + Self.perAd), since: bank.since,
                         plan: plan, purchased: bank.purchased, earned: bank.earned, reserveCapacity: bank.reserveCapacity).settled(at: now)
    }

    public func canOfferAd(for cost: Int, at now: Date) -> Bool {
        cost > 0 && plan == .standard && settled(at: now).total < cost
    }

    /// Weekly rewards may exceed the automatic refill cap; excess is retained.
    public func addingLeagueReward(_ count: Int, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        let amount = min(max(count, 0), Int.max - TokenPlan.infinity.capacity - bank.reserve)
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan, purchased: bank.purchased,
                         earned: bank.earned + amount, reserveCapacity: bank.reserveCapacity).settled(at: now)
    }

    /// Credits only to purchased reserve. Refuse overflow rather than partially credit a pack.
    public func addingPurchased(_ count: Int, at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        guard count > 0, count <= Int.max - TokenPlan.infinity.capacity - bank.reserve else { return nil }
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan, purchased: bank.purchased + count,
                         earned: bank.earned, reserveCapacity: bank.reserveCapacity)
    }

}
