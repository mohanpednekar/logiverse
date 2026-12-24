import CloudKit
import Combine
import CryptoKit
import PuzzleCore
import SwiftUI
import UIKit

/// Dormant internal solo entry point. Intentionally exposes only the existing Free play
/// screen and GameView until the other tabs are converted; never mount the legacy writable
/// RootView alongside canonical state. Missing signed configuration is a blocking error.
struct CanonicalOnlineHost: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var purchases = Purchases(backend: DisabledPurchaseBackend())
    @State private var identity = CanonicalGameCenterIdentity()
    @State private var authority: CanonicalSoloAuthority?
    @State private var routes: [GameRoute] = []
    @State private var section: Section = .daily
    @State private var deck = FlightDeck()

    private enum Section: String, CaseIterable, Identifiable {
        case daily = "Today", free = "Free play", league = "League"
        var id: String { rawValue }
    }
    @State private var generation = 0
    @State private var status = "Connecting to Game Center…"

    var body: some View {
        Group {
            if let authority {
                NavigationStack(path: $routes) {
                    if authority.mayMutate || authority.phase == .saving || !routes.isEmpty {
                        VStack(spacing: 0) {
                            Picker("Game", selection: $section) {
                                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 18)
                            .disabled(!authority.mayMutate)
                            Group {
                                switch section {
                                case .daily:
                                    TabScreen(title: "Today") {
                                        DailyLadder(day: store.currentGameDay)
                                    }
                                case .free: FreePlayView()
                                case .league: CanonicalLeagueEntry(day: store.currentGameDay)
                                }
                            }
                            .disabled(!authority.mayMutate)
                        }
                            .navigationDestination(for: GameRoute.self) { route in
                                GameView(route: route, store: store, authority: authority) { next in
                                    routes.removeAll()
                                    if let next {
                                        // Wait for the old game's disappearance to invalidate
                                        // ownership, then read the canonical state before routing.
                                        Task { @MainActor in
                                            await Task.yield()
                                            await authority.connect()
                                            guard authority.mayMutate, routes.isEmpty else { return }
                                            routes.append(next)
                                        }
                                    }
                                }
                            }
                    } else {
                        VStack(spacing: 14) {
                            Text(authority.phase == .occupied ? "Playing on another device" : "Online play is paused")
                            if authority.phase == .occupied {
                                Button("Continue here") { reconnect(takeover: true) }.buttonStyle(.borderedProminent)
                            } else {
                                Button("Reconnect") { reconnect() }.buttonStyle(.bordered)
                            }
                        }.padding(24)
                    }
                }
                .environment(\.playGame, PlayGameAction(run: { route in
                    guard authority.mayMutate, routes.isEmpty else { return }
                    routes.append(route)
                }, adUnlocked: { _ in }))
            } else {
                VStack(spacing: 14) {
                    Text(status).multilineTextAlignment(.center)
                    Button("Reconnect") { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
                        .buttonStyle(.bordered)
                }.padding(24)
            }
        }
        .environment(purchases)
        .environment(deck)
        .task(id: section) {
            guard routes.isEmpty, let authority, authority.mayMutate else { return }
            refresh(authority)
        }
        .task {
            await purchases.load()
            identity.authenticate(present: presentSignIn, changed: accountChanged)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                if routes.isEmpty, scenePhase == .active, let authority, authority.mayMutate { refresh(authority) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
            accountChanged(CanonicalGameCenterIdentity.currentPlayerID())
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { authority?.invalidate(clearAccount: false) }
            else if authority == nil { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
            else if routes.isEmpty { reconnect() }
        }
        .onChange(of: routes) { _, path in
            if path.isEmpty, authority?.mayMutate == false { reconnect() }
        }
    }

    private func reconnect(takeover: Bool = false) {
        guard let authority else { return }
        let expected = generation
        Task { @MainActor in
            await authority.connect(takeover: takeover)
            guard generation == expected, let read = authority.confirmed, authority.mayMutate else { return }
            do {
                try store.showCanonical(read)
                if routes.isEmpty { refresh(authority) }
            } catch { authority.invalidate(clearAccount: true) }
        }
    }

    private func refresh(_ authority: CanonicalSoloAuthority) {
        let expected = generation
        Task { @MainActor in
            guard generation == expected, routes.isEmpty, authority.mayMutate else { return }
            do {
                try await authority.refreshCalendar()
                guard generation == expected, let read = authority.confirmed else { return }
                try store.showCanonical(read)
            } catch {
                // The same journal is recovered by reconnect. No local day refresh.
            }
        }
    }

    private func accountChanged(_ gamePlayer: String?) {
        generation += 1
        let expected = generation
        authority?.invalidate(clearAccount: true)
        authority = nil
        routes = []
        store.clearCanonicalProjection()
        guard let gamePlayer else { status = "Sign in to Game Center to continue."; return }
        // This exact future config key must be supplied by the approved signing/CloudKit
        // setup; never guess an iCloud container or silently use the default app database.
        guard Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
              let identifier = Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalContainer") as? String,
              !identifier.isEmpty else {
            status = "Online play is not configured for this build."
            return
        }
        status = "Connecting to iCloud…"
        Task { @MainActor in
            do {
                let container = CKContainer(identifier: identifier)
                guard try await container.accountStatus() == .available else { throw CanonicalCloudError.accountUnavailable }
                let cloudUser = try await container.userRecordID().recordName
                guard generation == expected, CanonicalGameCenterIdentity.currentPlayerID() == gamePlayer else { return }
                let scope = CanonicalScope(cloudUser: cloudUser, gamePlayer: gamePlayer, environment: .internalTest)
                let cloud = try CloudKitCanonicalStorage(container: container, scope: scope)
                let deviceKey = "logiverse.canonical.device-id"
                let device = UserDefaults.standard.string(forKey: deviceKey).flatMap(UUID.init(uuidString:)) ?? UUID()
                UserDefaults.standard.set(device.uuidString, forKey: deviceKey)
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                let hash = SHA256.hash(data: try encoder.encode(scope)).map { String(format: "%02x", Int($0)) }.joined()
                let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                           appropriateFor: nil, create: true)
                    .appendingPathComponent("CanonicalJournal").appendingPathComponent(hash)
                let journal = FileCanonicalJournal(file: directory.appendingPathComponent("pending.json"))
                let controller = CanonicalSoloAuthority(scope: scope, deviceID: device, storage: cloud,
                    journal: journal, trustedDate: { try await cloud.observeServerTime(deviceID: device) })
                await controller.connect()
                guard generation == expected else { controller.invalidate(clearAccount: true); return }
                authority = controller
                if controller.mayMutate {
                    try await controller.refreshCalendar()
                    guard generation == expected, let read = controller.confirmed else { return }
                    try store.showCanonical(read)
                }
            } catch {
                guard generation == expected else { return }
                authority?.invalidate(clearAccount: true)
                authority = nil
                store.clearCanonicalProjection()
                status = "Unable to connect to iCloud. Your saved progress has not changed."
            }
        }
    }

    /// Apple owns its Game Center sign-in UI; never make an app-specific opt-in screen.
    private func presentSignIn(_ controller: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        top?.present(controller, animated: true)
    }
}


// The dormant native host deliberately avoids LeagueView's local mutation and simulated
// leaderboard presentation. This screen offers the actual acknowledged try and daily count.
private struct CanonicalLeagueEntry: View {
    let day: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play

    var body: some View {
        let state = store.league
        TabScreen(title: "League") {
            TabHeader(title: state.league.displayName, subtitle: state.hasJoined ? "Weekly ranking" : "Complete a try to join")
            Text("\(state.triesLeft(today: day)) tries left today")
                .font(.headline.monospacedDigit())
            if let open = state.openAttempt(today: day) {
                Button("Resume try \(open.number)") { play(.league(open)) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("canonical-league-resume")
            }
            if let next = store.nextLeagueAttempt(today: day) {
                Button("Open try \(next.number)") { play(.league(next)) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("canonical-league-open")
            }
            if let best = state.day(day).bestSeconds {
                Label(best.clockString, systemImage: "trophy.fill")
            }
            if let result = state.results.last {
                Text("Last settled week: \(result.next.displayName)")
                    .font(.subheadline)
                Text("\(result.photonReward ?? 0) Vault Photons")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Free entry · No Hint or Check · Timer keeps running when you leave")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
