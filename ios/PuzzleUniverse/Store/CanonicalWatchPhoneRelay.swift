import Foundation
import PuzzleCore
import UIKit
import WatchConnectivity

/// iPhone-only immediate messages. No transferUserInfo, application context,
/// background operation, separate cloud identity or pending Watch write queue.
@MainActor
final class CanonicalWatchPhoneRelay: NSObject, WCSessionDelegate {
    private weak var authority: CanonicalSoloAuthority?
    private var enabled = false
    private var epoch = 0
    private var onConfirmed: ((CanonicalRead) -> Void)?
    private var receiving = false

    func bind(_ authority: CanonicalSoloAuthority?, onConfirmed: ((CanonicalRead) -> Void)? = nil) {
        self.authority?.disconnectWatch()
        epoch += 1
        self.authority = authority
        self.onConfirmed = onConfirmed
        guard CanonicalCloudRollout.isEnabled, DevMode.isCompiledIn,
              Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
              WCSession.isSupported(), authority != nil else { enabled = false; return }
        enabled = true
        let session = WCSession.default
        session.delegate = self
        if session.activationState != .activated { session.activate() }
    }

    private func live(_ session: WCSession) -> Bool {
        enabled && UIApplication.shared.applicationState == .active &&
            session === WCSession.default && session.activationState == .activated &&
            session.isPaired && session.isWatchAppInstalled && session.isReachable
    }

    private func invalidateLink() {
        epoch += 1
        authority?.disconnectWatch()
    }

    private func respond(_ bytes: Data, session: WCSession, reply: @escaping (Data) -> Void) async {
        let unavailable = (try? JSONEncoder().encode(CanonicalWatchReply.unavailable)) ?? Data()
        guard live(session), !receiving, bytes.count <= 8192,
              let authority, let request = try? JSONDecoder().decode(CanonicalWatchRequest.self, from: bytes) else {
            reply(unavailable)
            return
        }
        receiving = true
        defer { receiving = false }
        let expected = epoch
        let link: @MainActor () -> Bool = { [weak self, weak authority] in
            guard let self, let authority else { return false }
            return self.live(session) && self.epoch == expected && self.authority === authority
        }
        do {
            let response: CanonicalWatchReply
            switch request {
            case let .hello(client):
                response = try await authority.watchHello(client: client, link: link)
            case let .operation(client, token, command):
                response = try await authority.watchOperation(client: client, token: token, command: command, link: link)
            }
            guard link(), let read = authority.confirmed else { reply(unavailable); return }
            onConfirmed?(read)
            reply(try JSONEncoder().encode(response))
        } catch {
            authority.disconnectWatch()
            reply(unavailable)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in if activationState != .activated || error != nil { invalidateLink() } }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor in invalidateLink() }
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in
            invalidateLink()
            if enabled { session.activate() }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in if !session.isReachable { invalidateLink() } }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data,
                            replyHandler: @escaping (Data) -> Void) {
        Task { @MainActor in await respond(messageData, session: session, reply: replyHandler) }
    }
}
