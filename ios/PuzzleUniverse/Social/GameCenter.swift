import GameKit
import PuzzleCore
import SwiftUI

/// Where a Game Center activity (from Apple's Games app, a challenge or an invite) takes the player.
enum GameCenterDestination: Equatable {
    case today, league, friends
}

/// The app's one Game Center sign-in and friends list. Everything social goes through here, so
/// only one authentication handler is ever installed.
@MainActor
@Observable
final class GameCenter {
    static let shared = GameCenter()

    enum FriendsAccess: Equatable {
        case unknown, notAsked, allowed, refused, failed
    }

    private(set) var isSignedIn = false
    private(set) var playerName = ""
    private(set) var friends: [GKPlayer] = []
    private(set) var friendsAccess = FriendsAccess.unknown
    /// Set when Apple's side asks for a screen; `RootView` opens it and clears it.
    var destination: GameCenterDestination?
    /// An accepted invitation to a live race, for the Friends screen to open.
    var invite: GKInvite?
    /// How many Friends screens are on show.
    var friendsScreens = 0
    /// Runs after each sign-in, to send what was earned while signed out.
    @ObservationIgnored var onSignIn: (@MainActor () -> Void)?
    @ObservationIgnored private var started = false
    @ObservationIgnored private let listener = GameCenterListener()
    @ObservationIgnored private let activityListener: (any GKLocalPlayerListener)? = {
        if #available(iOS 26.0, *) { return GameCenterActivityListener() }
        return nil
    }()

    private init() {}

    /// Tests and screenshot tours launch with fixed data; a sign-in sheet would cover them.
    static var isAutomatedRun: Bool {
        let process = ProcessInfo.processInfo
        if process.environment["XCTestConfigurationFilePath"] != nil { return true }
        return process.arguments.contains { $0 == "-today" || $0 == "-test-store" || $0.hasPrefix("-sample") }
    }

    /// Signs in to Game Center, quietly if the player already is. Safe to call again.
    func authenticate() {
        // The canonical online host installs its own handler when it is switched on.
        guard !started, !CanonicalCloudRollout.isEnabled, !Self.isAutomatedRun else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { controller, _ in
            Task { @MainActor in
                if let controller {
                    GameCenter.topViewController()?.present(controller, animated: true)
                } else {
                    GameCenter.shared.refresh()
                }
            }
        }
    }

    private func refresh() {
        isSignedIn = GKLocalPlayer.local.isAuthenticated
        playerName = isSignedIn ? GKLocalPlayer.local.displayName : ""
        GKLocalPlayer.local.unregisterAllListeners()
        guard isSignedIn else {
            friends = []
            friendsAccess = .unknown
            return
        }
        GKLocalPlayer.local.register(listener)
        if let activityListener { GKLocalPlayer.local.register(activityListener) }
        onSignIn?()
        Task { await loadFriends(asking: false) }
    }

    /// Loads friends if the player has allowed it. With `asking`, shows Apple's permission
    /// prompt first when it has not been answered.
    func loadFriends(asking: Bool) async {
        guard isSignedIn else { return }
        guard let access = await friendsPermission() else {
            friendsAccess = .failed
            return
        }
        friendsAccess = access
        guard friendsAccess == .allowed || (friendsAccess == .notAsked && asking) else { return }
        do {
            let loaded = try await GKLocalPlayer.local.loadFriends()
            friends = loaded.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            friendsAccess = .allowed
        } catch {
            // Said no to the prompt, or the list couldn't be fetched just now.
            let permission = await friendsPermission()
            friendsAccess = permission == FriendsAccess.refused ? .refused : .failed
        }
    }

    private func friendsPermission() async -> FriendsAccess? {
        guard let status = try? await GKLocalPlayer.local.loadFriendsAuthorizationStatus() else { return nil }
        switch status {
        case .authorized: return .allowed
        case .notDetermined: return .notAsked
        case .denied, .restricted: return .refused
        @unknown default: return nil
        }
    }

    func showLeaderboards() {
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    func showAchievements() {
        GKAccessPoint.shared.trigger(state: .achievements) {}
    }

    /// Apple's challenge screen (iOS 26): pick a leaderboard challenge and friends to dare.
    func showChallenges() {
        if #available(iOS 26.0, *) {
            GKAccessPoint.shared.triggerForChallenges {}
        }
    }

    static func topViewController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Apple's callbacks. They arrive off the main actor, so each hops over with plain values.
final class GameCenterListener: NSObject, GKLocalPlayerListener {
    func player(_ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool) {
        Task { @MainActor in
            if didBecomeActive { GameCenter.shared.destination = .friends }
            await TurnMatches.shared.refresh()
        }
    }

    func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        Task { @MainActor in await TurnMatches.shared.refresh() }
    }

    func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor in
            GameCenter.shared.invite = invite
            GameCenter.shared.destination = .friends
        }
    }
}

/// Game activities (iOS 26): a tap on one in Apple's Games app opens its screen here. A listener of
/// its own, because the whole conformance has to be limited to iOS 26 with its method.
@available(iOS 26.0, *)
final class GameCenterActivityListener: NSObject, GKLocalPlayerListener {
    func player(_ player: GKPlayer, wantsToPlay activity: GKGameActivity,
                completionHandler: @escaping @Sendable (Bool) -> Void) {
        let destination: GameCenterDestination
        switch activity.activityDefinition.identifier {
        case GameCenterCatalog.todayActivityID: destination = .today
        case GameCenterCatalog.leagueActivityID: destination = .league
        default:
            completionHandler(false)
            return
        }
        Task { @MainActor in
            GameCenter.shared.destination = destination
            completionHandler(true)
        }
    }
}
