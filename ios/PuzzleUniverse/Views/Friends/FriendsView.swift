import GameKit
import PuzzleCore
import SwiftUI

/// Friends and everything played with them. Opened from Profile.
struct FriendsView: View {
    private var center: GameCenter { .shared }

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
                    Label(friend.displayName, systemImage: "person.circle.fill")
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
