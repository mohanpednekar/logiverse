import Foundation
import Observation
import PuzzleCore
import WatchConnectivity

/// The Watch holds only an in-memory acknowledged presentation. There is no
/// AppStorage board or delayed send, and a lost response must reconnect first.
@MainActor
@Observable
final class CanonicalWatchClient: NSObject, WCSessionDelegate {
    private(set) var practice: CanonicalTinyPresentation?
    private(set) var busy = false
    private(set) var connectionMessage = "Connect to your iPhone. If needed, open Logiverse there once."
    @ObservationIgnored private var client = UUID()
    @ObservationIgnored private var token: UUID?
    @ObservationIgnored private var requestGeneration = 0
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var foreground = false

    var canAct: Bool {
        foreground && !busy && token != nil && practice != nil && isLive
    }
    private var isLive: Bool {
        WCSession.isSupported() && WCSession.default.activationState == .activated && WCSession.default.isReachable
    }

    func activate() {
        foreground = true
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        if session.activationState == .activated { reconnect() }
        else { session.activate() }
    }

    func suspend() {
        foreground = false
        invalidate()
    }

    private func invalidate() {
        requestGeneration += 1
        timeout?.cancel()
        timeout = nil
        token = nil
        practice = nil
        busy = false
        connectionMessage = "Connect to your iPhone. If needed, open Logiverse there once."
    }

    func reconnect() {
        guard foreground, isLive, !busy else { return }
        invalidate()
        client = UUID()
        connectionMessage = "Connecting…"
        send(.hello(client: client), operation: nil, completion: { _ in })
    }

    func perform(_ action: CanonicalWatchOperation.Action, completion: @escaping (Bool) -> Void = { _ in }) {
        guard canAct, let practice, let token else { completion(false); return }
        let command = CanonicalWatchOperation(id: UUID(), expectedRevision: practice.revision,
            expectedAttempt: practice.board?.attempt, action: action)
        send(.operation(client: client, token: token, command: command), operation: command.id, completion: completion)
    }

    private func send(_ request: CanonicalWatchRequest, operation: UUID?, completion: @escaping (Bool) -> Void) {
        guard isLive, !busy, let bytes = try? JSONEncoder().encode(request) else { invalidate(); completion(false); return }
        busy = true
        requestGeneration += 1
        let expected = requestGeneration
        let expectedClient = client
        let expectedToken = token
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, !Task.isCancelled, self.requestGeneration == expected else { return }
            self.invalidate()
            completion(false)
        }
        WCSession.default.sendMessageData(bytes) { [weak self] data in
            Task { @MainActor in
                guard let self, self.foreground, self.isLive, self.requestGeneration == expected else { return }
                self.timeout?.cancel()
                self.timeout = nil
                guard let reply = try? JSONDecoder().decode(CanonicalWatchReply.self, from: data),
                      case let .confirmed(replyClient, replyToken, replyOperation, projection) = reply,
                      replyClient == expectedClient, replyOperation == operation, projection.isValid,
                      operation == nil || replyToken == expectedToken else {
                    self.invalidate()
                    completion(false)
                    return
                }
                self.token = replyToken
                self.practice = projection
                self.connectionMessage = ""
                self.busy = false
                completion(true)
            }
        } errorHandler: { [weak self] _ in
            Task { @MainActor in
                guard let self, self.requestGeneration == expected else { return }
                self.invalidate()
                completion(false)
            }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if activationState == .activated, error == nil { reconnect() }
            else { invalidate() }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            if session.isReachable { reconnect() }
            else { invalidate() }
        }
    }
}
