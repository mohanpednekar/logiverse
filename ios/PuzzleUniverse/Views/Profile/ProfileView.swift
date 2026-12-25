import PuzzleCore
import SwiftUI

/// Profile: totals at a glance and one tile per planet. A planet's full records and the
/// settings each open on their own page, so this screen stays a single screen.
struct ProfileView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false
    @State private var showEternity = false
    @State private var showPhotonShop = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let packs = PackCatalog.bundled.packs
        let packsDone = packs.reduce(0) { $0 + (WorldCollectionID.parse(store.activeWorldCollection($1).id)?.cycle ?? 0) }
        let streak = store.streak(today: today)
        let summary = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        TabScreen {
            TabHeader(title: "Profile") {
                // Opening the Plus page is navigation: no haptic.
                Button { showPlus = true } label: {
                    Label(purchases.hasPlus ? "Infinity" : "Get Infinity", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(plusGold)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(plusGold.opacity(0.15), in: Capsule())
                        .overlay(Capsule().strokeBorder(plusGold.opacity(0.4)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(purchases.hasPlus ? "Logiverse Infinity, active" : "Get Logiverse Infinity")
                .accessibilityIdentifier("profile-plus")
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Theme.panel, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.panelStroke))
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("profile-settings")
            }

            AdaptivePair {
                summary {
                    SummaryTile(title: "Solved", value: "\(store.totalSolved)", symbol: "checkmark.seal.fill", tint: .green)
                    // The streak's freezes, keys and badges open on their own page: navigation, no haptic.
                    NavigationLink {
                        StreakDetailView(today: today)
                    } label: {
                        SummaryTile(title: "Day streak", value: "\(streak.current)", symbol: "flame.fill", tint: .orange)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("profile-streak")
                    SummaryTile(title: "Collections", value: "\(packsDone)", symbol: "rosette",
                                tint: Color(red: 0.78, green: 0.70, blue: 1.0))
                }

                Button { showPhotonShop = true } label: {
                    HStack {
                        Label("Photon Vault", systemImage: "sun.max.fill")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(store.tokensNow.reserve.formatted()).font(.subheadline.monospacedDigit())
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-photons")

                Button { showEternity = true } label: {
                    Label(purchases.ownsOdyssey ? "Eternity · Owned" : "Eternity · One-time unlock", systemImage: "infinity")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-eternity")

                // Every past daily challenge, by the streak that they can mend. Opening it is
                // navigation: no haptic.
                NavigationLink {
                    ArchiveView(today: today)
                } label: {
                    ArchiveTile()
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("profile-archive")

                // Friends, leaderboards and challenges. Opening it is navigation: no haptic.
                NavigationLink {
                    FriendsView()
                } label: {
                    HStack {
                        Label("Friends", systemImage: "person.2.fill")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-friends")

            } trailing: {
                if let honor = store.journeyHonors.first(where: { $0.id == store.settings.journeyTitle && $0.kind == .cosmicTitle }) {
                    Text(honor.name).font(.headline).foregroundStyle(.mint)
                }
                NavigationLink { HallOfFameView() } label: {
                    HStack {
                        Label("Hall of Fame", systemImage: "trophy.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.yellow)
                        Spacer()
                        Text(store.journeyHonors.count.formatted()).font(.subheadline.monospacedDigit())
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .padding(12)
                    .frame(minHeight: 44)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-hall-of-fame")
                SectionTitle(text: "Achievements")
                // Opening the achievements is navigation: no haptic.
                NavigationLink {
                    AchievementsView()
                } label: {
                    AchievementsTile(progress: store.achievements)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("profile-achievements")

                SectionTitle(text: "Planets")
                // Records read as a table, one row per planet, so they don't look like free play's planets.
                LazyVStack(spacing: 0) {
                    ForEach(Array((store.allowsInternalPuzzlePreview ? PuzzleKind.internalSoloKindsV1 : PuzzleKind.releasedKindsV1).enumerated()), id: \.element) { index, kind in
                        if index > 0 {
                            Divider().overlay(Theme.panelStroke).padding(.leading, 52)
                        }
                        // Opening a planet's records is navigation: no haptic.
                        NavigationLink {
                            KindStatsView(kind: kind)
                        } label: {
                            KindStatTile(kind: kind, stats: store.stats(for: kind))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("profile-kind-\(kind.rawValue)")
                    }
                }
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView()
                .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showEternity) {
            OdysseyView()
                .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showPhotonShop) { PhotonShopView() }
    }

    private var plusGold: Color { Color(red: 1.0, green: 0.80, blue: 0.36) }
}

private struct SummaryTile: View {
    @ScaledMetric(relativeTo: .headline) private var iconHeight: CGFloat = 26
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(height: iconHeight)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .cosmicCard(tint, radius: 16, emphasis: 0.7)
        .accessibilityElement(children: .combine)
    }
}

/// The way into the Archive.
private struct ArchiveTile: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar")
                .font(.title3)
                .foregroundStyle(.cyan)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Archive")
                    .font(.subheadline.weight(.semibold))
                Text("Past puzzles · Repairs")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.4))
        }
        .padding(14)
        .cosmicCard(.cyan, radius: 18, emphasis: 0.7)
        .accessibilityElement(children: .combine)
    }
}

/// One planet's row in the records table: its name, how many solved and the best time.
private struct KindStatTile: View {
    let kind: PuzzleKind
    let stats: KindStats
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 26

    private var best: TimeInterval? { stats.bestTimes.values.min() }

    var body: some View {
        HStack(spacing: 12) {
            PlanetDot(kind: kind, size: dot)
            Text(kind.displayName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(stats.solved > 0 ? .white : .white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(stats.solved == 0 ? "–" : "\(stats.solved)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(stats.solved > 0 ? kind.color : .white.opacity(0.35))
                if let best {
                    Text("best \(best.clockString)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.displayName), \(stats.solved == 0 ? "not solved yet" : "\(stats.solved) solved")\(best.map { ", best time \($0.clockString)" } ?? "")")
    }
}

struct KindStatsView: View {
    let kind: PuzzleKind
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false

    var body: some View {
        let s = store.stats(for: kind)
        List {
            Section {
                HStack(spacing: 14) {
                    PlanetBadge(kind: kind, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.planetName).font(.headline).foregroundStyle(kind.color)
                        Text(kind.tagline).font(.footnote).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section("Progress") {
                LabeledContent("Solved", value: "\(s.solved) of \(s.started) started")
                LabeledContent("Average time", value: s.averageTime?.clockString ?? "—")
            }
            Section("Best times") {
                ForEach(Difficulty.allCases) { d in
                    LabeledContent(d.displayName, value: s.bestTimes[d]?.clockString ?? "—")
                }
            }
            Section {
                if purchases.policy(for: store).access(to: .deepStats).isPlayable {
                    ForEach(Difficulty.allCases) { d in
                        let level = s.byDifficulty?[d] ?? DifficultyStats()
                        LabeledContent(d.displayName) {
                            Text(detail(level)).font(.footnote.monospacedDigit())
                        }
                        .accessibilityIdentifier("stats-\(d.rawValue)")
                    }
                } else {
                    // Opening the Plus page is navigation: no haptic.
                    Button { showPlus = true } label: {
                        Label("Solves, average times and hint-free solves for each difficulty come with Infinity.",
                              systemImage: "chart.bar.xaxis")
                            .font(.footnote)
                    }
                    .accessibilityIdentifier("stats-plus")
                }
            } header: {
                Text("By difficulty")
            } footer: {
                Text("Counted from your first solve after this update.")
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Logiverse Infinity adds deeper stats for every planet. Your records and best times stay free.")
                .presentationBackground(.ultraThinMaterial)
        }
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { StarfieldBackground(accent: kind.color) }
        .clearsTabBar()
        .navigationTitle(kind.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detail(_ level: DifficultyStats) -> String {
        guard level.solved > 0, let unaided = level.unaidedShare else { return "—" }
        let average = level.averageTime.map { " · avg \($0.clockString)" } ?? ""
        return "\(level.solved) solved\(average) · \(Int((unaided * 100).rounded()))% without hints"
    }
}

struct SettingsView: View {
    @Environment(CanonicalSoloAuthority.self) private var authority: CanonicalSoloAuthority?
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var confirmReset = false
    @State private var storeMessage: String?

    var body: some View {
        @Bindable var store = store
        Form {
            Section("Gameplay") {
                Toggle("Highlight rule conflicts", isOn: $store.settings.highlightConflicts)
                Toggle("Highlight row, column & box", isOn: $store.settings.highlightPeers)
                Toggle("Haptic feedback", isOn: $store.settings.haptics)
                    // Turning haptics on gives a taste of them; turning them off stays silent.
                    .onChange(of: store.settings.haptics) { _, isOn in if isOn { Haptics.shared.play(.toggle, playsSound: false) } }
                Toggle("Sound effects", isOn: $store.settings.sounds)
                    .accessibilityIdentifier("settings-sounds")
                    .onChange(of: store.settings.sounds) { _, enabled in
                        if enabled { GameSounds.shared.play(.toggle) }
                        else { GameSounds.shared.stopAll() }
                    }
                Toggle("Music", isOn: $store.settings.music)
                    .accessibilityIdentifier("settings-music")
                HStack {
                    Text("Music volume")
                    Slider(value: $store.settings.ambientVolume, in: 0...1)
                        .accessibilityLabel("Music volume")
                        .accessibilityIdentifier("settings-music-volume")
                }
                .foregroundStyle(store.settings.music ? Color.primary : Color.secondary)
            }
            Section {
                SkyPicker(today: store.currentGameDay)
            } header: {
                Text("Sky")
            } footer: {
                Text("Skies are looks only. Four are earned with streaks and three come with Infinity.")
            }
            if authority == nil {
            Section {
                Button("Restore purchases") {
                    Task { storeMessage = await purchases.restore() ?? "Purchases are up to date." }
                }
                .accessibilityIdentifier("settings-restore")
                if purchases.isTestStore {
                    Button("Reset test purchases", role: .destructive) {
                        Haptics.shared.play(.destructive)
                        Task { await purchases.resetTestPurchases(store: store) }
                    }
                }
            } header: {
                Text("Purchases")
            } footer: {
                if let storeMessage {
                    Text(storeMessage)
                } else if purchases.isTestStore {
                    Text("This build uses a test store: purchases are free and stay on this device.")
                }
            }
            Section {
                Button("Reset all progress", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Every puzzle in Logiverse is generated on your device and automatically verified to have exactly one solution.")
            }
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.versionString)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { StarfieldBackground() }
        .clearsTabBar()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Reset all statistics, streaks and saved games?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                Haptics.shared.play(.destructive)
                guard authority == nil else { return }
                store.resetAll()
            }
        }
    }
}

extension Bundle {
    var versionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}

/// Streak is a live view of earned progression, not a marketing explanation.
struct StreakDetailView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The reward whose tile opened the sky.
    @State private var opened: SkyReward?
    @State private var month: CalendarMonth?
    @State private var showAccess = false
    @State private var showRules = false

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 130 : 84), spacing: 8)]
    }

    var body: some View {
        let streak = store.streak(today: today)
        let sky = store.publicSky(today: today)
        let rules = purchases.rules.streak
        let policy = purchases.policy(for: store)
        let months = policy.calendarMonths(today: today)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero(streak, milestones: rules.milestones)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 8) {
                    SummaryTile(title: "Freezes", value: "\(streak.freezes)/\(streak.freezeSlots)", symbol: "snowflake", tint: .cyan)
                    SummaryTile(title: "Keys", value: "\(store.keysAvailable(today: today))", symbol: "key.fill", tint: .yellow)
                }

                // Three across and two down, as in the sky itself. Each opens the sky with its
                // newest reward chosen: navigation, no haptic.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 8) {
                    ForEach(SkyReward.allCases) { reward in
                        let count = reward.count(in: sky)
                        Button { opened = reward } label: {
                            SummaryTile(title: count == 1 ? reward.name : reward.plural, value: "\(count)",
                                        symbol: reward.symbol, tint: reward.tint)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("\(count) \(count == 1 ? reward.name : reward.plural)")
                        .accessibilityHint(count == 0 ? "Opens the sky and says how to earn one." : "Opens the sky on the newest.")
                        .accessibilityIdentifier("streak-\(String(describing: reward))")
                    }
                }

                NavigationLink { HallOfFameView() } label: {
                    HStack {
                        Label("Hall of Fame", systemImage: "trophy.fill").font(.headline).foregroundStyle(.yellow)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .padding(12).frame(minHeight: 44)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("streak-hall-of-fame")

                SectionTitle(text: "Milestones")
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(rules.milestones, id: \.self) { days in
                        let earned = streak.milestonesReached.contains(days)
                        Label("\(days)d", systemImage: earned ? "rosette" : "lock.fill")
                            .font(.headline.monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .foregroundStyle(earned ? .yellow : .white.opacity(0.5))
                            .background(Theme.panel, in: Capsule())
                            .accessibilityLabel("\(days) day milestone, \(earned ? "earned" : "not earned")")
                    }
                }

                if !months.isEmpty {
                    SectionTitle(text: "Calendar")
                    let shown = Binding(get: { month.flatMap { months.contains($0) ? $0 : nil } ?? months[months.count - 1] },
                                        set: { month = $0 })
                    ArchiveCalendar(months: months, shown: shown,
                                    isActive: { policy.isArchiveDay($0, today: today) }) { day in
                        let status = calendarStatus(day, streak: streak, policy: policy)
                        if status.locked {
                            Button { showAccess = true } label: {
                                ArchiveDateCell(day: day, isToday: day == today, status: status)
                            }.buttonStyle(PressableStyle())
                        } else {
                            NavigationLink {
                                ArchiveDayView(day: day, today: today)
                            } label: {
                                ArchiveDateCell(day: day, isToday: day == today, status: status)
                            }.buttonStyle(PressableStyle())
                        }
                    }
                    ArchiveLegend()
                    if let first = streak.stars.first,
                       let repair = streak.repairable.first(where: { $0 > first && $0 >= purchases.rules.launchDay }) {
                        NavigationLink {
                            ArchiveDayView(day: repair, today: today)
                        } label: {
                            Label("Mend \(repair.date().formatted(date: .abbreviated, time: .omitted))", systemImage: "bandage.fill")
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Theme.panel, in: Capsule())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("streak-repair")
                    }
                }

                DisclosureGroup("How streaks work", isExpanded: $showRules) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("5 daily puzzles → Star. \(DailyRewards.starsPerConstellation) consecutive stars → Constellation.")
                        Text("3 tiers → Nebula. \(DailyChallenge.tiers.count) tiers → Supernova.")
                        Text("7 consecutive Nebulae → Galaxy; 7 Supernovae → Superbubble.")
                        Text("Every \(rules.freezeEveryDays) days earns a freeze; every \(rules.keyEveryDays) days earns a key for a World puzzle. Milestones add freeze slots.")
                        Text("Mend a missed day within \(rules.repairWindowDays) days, or use a freeze automatically.")
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.vertical, 6)
                }
                .accessibilityIdentifier("streak-rules")
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .fullScreenCover(item: $opened) { SkyView(sky: sky, today: today, opening: $0) }
        .sheet(isPresented: $showAccess) {
            OdysseyView(reason: "Older daily challenges require Eternity or Infinity.")
                .presentationBackground(.ultraThinMaterial)
        }
        .background { StarfieldBackground(accent: .orange) }
        .clearsTabBar()
        .navigationTitle("Day streak")
        .navigationBarTitleDisplayMode(.inline)
        .shoulderReadout(ShoulderReadout(text: "", symbol: "", label: "", priority: 5))
    }

    private func hero(_ streak: StreakSummary, milestones: [Int]) -> some View {
        VStack(spacing: 12) {
            let figures = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 20))
            figures {
                VStack(spacing: 3) {
                    Image(systemName: "flame.fill").font(.title).foregroundStyle(.orange)
                    Text("\(streak.current)").font(.system(.largeTitle, design: .rounded, weight: .heavy).monospacedDigit())
                    Text("Current").font(.caption)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("streak-current")
                VStack(spacing: 3) {
                    Image(systemName: "trophy.fill").font(.title).foregroundStyle(.yellow)
                    Text("\(streak.best)").font(.system(.largeTitle, design: .rounded, weight: .heavy).monospacedDigit())
                    Text("Best").font(.caption)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("streak-best")
            }
            if let next = milestones.first(where: { !streak.milestonesReached.contains($0) }) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Next milestone", systemImage: "rosette").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(min(streak.current, next))/\(next)").font(.subheadline.monospacedDigit())
                    }
                    ProgressView(value: Double(min(streak.current, next)), total: Double(max(1, next))).tint(.orange)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("streak-next-milestone")
            } else {
                Label("All milestones earned", systemImage: "checkmark.seal.fill").font(.subheadline)
            }
            Label(streak.todayDone ? "Today complete" : "Today pending", systemImage: streak.todayDone ? "star.fill" : "star")
                .font(.caption.weight(.semibold)).foregroundStyle(.yellow)
        }
        .padding(14)
        .cosmicCard(.orange, radius: 20, emphasis: 0.9)
    }

    private func calendarStatus(_ day: DayKey, streak: StreakSummary, policy: AccessPolicy) -> ArchiveDayStatus {
        let tiers = DailyChallenge.tiers.filter { policy.access(to: $0).isPlayable }
        var status = ArchiveDayStatus()
        status.locked = !policy.access(toDaily: day, today: today).isPlayable && !store.hasSavedDaily(on: day)
        status.solved = store.dailyStardustCount(day, tiers: tiers)
        status.total = tiers.count * DailyChallenge.setSize
        status.applyRewards(day: day, clearedTiers: store.dailyTiersCleared(day), streak: streak)
        return status
    }
}
