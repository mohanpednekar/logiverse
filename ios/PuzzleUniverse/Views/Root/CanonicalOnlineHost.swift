import CloudKit
import Combine
import CryptoKit
import PuzzleCore
import SwiftUI
import UIKit

/// Dormant canonical native entry point; hosts the actual five-tab RootView with canonical route
/// controls and a read-only confirmed projection. Missing signed configuration blocks play.
struct CanonicalOnlineHost: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var purchases = Purchases.canonical()
    @State private var identity = CanonicalGameCenterIdentity()
    @State private var watchRelay = CanonicalWatchPhoneRelay()
    @State private var authority: CanonicalSoloAuthority?
    @State private var generation = 0
    @State private var status = "Connecting to Game Center…"
    @State private var migration: MigrationOffer?
    @State private var migrating = false
    @State private var claims: CanonicalLegacyClaims?
    @State private var releasing = false
    @State private var connecting = false

    private struct MigrationOffer {
        let scope: CanonicalScope
        let cloud: CloudKitCanonicalStorage
        let device: UUID
        let bootstrap: CanonicalBootstrapper
        let journal: FileCanonicalJournal
        let localDirectory: URL
        let source: CanonicalLegacyImport.Source
        let generation: Int
    }

    var body: some View {
        Group {
            if let authority, authority.confirmed != nil {
                RootView().environment(authority)
            } else if let authority {
                VStack(spacing: 14) {
                    Text(authority.phase == .occupied ? "Playing on another device" : "Online play is paused")
                    Button(authority.phase == .occupied ? "Continue here" : "Reconnect") {
                        reconnect(takeover: authority.phase == .occupied)
                    }.buttonStyle(.borderedProminent)
                }.padding(24)
            } else if let migration {
                migrationView(migration)
            } else {
                VStack(spacing: 14) {
                    Text(status).multilineTextAlignment(.center)
                    Button("Reconnect") { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
                        .buttonStyle(.bordered).disabled(connecting)
                }.padding(24)
            }
        }
        .environment(purchases)
        .task {
            await purchases.load()
            identity.authenticate(present: presentSignIn, changed: accountChanged)
        }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
            accountChanged(CanonicalGameCenterIdentity.currentPlayerID())
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { watchRelay.bind(nil) }
            if phase == .background { releaseForBackground() }
            else if phase == .active && !releasing {
                if let authority {
                    Task {
                        await authority.reconnect(in: store)
                        if self.authority === authority { bindWatch(authority) }
                    }
                }
                else if migration == nil && !migrating && !connecting { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
            }
        }
    }

    private func reconnect(takeover: Bool = false) {
        guard let authority else { return }
        Task {
            await authority.reconnect(in: store, takingOver: takeover)
            if self.authority === authority { bindWatch(authority) }
        }
    }

    private func bindWatch(_ controller: CanonicalSoloAuthority, backgroundAllowed: Bool = false) {
        guard scenePhase == .active || (backgroundAllowed && scenePhase == .background),
              self.authority === controller else { return }
        let expected = generation
        watchRelay.bind(controller, backgroundAllowed: backgroundAllowed) { read in
            guard generation == expected, self.authority === controller else { return }
            try? store.showCanonical(read)
        }
    }

    private func accountChanged(_ gamePlayer: String?) {
        generation += 1
        watchRelay.bind(nil)
        let expected = generation
        authority?.invalidate(clearAccount: true)
        authority = nil
        purchases.bindCanonical(nil, store: nil)
        migration = nil
        migrating = false
        connecting = false
        store.clearCanonicalProjection()
        guard let gamePlayer else { status = "Sign in to Game Center to continue."; return }
        // A cold background wake must not create, migrate or silently authenticate
        // an account. Existing foreground-authenticated authorities may relay only
        // after the normal background handoff has completed.
        guard scenePhase == .active else { return }
        // This exact future config key must be supplied by the approved signing/CloudKit
        // setup; never guess an iCloud container or silently use the default app database.
        guard DevMode.isCompiledIn, Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
              let identifier = Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalContainer") as? String,
              identifier == CanonicalCloudRollout.internalContainerIdentifier else {
            status = "Online play is not configured for this build."
            return
        }
        status = "Connecting to iCloud…"
        connecting = true
        Task { @MainActor in
            defer { if generation == expected { connecting = false } }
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
                let initial = FileCanonicalBootstrapJournal(file: directory.appendingPathComponent("bootstrap.json"))
                let bootstrap = CanonicalBootstrapper(scope: scope, storage: cloud, journal: initial,
                    prepareImportedClaim: { try await cloud.reserveLegacyClaim(fingerprint: $0) })
                // The zone is created only if Apple explicitly reports it missing. A denied,
                // unavailable or malformed record is not a verified empty account.
                try await cloud.prepareZoneForApprovedImport()
                let existing = try await bootstrap.discover()
                guard generation == expected else { return }
                if existing != nil {
                    try await attach(scope: scope, cloud: cloud, device: device, journal: journal, generation: expected)
                } else {
                    let localDirectory = directory.deletingLastPathComponent().deletingLastPathComponent()
                    if claims == nil { claims = CanonicalLegacyClaims(file: localDirectory.appendingPathComponent("LegacyClaims.json")) }
                    var source = CanonicalLegacyImport.inspect()
                    if case .eligible(let legacy) = source, let claims {
                        if try await claims.canBind(fingerprint: legacy.fingerprint, scope: scope) == false {
                            source = .blocked("This older save was already claimed for another account on this device.")
                        } else if try await cloud.canClaimLegacy(fingerprint: legacy.fingerprint) == false {
                            source = .blocked("This older save was already claimed for another Game Center account in iCloud.")
                        }
                    }
                    guard generation == expected else { return }
                    let offer = MigrationOffer(scope: scope, cloud: cloud, device: device, bootstrap: bootstrap,
                                               journal: journal, localDirectory: localDirectory,
                                               source: source, generation: expected)
                    if case .fresh = source {
                        // First verified empty regular-player account: no redundant opt-in.
                        try await create(offer, importLegacy: false, explicitChoice: false)
                    } else { migration = offer }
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

    private func attach(scope: CanonicalScope, cloud: CloudKitCanonicalStorage, device: UUID,
                        journal: FileCanonicalJournal, generation expected: Int) async throws {
        let controller = CanonicalSoloAuthority(scope: scope, deviceID: device, storage: cloud,
            journal: journal, trustedDate: { try await cloud.observeServerTime(deviceID: device) },
            allowMockCommerce: Purchases.canonicalMockAllowed, leaguePublisher: CanonicalGameCenterPublisher.configured(),
            onLeagueSettlement: { read in
                guard generation == expected else { return }
                try? store.showCanonical(read)
            })
        await controller.connect()
        guard generation == expected else { controller.invalidate(clearAccount: true); return }
        if controller.mayMutate {
            try await controller.refreshCalendar()
            guard generation == expected, let read = controller.confirmed else { return }
            try store.showCanonical(read)
        }
        authority = controller
        bindWatch(controller)
        purchases.bindCanonical(controller, store: store)
        migration = nil
    }

    private func create(_ offer: MigrationOffer, importLegacy: Bool, explicitChoice: Bool) async throws {
        guard generation == offer.generation else { throw CanonicalSyncError.wrongAccount }
        let eligible: CanonicalLegacyImport.Eligible?
        if importLegacy {
            guard explicitChoice, case .eligible(let original) = offer.source,
                  case .eligible(let checked) = CanonicalLegacyImport.inspect(),
                  original.fingerprint == checked.fingerprint, let claims else {
                throw CanonicalSyncError.invalidIntent
            }
            try CanonicalLegacyImport.archiveOriginal(in: offer.localDirectory.appendingPathComponent("LegacyArchive"))
            try await claims.bind(fingerprint: checked.fingerprint, scope: offer.scope)
            eligible = checked
        } else {
            if !explicitChoice {
                guard case .fresh = offer.source, case .fresh = CanonicalLegacyImport.inspect() else {
                    throw CanonicalSyncError.invalidIntent
                }
            } else {
                try CanonicalLegacyImport.archiveOriginal(in: offer.localDirectory.appendingPathComponent("LegacyArchive"))
            }
            eligible = nil
        }
        guard generation == offer.generation else { throw CanonicalSyncError.wrongAccount }
        let date = try await offer.cloud.observeServerTime(deviceID: offer.device)
        guard generation == offer.generation else { throw CanonicalSyncError.wrongAccount }
        let candidate = try CanonicalLegacyImport.candidate(scope: offer.scope, date: date, eligible: eligible)
        _ = try await offer.bootstrap.create(candidate)
        guard generation == offer.generation else { return }
        try await attach(scope: offer.scope, cloud: offer.cloud, device: offer.device,
                         journal: offer.journal, generation: offer.generation)
    }

    @ViewBuilder
    private func migrationView(_ offer: MigrationOffer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Bring your progress online").font(.title2.bold())
                Text("This device has an older local save. Online play uses your signed-in Game Center and iCloud accounts.")
                switch offer.source {
                case .eligible(let eligible):
                    Text("Can transfer").font(.headline)
                    Text("Ordinary puzzle mastery for \(eligible.progress.stats.count) puzzle types and \((eligible.progress.packsSolved ?? [:]).values.reduce(0) { $0 + $1.count }) validated World or introductory Expedition completions.")
                    Text("Stays in the original local archive").font(.headline)
                    Text("Exact old statistics and best times, unfinished puzzles, Daily and streak history, league standings and rewards, achievements, Vault/Core balances, purchases, keys, and generated Odyssey history. These have no verified account or reward provenance.")
                    Button("This is my save · Import eligible history") { choose(offer, importLegacy: true) }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("canonical-import-history")
                    Button("Start fresh online") { choose(offer, importLegacy: false) }
                        .buttonStyle(.bordered).accessibilityIdentifier("canonical-start-fresh")
                case .blocked(let reason):
                    Text(reason).foregroundStyle(.secondary)
                    Text("No old progress, purchases, balances or rewards can safely transfer. Your complete original save remains local.")
                    Button("Start fresh online") { choose(offer, importLegacy: false) }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("canonical-start-fresh")
                case .fresh:
                    ProgressView()
                }
                Text("Your old save is not deleted. Once created, this account always plays from its canonical online state.")
                    .font(.footnote).foregroundStyle(.secondary)
                if migrating { ProgressView("Saving your choice…") }
            }
            .padding(24).disabled(migrating)
        }
    }

    private func choose(_ offer: MigrationOffer, importLegacy: Bool) {
        guard !migrating else { return }
        migrating = true
        Task { @MainActor in
            defer { migrating = false }
            do { try await create(offer, importLegacy: importLegacy, explicitChoice: true) }
            catch {
                guard generation == offer.generation else { return }
                // The first-create journal survives: reconnect discovers/retries the same
                // approved candidate, not a new random seed or another import.
                migration = nil
                status = "Could not confirm the online save. Your local save is unchanged. Reconnect to recover."
            }
        }
    }

    private func releaseForBackground() {
        guard let authority, !releasing else { return }
        releasing = true
        let expected = generation
        var expired = false
        let app = UIApplication.shared
        var background = UIBackgroundTaskIdentifier.invalid
        background = app.beginBackgroundTask(withName: "Canonical writer handoff") {
            Task { @MainActor in
                expired = true
                authority.invalidate(clearAccount: false)
                if background != .invalid { app.endBackgroundTask(background); background = .invalid }
            }
        }
        guard background != .invalid else {
            authority.invalidate(clearAccount: false)
            releasing = false
            return
        }
        Task { @MainActor in
            await authority.gracefulRelease()
            if background != .invalid { app.endBackgroundTask(background); background = .invalid }
            releasing = false
            guard generation == expected, self.authority === authority else { return }
            if scenePhase == .active {
                await authority.reconnect(in: store)
                if self.authority === authority { bindWatch(authority) }
            } else if scenePhase == .background, !expired, authority.phase == .disconnected,
                      let read = authority.confirmed, read.state.writer == nil {
                // Relay may acquire the same confirmed scope again on a live hello,
                // never take over another device or start an old phone board.
                bindWatch(authority, backgroundAllowed: true)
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
