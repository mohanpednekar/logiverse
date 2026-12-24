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
    @State private var purchases = Purchases(backend: DisabledPurchaseBackend())
    @State private var identity = CanonicalGameCenterIdentity()
    @State private var authority: CanonicalSoloAuthority?
    @State private var generation = 0
    @State private var status = "Connecting to Game Center…"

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
            } else {
                VStack(spacing: 14) {
                    Text(status).multilineTextAlignment(.center)
                    Button("Reconnect") { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
                        .buttonStyle(.bordered)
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
            if phase != .active { authority?.invalidate(clearAccount: false) }
            else if authority == nil { accountChanged(CanonicalGameCenterIdentity.currentPlayerID()) }
        }
    }

    private func reconnect(takeover: Bool = false) {
        guard let authority else { return }
        Task { await authority.reconnect(in: store, takingOver: takeover) }
    }

    private func accountChanged(_ gamePlayer: String?) {
        generation += 1
        let expected = generation
        authority?.invalidate(clearAccount: true)
        authority = nil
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
                if controller.mayMutate {
                    try await controller.refreshCalendar()
                    guard generation == expected, let read = controller.confirmed else { return }
                    try store.showCanonical(read)
                }
                authority = controller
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
