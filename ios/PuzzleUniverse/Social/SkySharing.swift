import CloudKit
import Foundation
import GameKit
import PuzzleCore

/// The player's sky, shared through CloudKit's public database so others can look at it. One
/// record per Game Center player, holding only the reward days; nothing is published until the
/// player turns sharing on (Friends), and turning it off removes the record. The choice belongs
/// to the Game Center player who made it, so another signing in on the device shares nothing.
/// Only builds signed for the internal container have it (see docs/public-sky.md).
@MainActor
enum SkySharing {
    static let recordType = "PlayerSkyV1"
    private static let field = "sky"
    private static let onKey = "logiverse.share-sky"
    private static let removalKey = "logiverse.share-sky.removal"
    private static let sentKey = "logiverse.share-sky.sent"

    /// Empty in builds without the CloudKit entitlement, where touching a container would crash.
    private static var database: CKDatabase? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalContainer") as? String,
              !id.isEmpty else { return nil }
        return CKContainer(identifier: id).publicCloudDatabase
    }

    static var isAvailable: Bool { database != nil }
    static var isOn: Bool { chosen(onKey) }

    /// Whether the signed-in player is the one stored under `key`.
    private static func chosen(_ key: String) -> Bool {
        guard let id = player?.gamePlayerID else { return false }
        return UserDefaults.standard.string(forKey: key) == id
    }

    /// The signed-in player, if their ID stays the same from one launch to the next.
    private static var player: GKLocalPlayer? {
        let local = GKLocalPlayer.local
        return local.isAuthenticated && local.scopedIDsArePersistent() ? local : nil
    }

    private static func recordID(_ player: GKPlayer) -> CKRecord.ID {
        CKRecord.ID(recordName: "sky-" + player.gamePlayerID)
    }

    static func turnOn(_ sky: PublicSky) async -> Bool {
        guard let player else { return false }
        UserDefaults.standard.set(player.gamePlayerID, forKey: onKey)
        UserDefaults.standard.removeObject(forKey: removalKey)
        UserDefaults.standard.removeObject(forKey: sentKey)
        return await publish(sky)
    }

    static func turnOff() async -> Bool {
        UserDefaults.standard.removeObject(forKey: onKey)
        UserDefaults.standard.set(player?.gamePlayerID, forKey: removalKey)
        return await remove()
    }

    /// Sends the sky if sharing is on and it changed since it was last sent, or finishes a
    /// removal that didn't go through.
    @discardableResult
    static func publish(_ sky: PublicSky) async -> Bool {
        guard isOn else {
            return chosen(removalKey) ? await remove() : true
        }
        guard let database, let player else { return false }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(sky) else { return false }
        let marker = Data(player.gamePlayerID.utf8) + data
        if UserDefaults.standard.data(forKey: sentKey) == marker { return true }
        do {
            let id = recordID(player)
            let record = (try? await database.record(for: id)) ?? CKRecord(recordType: recordType, recordID: id)
            record[field] = data
            _ = try await database.save(record)
            // Sharing may have been turned off while this was on its way.
            guard isOn else { return await remove() }
            UserDefaults.standard.set(marker, forKey: sentKey)
            return true
        } catch {
            return false
        }
    }

    private static func remove() async -> Bool {
        guard let database, let player else { return false }
        do {
            _ = try await database.deleteRecord(withID: recordID(player))
        } catch let error as CKError where error.code == .unknownItem {
            // Nothing was there.
        } catch {
            return false
        }
        UserDefaults.standard.removeObject(forKey: removalKey)
        UserDefaults.standard.removeObject(forKey: sentKey)
        return true
    }

    /// Another player's shared sky, or nil if they haven't shared one.
    static func sky(of other: GKPlayer) async throws -> PublicSky? {
        guard let database else { return nil }
        do {
            let record = try await database.record(for: recordID(other))
            return (record[field] as? Data).flatMap(PublicSky.init(shared:))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }
}
