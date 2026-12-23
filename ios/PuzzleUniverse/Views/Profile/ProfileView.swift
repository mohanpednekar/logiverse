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
            TabHeader(title: "Profile", subtitle: subtitle) {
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

            summary {
                SummaryTile(title: "Solved", value: "\(store.totalSolved)", symbol: "checkmark.seal.fill", tint: .green)
                // The streak's freezes, keys and badges open on their own page: navigation, no haptic.
                NavigationLink {
                    StreakDetailView(streak: streak, keys: store.keysAvailable(today: today),
                                     milestones: purchases.rules.streak.milestones, tierRewards: store.tierRewards,
                                     fullClears: store.fullClearDays.count,
                                     fullClearRun: DailyRewards.currentRun(of: store.fullClearDays, through: today),
                                     sky: store.publicSky(today: today), today: today)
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
                // A plain button only takes taps on what it draws; the gap by the Spacer counts too.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile-photons")

            Button { showEternity = true } label: {
                Label(purchases.ownsOdyssey ? "Eternity · Owned" : "Eternity · One-time unlock", systemImage: "infinity")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                ForEach(Array(PuzzleKind.allCases.enumerated()), id: \.element) { index, kind in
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

    private var subtitle: String {
        let solved = store.totalSolved
        return solved == 0 ? "Your journey across the cosmos starts here."
            : "\(solved) puzzle\(solved == 1 ? "" : "s") solved across the cosmos."
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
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
                Text("Play past daily challenges and mend your streak.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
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
                LabeledContent("Average time", value: s.solved > 0 ? (s.totalTime / Double(s.solved)).clockString : "—")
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
        guard level.solved > 0, let average = level.averageTime, let unaided = level.unaidedShare else { return "—" }
        return "\(level.solved) solved · avg \(average.clockString) · \(Int((unaided * 100).rounded()))% without hints"
    }
}

struct SettingsView: View {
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
                SkyPicker(today: DayKey(date: store.now()))
            } header: {
                Text("Sky")
            } footer: {
                Text("Skies are looks only. Four are earned with streaks and three come with Infinity.")
            }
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

/// The streak in full: freezes, keys and milestones. All of it is earned by playing, never sold,
/// and works the same with or without Plus.
private struct StreakCard: View {
    let streak: StreakSummary
    let keys: Int
    let milestones: [Int]
    let tierRewards: Int
    let fullClears: Int
    let fullClearRun: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Fact(symbol: "flame.fill", tint: .orange, value: "\(streak.best)", label: "Best streak")
                Fact(symbol: "snowflake", tint: .cyan, value: "\(streak.freezes)/\(streak.freezeSlots)", label: "Freezes")
                Fact(symbol: "key.fill", tint: .yellow, value: "\(keys)", label: "Level keys")
                Fact(symbol: "sparkles", tint: .yellow, value: "\(tierRewards)", label: DailyRewards.tierRewardPlural)
            }
            HStack(spacing: 8) {
                ForEach(milestones, id: \.self) { days in
                    let reached = streak.milestonesReached.contains(days)
                    // Badges, not a rating: a row of stars would read as one.
                    Label("\(days)", systemImage: "rosette")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(reached ? .yellow : .white.opacity(0.4))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.panel, in: Capsule())
                        .accessibilityLabel("\(days) day badge, \(reached ? "earned" : "not yet")")
                }
            }
            Text("Clear five daily challenges to add a day's star to your streak; every \(DailyRewards.starsPerConstellation) stars in a row join into a constellation (\(DailyRewards.constellations(stars: streak.stars)) so far). Clear three tiers in a day for a \(DailyRewards.tierReward.lowercased()), and all \(DailyChallenge.tiers.count) for a \(DailyRewards.fullClearReward.lowercased()) (\(fullClears) so far, \(fullClearRun) days in a row). Seven \(DailyRewards.tierRewardPlural.lowercased()) in a row form a \(DailyRewards.tierRewardGroup.lowercased()), and seven \(DailyRewards.fullClearRewardPlural.lowercased()) a \(DailyRewards.fullClearGroup.lowercased()). Every 7 days in a row earns a freeze and a key that waives a World puzzle attempt. Each badge adds a freeze slot.")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .cosmicCard(.orange, radius: 16, emphasis: 0.6)
    }

    private struct Fact: View {
        let symbol: String
        let tint: Color
        let value: String
        let label: String

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Label(value, systemImage: symbol)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(tint)
                Text(label).font(.caption2).foregroundStyle(.white.opacity(0.6))
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The streak in full, opened from the Day streak tile.
private struct StreakDetailView: View {
    let streak: StreakSummary
    let keys: Int
    let milestones: [Int]
    let tierRewards: Int
    let fullClears: Int
    let fullClearRun: Int
    let sky: PublicSky
    let today: DayKey
    @State private var showSky = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                StreakCard(streak: streak, keys: keys, milestones: milestones, tierRewards: tierRewards,
                           fullClears: fullClears, fullClearRun: fullClearRun)
                // The sky takes the whole screen, with nothing to swipe back from while looking
                // around: navigation, no haptic.
                Button { showSky = true } label: {
                    HStack {
                        Label("Your sky", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(sky.stars.count) stars")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("streak-sky")
                Text("Clearing five daily challenges keeps the day. Missed one? Clear five of that day's puzzles within a week to mend it, or a freeze covers it for you. Freezes, keys and badges are earned by playing and are the same with or without Infinity.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        .fullScreenCover(isPresented: $showSky) { SkyView(sky: sky, today: today) }
        .background { StarfieldBackground(accent: .orange) }
        .clearsTabBar()
        .navigationTitle("Day streak")
        .navigationBarTitleDisplayMode(.inline)
    }
}
