import GameKit
import PuzzleCore
import SwiftUI

// Dev mode's screens (see `DevMode`). Plain system controls, no theming: this is a test bench.
// Dev controls play no haptic of their own; Solve plays the real completion haptics because it
// goes through the real game (see HAPTICS.md). The one exception is the Haptics page, which is
// there to feel them (`DevHapticsView`).

/// The 🧪 Dev button, floating above the tabs. It reads DEV SAVE while the dev save is in use.
struct DevButton: View {
    @Environment(DevModeController.self) private var dev
    @State private var showPanel = false

    var body: some View {
        Button { showPanel = true } label: {
            Text(dev.isActive ? "🧪 DEV SAVE" : "🧪 Dev")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(dev.isActive ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dev mode")
        .accessibilityIdentifier("dev-mode-button")
        .sheet(isPresented: $showPanel) {
            DevPanelView()
                .presentationDragIndicator(.visible)
        }
    }
}

struct DevPanelView: View {
    @Environment(DevModeController.self) private var dev
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @State private var rawSave = ""
    @State private var showRaw = false
    /// Off: only the controls for the screen in view (`DevSection.screens`). On: the whole panel.
    @State private var showAll = false
    /// The screens in view when the panel opened.
    @State private var context: Set<DevScreen> = []
    @State private var friendPreview: FriendPreview?

    private func shows(_ section: DevSection) -> Bool { section.isShown(in: context, showAll: showAll) }

    private var contextTitle: String {
        DevScreen.allCases.filter(context.contains).map(\.title).joined(separator: " and ")
    }

    var body: some View {
        NavigationStack {
            Form {
                saveSection
                if dev.isActive {
                    Section {
                        Picker("Controls", selection: $showAll) {
                            Text("This screen").tag(false)
                            Text("Show all").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("dev-show-all")
                    } footer: {
                        Text(showAll
                             ? "Every control, the raw save included."
                             : "Controls for \(contextTitle.isEmpty ? "this screen" : contextTitle). Show all lists every control.")
                    }
                    if shows(.openPuzzle), dev.canSolveOpenPuzzle {
                        Section("Open puzzle") {
                            Button("Solve it") {
                                if dev.solveOpenPuzzle() { dismiss() }
                            }
                        }
                    }
                    if shows(.time) { timeSection }
                    if shows(.ladder) { dailySection }
                    if shows(.streak) { streakSection }
                    if shows(.flights) { flightSection }
                    if shows(.haptics) {
                        Section {
                            NavigationLink("Feel every haptic") { DevHapticsView() }
                        }
                    }
                    if shows(.sky) { skySection }
                    if shows(.photons) { tokenSection }
                    if shows(.infinity) { plusSection }
                    if shows(.collections) { packSection }
                    if shows(.achievements) { achievementSection }
                    if shows(.friends) { friendsSection }
                    if shows(.league) { leagueSection }
                    if shows(.expedition) { expeditionSection }
                    if shows(.rawSave) { rawSection }
                }
                if !dev.status.isEmpty {
                    Section { Text(dev.status).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("🧪 Dev mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $friendPreview) { preview in
                switch preview {
                case .race:
                    TurnRaceScreen(puzzle: SharedPuzzle(kind: .sudoku, difficulty: .beginner, seed: 1), purpose: .practice)
                case .hint:
                    HelpAnswerScreen(match: Self.sampleHelp, item: nil)
                }
            }
        }
        // A daily level cleared or replayed from here flies on once the panel is out of the way.
        .onAppear {
            store.holdFlights(true)
            context = dev.context
        }
        .onDisappear {
            store.holdFlights(false)
            store.cueLevelClear()
            store.cueLeagueFlight()
        }
    }

    private var saveSection: some View {
        Section {
            Toggle("Use the dev save", isOn: Binding(get: { dev.isActive }, set: { dev.setActive($0) }))
                .accessibilityIdentifier("dev-save-toggle")
            if dev.isActive {
                Button("Start from a copy of my progress") { dev.copyPlayerSave() }
                Button("Empty the dev save", role: .destructive) { dev.resetDevSave() }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("dev-save-reset")
            }
        } footer: {
            Text(dev.isActive
                 ? "Everything here changes the dev save only. Turn it off to go back to your own progress, date and purchases."
                 : "Turn this on to test on a separate save. Your own progress stays as it is. Only internal TestFlight builds have dev mode.")
        }
    }

    private var timeSection: some View {
        Section {
            LabeledContent("Game date", value: dev.today.date().formatted(date: .abbreviated, time: .omitted))
            if dev.dayOffset != 0 { LabeledContent("Ahead of real date", value: "\(dev.dayOffset) days") }
            HStack {
                Button("+1 day") { dev.skip(days: 1) }
                Spacer()
                Button("+1 week") { dev.skip(days: 7) }
                Spacer()
                Button("Real date") { dev.backToRealDate() }.disabled(dev.dayOffset == 0)
            }
            .buttonStyle(.bordered)
        } header: { Text("Time") } footer: {
            Text("Skipping ahead starts a new daily day: streaks, freezes, repairs and the archive all follow.")
        }
    }

    private var dailySection: some View {
        let progress = dev.dailyProgress
        return Section("Today's ladder (\(progress.solved)/\(progress.total) solved)") {
            Button("Solve the next one") { Task { await dev.solveNextDaily() } }
            Button("Clear the next level") { Task { await dev.clearNextLevel() } }
            Button("Solve them all") { Task { await dev.solveAllDailies() } }
            Button("Unsolve today") { dev.clearToday() }
        }
    }

    private var streakSection: some View {
        let streak = store.streak(today: dev.today)
        return Section {
            LabeledContent("Streak", value: "\(streak.current) (best \(streak.best))")
            LabeledContent("Freezes", value: "\(streak.freezes) of \(streak.freezeSlots)")
            LabeledContent("Keys", value: "\(store.keysAvailable(today: dev.today)) to use")
            ForEach(purchases.rules.streak.milestones, id: \.self) { length in
                Button("One day short of \(length)") { dev.streakOneShort(of: length) }
            }
            Button("Miss yesterday") { dev.missYesterday() }
            Button("Clear the streak", role: .destructive) { dev.clearStreak() }
        } header: { Text("Streak") } footer: {
            Text("Then clear today's first level to cross the milestone for real.")
        }
    }

    private var flightSection: some View {
        Section {
            ForEach(DailyChallenge.tiers) { level in
                Button("Clear of \(level.displayName)") {
                    store.replayLevelClear(level, day: dev.today)
                    dismiss()
                }
            }
            Toggle("Replays fly as a first time", isOn: Binding(get: { store.replaysAsJourney }, set: { store.replaysAsJourney = $0 }))
            Button("Forget first-time flights") {
                store.forgetJourneys()
                dev.status = "Every daily level and league flies its first-time journey again."
            }
        } header: { Text("Space flights") } footer: {
            Text("Replays the flight to the next level on Today, without solving anything. Galactic arrives locked unless pretend Infinity is on. The first flight to each level or league carries the whole screen into space; later ones are the ordinary flight. Higher steps fly grander. The toggle also applies to the league replays below.")
        }
    }

    private var skySection: some View {
        let sky = store.publicSky(today: dev.today)
        return Section {
            LabeledContent("Stars", value: "\(sky.stars.count)")
            LabeledContent("Constellations", value: "\(sky.constellations.count)")
            LabeledContent(DailyRewards.tierRewardPlural, value: "\(sky.nebulae.count)")
            LabeledContent(DailyRewards.fullClearRewardPlural, value: "\(sky.supernovae.count)")
            LabeledContent(DailyRewards.tierRewardGroupPlural, value: "\(sky.galaxies.count)")
            LabeledContent(DailyRewards.fullClearGroupPlural, value: "\(sky.starbursts.count)")
            HStack {
                Button("A week") { dev.fillSky(days: 7) }
                Spacer()
                Button("A month") { dev.fillSky(days: 31) }
                Spacer()
                Button("A year") { dev.fillSky(days: 365) }
            }
            .buttonStyle(.bordered)
            Button("One day short of a \(DailyRewards.tierRewardGroup) and a \(DailyRewards.fullClearGroup)") { dev.oneDayShortOfGroups() }
        } header: { Text("Sky") } footer: {
            Text("Fills the sky and the Archive calendar with sample rewards up to yesterday, replacing the daily challenges solved so far. Clear the streak above for an empty sky.")
        }
    }

    private var tokenSection: some View {
        Section {
            LabeledContent("Core", value: "\(store.tokensNow.stored) of \(store.tokensNow.capacity)")
            LabeledContent("Streak attempts today", value: "\(store.freeAttemptsLeft(today: dev.today))")
            Button("Empty the Core") { dev.setTokens(0) }
            Button("One photon") { dev.setTokens(1) }
            Button("Fill the Core") { dev.setTokens(store.tokensNow.capacity) }
        } header: { Text("Photons") } footer: {
            Text("First hard attempts cost 2/3 for free players. Infinity refills in 20 minutes, standard in an hour. Hints and Check cost 1.")
        }
    }

    private var plusSection: some View {
        Section {
            Picker("Infinity", selection: Binding(get: { dev.plus }, set: { dev.setPlus($0) })) {
                Text("As bought").tag(Bool?.none)
                Text("On").tag(Bool?.some(true))
                Text("Off").tag(Bool?.some(false))
            }
            .pickerStyle(.segmented)
            LabeledContent("Infinity right now", value: purchases.hasPlus ? "On" : "Off")
        } header: { Text("Logiverse Infinity") } footer: {
            Text("Pretend only, on this device; nothing is bought.")
        }
    }

    private var packSection: some View {
        Section("World collections") {
            Button("Solve every current collection") { dev.completeAllPacks() }
            Button("Reset collections", role: .destructive) { dev.clearPacks() }
        }
    }

    private var achievementSection: some View {
        Section("Achievements (\(store.achievements.earnedCount)/\(Achievements.all.count) earned)") {
            Button("Earn every achievement") { dev.earnAllAchievements() }
            Button("Clear achievements", role: .destructive) { dev.clearAchievements() }
        }
    }

    /// Game Center test controls. These act on the real Game Center account, so they are
    /// explicit buttons: the dev save itself never reports.
    private var friendsSection: some View {
        Section {
            LabeledContent("Game Center", value: GameCenter.shared.isSignedIn ? GameCenter.shared.playerName : "Signed out")
            Button("Report every achievement") { AchievementGameCenter.report(AchievementID.allCases) }
                .disabled(!GameCenter.shared.isSignedIn)
            Button("Reset Game Center achievements", role: .destructive) {
                GKAchievement.resetAchievements { _ in }
            }
            .disabled(!GameCenter.shared.isSignedIn)
            // Friend screens on one device, with nothing sent.
            Button("Try a friend race") { friendPreview = .race }
            Button("Try a group solve") {
                GroupPlay.shared.practice(SharedPuzzle(kind: .sudoku, difficulty: .beginner, seed: 1))
            }
            Button("Try giving a hint") { friendPreview = .hint }
        } header: {
            Text("Friends")
        } footer: {
            Text("Reporting and resetting change your real Game Center account, not the dev save.")
        }
    }

    private enum FriendPreview: String, Identifiable {
        case race, hint
        var id: String { rawValue }
    }

    private static var sampleHelp: FriendMatch {
        let puzzle = SharedPuzzle(kind: .sudoku, difficulty: .beginner, seed: 1)
        return .help(puzzle, from: "sample", board: puzzle.puzzle()?.startEntries ?? [])
    }

    private var leagueSection: some View {
        let state = dev.league
        let best = state.day(dev.today).bestSeconds
        return Section {
            LabeledContent("League", value: state.hasJoined ? state.league.displayName : "Not joined yet")
            Button(state.rulesVersion.isScoreBased ? "Legacy league preview" : "Weekly league preview") { dev.toggleScorePreview() }
                .accessibilityIdentifier("dev-league-score-preview")
            if !state.rulesVersion.isScoreBased { LabeledContent("Today's best", value: best?.clockString ?? "None") }
            HStack {
                Button("Down a league") { dev.moveLeague(by: -1) }.disabled(state.league == .asteroid)
                Spacer()
                Button("Up a league") { dev.moveLeague(by: 1) }.disabled(state.league == .singularity)
            }
            .buttonStyle(.bordered)
            if !state.rulesVersion.isScoreBased { HStack {
                Button("Best 2:00") { dev.setLeagueBest(seconds: 120) }
                Spacer()
                Button("Best 10:00") { dev.setLeagueBest(seconds: 600) }
                Spacer()
                Button("Clear") { dev.setLeagueBest(seconds: nil) }.disabled(best == nil)
            }
            .buttonStyle(.bordered) }
            Button("Skip to next Monday (ends the week)") { dev.skipToNextLeagueWeek() }
            Button("Show last week's result again") { dev.showLastLeagueResult() }
            Menu("Replay a promotion flight") {
                ForEach(League.allCases.filter { $0 < .singularity }, id: \.self) { league in
                    let next = league.up ?? league
                    Button("\(league.displayName) to \(next.displayName)") {
                        store.replayLeaguePromotion(from: league)
                        dev.status = "It flies when you close this panel, on League."
                    }
                }
            }
            Button("Leave the league", role: .destructive) { dev.leaveLeague() }
        } header: { Text("League") } footer: {
            Text("A league try plays for real: open one from League and use Solve it. Tap Start first; its time is the real time since Start.")
        }
    }

    private var expeditionSection: some View {
        Section {
            Picker("Eternity", selection: Binding(get: { dev.odyssey }, set: { dev.setOdyssey($0) })) {
                Text("As bought").tag(Bool?.none)
                Text("Owned").tag(Bool?.some(true))
                Text("Not owned").tag(Bool?.some(false))
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("dev-odyssey")
            LabeledContent("Eternity right now",
                           value: purchases.ownsOdyssey ? "Owned" : purchases.hasPlus ? "Through Infinity" : "Not owned")
            Button("Chart the next system") { dev.chartNextSystem() }
            Button("Explore every site") { dev.exploreEverySite() }
            Menu("Preview chapter") {
                ForEach(JourneyChapter.allCases, id: \.rawValue) { chapter in
                    Button(chapter.title) { dev.previewJourney(chapter) }
                }
            }
            Button("Back to the start", role: .destructive) { dev.resetExpedition() }
        } header: {
            Text("\(store.journeyChapter.title) (\(store.expeditionOpenSystems)/\(store.expeditionCosmos.systems.count) systems charted)")
        } footer: {
            Text("Explore each map or preview an earned chapter in the dev save. Only a new Cosmos uses the cooldown; no preview credits the Vault or Game Center.")
        }
    }

    private var rawSection: some View {
        Section {
            DisclosureGroup("Raw save (last resort)", isExpanded: $showRaw) {
                TextEditor(text: $rawSave)
                    .font(.caption.monospaced())
                    .frame(minHeight: 220)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                HStack {
                    Button("Reload") { rawSave = dev.saveJSON }
                    Spacer()
                    Button("Apply") { dev.applySaveJSON(rawSave) }
                }
                .buttonStyle(.bordered)
            }
            .onChange(of: showRaw) { _, open in if open { rawSave = dev.saveJSON } }
        } footer: {
            Text("Edit the dev save's JSON only when no control above does what you need.")
        }
    }
}

extension View {
    /// Lets dev mode's Solve reach this game while it's on screen. Does nothing outside dev mode.
    func devTracksGame(_ model: GameModel) -> some View {
        modifier(DevTracksGame(model: model))
    }

    /// The floating 🧪 Dev button, in builds that have dev mode. `tab` is the tab in view, so the
    /// panel opens on that screen's controls.
    @ViewBuilder
    func devModeButton(tab: AppTab) -> some View {
        if DevMode.isAvailable {
            overlay(alignment: .bottomLeading) { DevButtonPlacement(tab: tab) }
        } else {
            self
        }
    }
}

/// Above the tab bar on the tabs; in a game, down in the home indicator's strip, clear of the
/// board and the number pad.
private struct DevButtonPlacement: View {
    let tab: AppTab
    @Environment(DevModeController.self) private var dev

    var body: some View {
        DevButton()
            .onChange(of: tab, initial: true) { dev.tab = tab }
            .padding(.leading, 12)
            .padding(.bottom, dev.gameOnScreen ? 2 : CosmicTabBar.height + 8)
            .ignoresSafeArea(.container, edges: dev.gameOnScreen ? Edge.Set.bottom : Edge.Set())
    }
}

private struct DevTracksGame: ViewModifier {
    let model: GameModel
    @Environment(DevModeController.self) private var dev: DevModeController?

    func body(content: Content) -> some View {
        content
            .onAppear { if DevMode.isAvailable && !model.isCanonical { dev?.activeGame = model } }
            .onDisappear { if let dev, dev.activeGame === model { dev.activeGame = nil } }
    }
}
