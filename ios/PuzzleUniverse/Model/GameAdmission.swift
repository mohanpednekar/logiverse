import PuzzleCore

/// A single route gate for both legacy views and the canonical transaction reducer.
@MainActor
enum GameAdmission {
    static func attempt(_ route: GameRoute, store: ProgressStore) -> (difficulty: Difficulty, retry: Bool, key: String?)? {
        switch route {
        case .new(_, let difficulty, _): return (difficulty, false, nil)
        case .daily(let kind, let day, let tier):
            guard !store.hasSavedDaily(kind, day: day, tier: tier) else { return nil }
            let key = "daily|\(day.description)|\(tier.rawValue)|\(kind.rawValue)"
            return (tier, store.hasAttempted(key) || store.dailyCompleted(day, tier: tier).contains(kind), key)
        case .pack(let ref), .expedition(let ref):
            guard !store.hasSavedPack(ref), let level = PackCatalog.bundled.level(ref) ?? Expedition.level(ref) else { return nil }
            let key = "pack|\(ref.packID)|\(ref.index)"
            return (level.difficulty, store.hasAttempted(key) || store.solvedLevels(in: ref.packID).contains(ref.index), key)
        case .resume, .league: return nil
        }
    }

    static func access(_ route: GameRoute, store: ProgressStore, policy: AccessPolicy) -> Access {
        switch route {
        case .new(let kind, let difficulty, _):
            guard PuzzleKind.releasedKindsV1.contains(kind) || (store.allowsInternalPuzzlePreview) else { return .locked(.unavailable) }
            if let prior = store.prerequisite(for: kind, difficulty: difficulty) { return .locked(.prerequisite(prior)) }
            return .free
        case .daily(let kind, let day, let tier):
            guard PuzzleKind.releasedKindsV1.contains(kind) else { return .locked(.unavailable) }
            let dayAccess = policy.access(toDaily: day, today: store.currentGameDay)
            // A previously started valid puzzle remains resumable after entitlement expiry.
            guard dayAccess != .locked(.unavailable) else { return dayAccess }
            let saved = store.hasSavedDaily(kind, day: day, tier: tier)
            if saved { return .free }
            guard dayAccess.isPlayable else { return dayAccess }
            // The ladder: a level opens once the one below is cleared that day, or mastered.
            // Every way in (Today, a past day, the archive by puzzle) goes through here.
            if !saved, !store.openDailyTiers(day).contains(tier),
               let index = DailyChallenge.tiers.firstIndex(of: tier), index > 0 {
                return .locked(.ladder(DailyChallenge.tiers[index - 1]))
            }
            let tierAccess = policy.access(to: tier)
            // An attempt already paid for (ad, tokens or a streak attempt) carries on for free.
            if !tierAccess.isPlayable, saved { return .free }
            guard tierAccess.isPlayable else { return tierAccess }
            // Types beyond the player's five are Plus extras.
            return store.dailyKinds(day, tier: tier).contains(kind) ? tierAccess : policy.access(to: .dailyExtras)
        case .pack(let ref):
            guard store.isWorldLevelOpen(ref), let level = PackCatalog.bundled.level(ref) else { return .locked(.unavailable) }
            if !store.hasStartedWorldLevel(ref), let prior = store.prerequisite(for: level.kind, difficulty: level.difficulty) {
                return .locked(.prerequisite(prior))
            }
            return policy.access(to: ref)
        // A site on the route needs its system (free, or in Odyssey) and its difficulty.
        case .expedition(let ref):
            guard let site = Expedition.level(ref), store.isExpeditionSiteOpen(ref) else { return .locked(.unavailable) }
            let started = store.hasStartedExpeditionSite(ref)
            let siteAccess = policy.access(toSite: site, started: started)
            guard siteAccess.isPlayable else { return siteAccess }
            if !started, let prior = store.prerequisite(for: site.kind, difficulty: site.difficulty) {
                return .locked(.prerequisite(prior))
            }
            return siteAccess
        // A saved game was open when it started.
        case .resume(let id):
            guard let saved = store.savedSession(id: id),
                  PuzzleKind.releasedKindsV1.contains(saved.puzzle.kind) || (store.allowsInternalPuzzlePreview && saved.dailyDay == nil && saved.packLevel == nil && saved.leagueAttempt == nil) else { return .locked(.unavailable) }
            if let weekly = saved.leagueAttempt?.scored?.weekly {
                guard store.allowsInternalPuzzlePreview || store.allowsCanonicalWeeklyPreview, store.league.weeklyLedger?.openAttempt == weekly,
                      weekly.week.contains(store.currentLeagueDay) else { return .locked(.unavailable) }
            }
            return .free
        // League puzzles are free for everyone, so paying never helps a rank.
        case .league(let attempt):
            if let weekly = attempt.scored?.weekly {
                guard store.allowsInternalPuzzlePreview || store.allowsCanonicalWeeklyPreview, let ledger = store.league.weeklyLedger,
                      let entry = store.league.weeklyEntry, weekly.week.contains(store.currentLeagueDay),
                      ledger.openAttempt == weekly || ledger.preview(weekly.slot, at: store.now().timeIntervalSince1970, entry: entry) == weekly
                      else { return .locked(.unavailable) }
            }
            return .free
        }
    }
}
