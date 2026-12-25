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
        guard let data = bundledPuzzleResource("store"),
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

    /// Paid daily head start. Only ladder completion is pre-cleared; actual timed solves
    /// and achievements remain independent.
    public var dailyPreclearedTiers: Set<Difficulty> {
        if entitlements.hasPlus { return [.beginner, .easy] }
        if entitlements.ownsOdyssey { return [.beginner] }
        return []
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
            let mapID: ExpeditionCosmos.ID?
            if let parsed = ExpeditionCosmos.ID.parse(packID: site.ref.packID), parsed.kind == site.kind {
                mapID = parsed.id
            } else if let anomaly = JourneyAnomaly.pack(id: site.ref.packID), anomaly.levels.first == site {
                mapID = JourneyAnomaly.mapID(of: site.ref.packID)
            } else { mapID = nil }
            guard let mapID, let system = ExpeditionCosmos(id: mapID).system(of: site.kind) else { return .locked(.unavailable) }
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

    /// Automatically regenerated, directly spendable Photon Core. Retains excess after
    /// league relegation, dropout or a subscription downgrade.
    public var stored: Int
    public var since: Date
    private var refillPlan: TokenPlan?
    /// Purchased and earned Vault Photons are kept separately to protect receipt balances.
    private var purchasedReserve: Int?
    private var earnedReserve: Int?
    private var leagueCapacityBonus: Int?
    private static let maximumCapacity = TokenPlan.infinity.capacity + 100
    public var plan: TokenPlan { refillPlan ?? .standard }
    public var leagueBonus: Int { max(0, min(leagueCapacityBonus ?? 0, 100)) }
    public var capacity: Int { plan.capacity + leagueBonus }
    public var purchased: Int { max(0, purchasedReserve ?? 0) }
    public var earned: Int { max(0, min(earnedReserve ?? 0, Int.max - purchased)) }
    public var reserve: Int { purchased + earned }
    public var total: Int {
        let core = min(max(stored, 0), Self.maximumCapacity)
        return reserve > Int.max - core ? Int.max : reserve + core
    }

    public init(stored: Int? = nil, since: Date, plan: TokenPlan = .standard, purchased: Int = 0,
                earned: Int = 0, leagueBonus: Int = 0) {
        self.stored = min(max(stored ?? plan.capacity, 0), Self.maximumCapacity)
        self.since = since
        self.refillPlan = plan
        let paid = max(purchased, 0)
        self.purchasedReserve = paid
        self.earnedReserve = min(max(earned, 0), Int.max - paid)
        self.leagueCapacityBonus = min(max(leagueBonus, 0), 100)
    }

    /// A single refill clock for the Core, including league capacity. The Vault never
    /// auto-refills, spends itself, or loses Photons when the Core capacity changes.
    public func settled(at now: Date) -> TokenBank {
        guard now >= since else { return self }
        guard stored < capacity else {
            return TokenBank(stored: stored, since: now, plan: plan, purchased: purchased, earned: earned, leagueBonus: leagueBonus)
        }
        let gained = Int(min(now.timeIntervalSince(since) / plan.refill, Double(capacity - stored)))
        let balance = stored + gained
        return TokenBank(stored: balance, since: balance >= capacity ? now : since.addingTimeInterval(Double(gained) * plan.refill),
                         plan: plan, purchased: purchased, earned: earned, leagueBonus: leagueBonus)
    }

    public func changingPlan(to next: TokenPlan, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        guard next != plan else { return bank }
        return TokenBank(stored: bank.stored, since: max(now, bank.since), plan: next,
                         purchased: bank.purchased, earned: bank.earned, leagueBonus: bank.leagueBonus)
    }

    /// Settle the old capacity at the actual change boundary before changing it.
    public func changingLeagueBonus(to next: Int, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan,
                         purchased: bank.purchased, earned: bank.earned, leagueBonus: next).settled(at: now)
    }

    public func available(at now: Date) -> Int { settled(at: now).stored }
    public func nextRefill(at now: Date) -> Date? {
        let bank = settled(at: now)
        return bank.stored >= bank.capacity ? nil : bank.since.addingTimeInterval(plan.refill)
    }

    public func spending(_ count: Int = 1, at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        guard count > 0, bank.stored >= count else { return nil }
        return TokenBank(stored: bank.stored-count, since: bank.since,
                         plan: plan, purchased: bank.purchased, earned: bank.earned, leagueBonus: bank.leagueBonus)
    }

    /// Deliberate manual refill: use weekly earned Vault Photons before purchased ones.
    public func refillingFromReserve(at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        let amount = min(max(bank.capacity - bank.stored, 0), bank.reserve)
        guard amount > 0 else { return nil }
        let fromEarned = min(amount, bank.earned)
        return TokenBank(stored: bank.stored + amount, since: bank.since,
                         plan: plan, purchased: bank.purchased - (amount - fromEarned),
                         earned: bank.earned - fromEarned, leagueBonus: bank.leagueBonus).settled(at: now)
    }

    public func addingAdTokens(at now: Date) -> TokenBank {
        let bank = settled(at: now)
        guard plan == .standard, bank.stored < bank.capacity else { return bank }
        return TokenBank(stored: min(bank.capacity, bank.stored + Self.perAd), since: bank.since,
                         plan: plan, purchased: bank.purchased, earned: bank.earned, leagueBonus: bank.leagueBonus).settled(at: now)
    }

    public func canOfferAd(for cost: Int, at now: Date) -> Bool {
        cost > 0 && plan == .standard && settled(at: now).total < cost
    }

    /// Weekly league awards accumulate in the manual Vault without affecting capacity.
    public func addingLeagueReward(_ count: Int, at now: Date) -> TokenBank {
        let bank = settled(at: now)
        let amount = min(max(count, 0), Int.max - bank.reserve)
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan, purchased: bank.purchased,
                         earned: bank.earned + amount, leagueBonus: bank.leagueBonus)
    }

    public func addingPurchased(_ count: Int, at now: Date) -> TokenBank? {
        let bank = settled(at: now)
        guard count > 0, count <= Int.max - bank.reserve else { return nil }
        return TokenBank(stored: bank.stored, since: bank.since, plan: bank.plan, purchased: bank.purchased + count,
                         earned: bank.earned, leagueBonus: bank.leagueBonus)
    }

}
