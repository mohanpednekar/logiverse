import Foundation

/// Prepared calibrated competition recipe, deliberately separate from V4.
/// A caller must not switch an existing occurrence to V5 or reveal an
/// unannounced private prewarm board. Canonical ranked runtime remains off.
public enum WeeklyLeaguePolicyV5 {
    public static let version = 5
    public static let generatorVersion = CalibratedPuzzleGenerator.version

    public static func announced(week: LeagueWeek, league: League) -> [WeeklyLeaguePolicy.Slot]? {
        let seed = Seeds.combine(0x5745454B4C590005,UInt64(bitPattern:Int64(week.monday.dayNumber)),UInt64(league.rawValue))
        var rng = SeededRandom(seed:seed)
        let tiers = rng.shuffled(Array(WeeklyLeaguePolicy.tiers(in:league).prefix(5)))
        let ordinary = tiers.compactMap(\.difficulty)
        guard ordinary.count == 5,
              let families = CalibratedModePolicy.leagueFamilies(tiers:ordinary,seed:seed,
                  certifiedFamilies:Set(PuzzleKind.releasedKindsV1)),
              families.count == 5 else { return nil }
        return zip(families,tiers).enumerated().map { index,pair in
            .init(number:index+1,family:pair.0,tier:pair.1,releasedOn:week.monday.offset(by:index))
        }
    }

    public static func singularSlot(week: LeagueWeek, league: League, completed: Set<Int>, ranked: Bool) -> WeeklyLeaguePolicy.Slot? {
        guard ranked, league == .singularity, Set(1...5).isSubset(of:completed),
              !CalibratedSingularGenerator.demonstratedFamilies.isEmpty else { return nil }
        var rng = SeededRandom(seed:Seeds.combine(0x4556454E54485635,UInt64(bitPattern:Int64(week.monday.dayNumber))))
        let family = CalibratedSingularGenerator.demonstratedFamilies[rng.int(below:CalibratedSingularGenerator.demonstratedFamilies.count)]
        return .init(number:6,family:family,tier:.singular,releasedOn:week.monday.offset(by:4))
    }

    /// Offline/private preparation, not Start. The canonical provider must
    /// retain this exact versioned board/ref and admit it transactionally.
    /// An unavailable result never consumes an attempt and never falls back
    /// to another band. The sixth descriptor is unavailable before the
    /// event horizon is crossed. Historical scoring/benefits are unchanged.
    public static func prepareAttempt(week: LeagueWeek, league: League, slot: WeeklyLeaguePolicy.Slot,
                                      playerKey:UInt64, ordinal:Int, completed:Set<Int>, ranked:Bool,
                                      excluding boardKeys:Set<UInt64> = [], policyVersion: Int = version) -> WeeklyLeagueAttempt? {
        guard WeeklyLeaguePolicy.usesCalibratedBoards(policyVersion),
              (!WeeklyLeaguePolicy.usesFixedCorrections(policyVersion) || week.monday >= WeeklyLeaguePolicy.fixedCorrectionMonday),
              playerKey != 0, (1...5).contains(ordinal), let first = announced(week:week,league:league)
        else { return nil }
        let eligible = slot.tier == .singular
            ? singularSlot(week:week,league:league,completed:completed,ranked:ranked) == slot
            : first.contains(slot)
        guard eligible else { return nil }
        for variant in 0..<2 {
            let seed = Seeds.combine(0x5745454B42440005,UInt64(bitPattern:Int64(week.monday.dayNumber)),
                UInt64(league.rawValue),UInt64(slot.number),playerKey,UInt64(ordinal),UInt64(variant),UInt64(generatorVersion))
            let p: Puzzle?
            if slot.tier == .singular {
                p = CalibratedSingularGenerator.prepare(seed:seed)
            } else if let tier = slot.tier.difficulty {
                p = CalibratedPuzzleGenerator.prepare(kind:slot.family,difficulty:tier,seed:seed)
            } else { return nil }
            guard let p, p.kind == slot.family, let recipe = p.calibratedRecipe,
                  recipe.version == generatorVersion,
                  let key = WeeklyLeagueLedger.boardKey(p), !boardKeys.contains(key)
            else { continue }
            if slot.tier == .singular {
                guard recipe.source == .singularGuided else { continue }
            } else {
                guard p.difficulty == slot.tier.difficulty, recipe.source != .singularGuided else { continue }
            }
            // Use the existing ideal reference and approved weighted score
            // calculation, not an extra penalty based on proof runtime.
            return .init(week:week,league:league,slot:slot,ordinal:ordinal,playerKey:playerKey,
                         version:policyVersion,generatorVersion:generatorVersion,puzzle:p,
                         reference:LeagueScoring.reference(for:p))
        }
        return nil
    }
}
