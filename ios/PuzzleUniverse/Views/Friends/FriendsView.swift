import GameKit
import PuzzleCore
import SwiftUI

/// Friends and everything played with them. Opened from Profile.
struct FriendsView: View {
    private var center: GameCenter { .shared }
    @Environment(ProgressStore.self) private var store
    @State private var sharing = SkySharing.isOn
    @State private var sharingNote: String?
    @State private var visiting: FriendSky?
    @State private var loading: String?
    @State private var skyNote: String?

    private struct FriendSky: Identifiable {
        let id: String
        let sky: PublicSky
    }

    var body: some View {
        List {
            if center.isSignedIn {
                Section("Signed in as \(center.playerName)") {
                    // Apple's screens open over the game: navigation, no haptic.
                    Button("Leaderboards") { center.showLeaderboards() }
                        .accessibilityIdentifier("friends-leaderboards")
                    if #available(iOS 26.0, *) {
                        Button("Challenge friends") { center.showChallenges() }
                            .accessibilityIdentifier("friends-challenges")
                    }
                    Button("Achievements in Game Center") { center.showAchievements() }
                        .accessibilityIdentifier("friends-achievements")
                }
                if SkySharing.isAvailable { skySection }
                friendsSection
            } else {
                Section {
                    Text("Sign in to Game Center in the Settings app to play with friends.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .clearsTabBar()
        .navigationTitle("Friends")
        .accessibilityIdentifier("friends-list")
        .task {
            center.authenticate()
            await center.loadFriends(asking: false)
        }
        .task(id: center.isSignedIn) { sharing = SkySharing.isOn }
        .fullScreenCover(item: $visiting) { SkyView(sky: $0.sky) }
    }

    private var skySection: some View {
        Section {
            Toggle("Share my sky", isOn: Binding(get: { sharing }, set: { setSharing($0) }))
                .disabled(!store.reportsToFriends)
                .accessibilityIdentifier("friends-share-sky")
        } header: {
            Text("Sky")
        } footer: {
            Text(sharingNote ?? "Anyone playing Logiverse can see your reward days. Turning this off removes them.")
        }
    }

    private func setSharing(_ on: Bool) {
        sharing = on
        sharingNote = nil
        let sky = store.publicSky(today: store.currentGameDay)
        Task {
            let done = on ? await SkySharing.turnOn(sky) : await SkySharing.turnOff()
            // Turning on needs a signed-in player with a lasting ID.
            if on, !SkySharing.isOn { sharing = false }
            if !done {
                sharingNote = on ? "Couldn't share just now. Check that iCloud is signed in."
                    : "Couldn't remove it just now. It will try again."
            }
        }
    }

    private func visit(_ friend: GKPlayer) {
        loading = friend.gamePlayerID
        skyNote = nil
        Task {
            do {
                if let sky = try await SkySharing.sky(of: friend) {
                    visiting = FriendSky(id: friend.gamePlayerID, sky: sky)
                } else {
                    skyNote = "\(friend.displayName) hasn't shared a sky yet."
                }
            } catch {
                skyNote = "Couldn't load that sky. Try again."
            }
            loading = nil
        }
    }

    @ViewBuilder
    private var friendsSection: some View {
        Section("Friends") {
            switch center.friendsAccess {
            case .notAsked:
                Button("Show my Game Center friends") {
                    Task { await center.loadFriends(asking: true) }
                }
                .accessibilityIdentifier("friends-allow")
            case .refused:
                Text("Friends are hidden. Allow them for Logiverse in the Settings app.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .allowed where center.friends.isEmpty:
                Text("No Game Center friends yet. Add some in the Settings app, under Game Center.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .allowed:
                ForEach(center.friends, id: \.gamePlayerID) { friend in
                    if SkySharing.isAvailable {
                        // Looking at a sky is navigation, so no haptic.
                        Button { visit(friend) } label: {
                            HStack {
                                Label(friend.displayName, systemImage: "person.circle.fill")
                                Spacer()
                                if loading == friend.gamePlayerID { ProgressView() } else {
                                    Image(systemName: "sparkles").accessibilityHidden(true)
                                }
                            }
                        }
                        .disabled(loading != nil)
                        .accessibilityHint("Opens their sky")
                    } else {
                        Label(friend.displayName, systemImage: "person.circle.fill")
                    }
                }
                if let skyNote {
                    Text(skyNote).font(.footnote).foregroundStyle(.secondary)
                }
            case .failed:
                Button("Couldn't load friends. Try again") {
                    Task { await center.loadFriends(asking: true) }
                }
            case .unknown:
                ProgressView()
            }
        }
    }
}
