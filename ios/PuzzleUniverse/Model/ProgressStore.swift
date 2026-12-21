import Foundation
import Observation
import PuzzleCore

struct KindStats: Codable, Hashable {
    var started = 0
    var solved = 0
    var bestTimes: [Difficulty: TimeInterval] = [:]
    var totalTime: TimeInterval = 0
}

struct Settings: Codable, Hashable {
    var haptics = true
    var highlightConflicts = true
    var highlightPeers = true
}

/// Everything the player has done, persisted as one small JSON blob.
private struct SaveData: Codable {
    var stats: [PuzzleKind: KindStats] = [:]
    var dailyCompleted: [String: Set<PuzzleKind>] = [:]
    var inProgress: [String: GameSession] = [:]
    var lastSessionID: String?
    var recentIDs: [String] = []
    var settings = Settings()
    /// Solved level indices per pack id. Optional so saves from before packs still decode.
    var packsSolved: [String: Set<Int>]?
}

@MainActor
@Observable
final class ProgressStore {
    private var data: SaveData {
        didSet { scheduleSave() }
    }

    private let defaults: UserDefaults
    private let key = "puzzle-universe.save.v1"
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let blob = defaults.data(forKey: key), let decoded = try? JSONDecoder().decode(SaveData.self, from: blob) {
            data = decoded
        } else {
            data = SaveData()
        }
    }

    // MARK: Settings

    var settings: Settings {
        get { data.settings }
        set { data.settings = newValue }
    }

    // MARK: Stats

    func stats(for kind: PuzzleKind) -> KindStats { data.stats[kind] ?? KindStats() }

    var totalSolved: Int { data.stats.values.reduce(0) { $0 + $1.solved } }

    func recordStart(_ kind: PuzzleKind) {
        data.stats[kind, default: KindStats()].started += 1
    }

    /// Records a win. Returns true if it set a new best time.
    @discardableResult
    func recordSolve(_ session: GameSession) -> Bool {
        let kind = session.puzzle.kind
        guard session.completed else { return false }
        let daily = session.dailyDay
        // A daily replay is allowed for practice, but it cannot inflate the stats or
        // best time, even if the app was relaunched or the date has rolled over.
        if let daily, dailyCompleted(daily).contains(kind) {
            clearSession(id: session.puzzle.id)
            return false
        }
        var s = data.stats[kind] ?? KindStats()
        s.solved += 1
        s.totalTime += session.elapsed
        var isBest = false
        // Hinted solves still count, but don't set records.
        if session.hintsUsed == 0, s.bestTimes[session.puzzle.difficulty].map({ session.elapsed < $0 }) ?? true {
            s.bestTimes[session.puzzle.difficulty] = session.elapsed
            isBest = true
        }
        data.stats[kind] = s
        if let daily {
            data.dailyCompleted[daily.description, default: []].insert(kind)
        }
        if let level = session.packLevel {
            markPackLevelSolved(level)
        }
        clearSession(id: session.puzzle.id)
        return isBest
    }

    // MARK: Packs

    func solvedLevels(in packID: String) -> Set<Int> { data.packsSolved?[packID] ?? [] }

    func markPackLevelSolved(_ level: PackLevelRef) {
        var all = data.packsSolved ?? [:]
        all[level.packID, default: []].insert(level.index)
        data.packsSolved = all
    }

    /// Levels open in order: the first, every solved one, and the one after each solved one.
    func isUnlocked(_ level: PackLevelRef) -> Bool {
        let solved = solvedLevels(in: level.packID)
        return level.index == 0 || solved.contains(level.index) || solved.contains(level.index - 1)
    }

    func isComplete(_ pack: PuzzlePack) -> Bool {
        solvedLevels(in: pack.id).isSuperset(of: pack.levels.map(\.ref.index))
    }

    /// The first unsolved level, or nil once the pack is complete.
    func nextLevel(in pack: PuzzlePack) -> PackLevel? {
        let solved = solvedLevels(in: pack.id)
        return pack.levels.first { !solved.contains($0.ref.index) }
    }

    // MARK: Daily

    func dailyCompleted(_ day: DayKey) -> Set<PuzzleKind> { data.dailyCompleted[day.description] ?? [] }

    /// Consecutive days (ending today or yesterday) on which at least one daily was solved.
    func dailyStreak(today: DayKey) -> Int {
        var day = dailyCompleted(today).isEmpty ? today.adding(days: -1) : today
        var streak = 0
        while !dailyCompleted(day).isEmpty {
            streak += 1
            day = day.adding(days: -1)
        }
        return streak
    }

    // MARK: In-progress games

    func savedSession(id: String) -> GameSession? { data.inProgress[id] }

    var lastSession: GameSession? {
        guard let id = data.lastSessionID else { return nil }
        return data.inProgress[id]
    }

    func save(_ session: GameSession) {
        guard !session.completed else { return }
        data.inProgress[session.puzzle.id] = session
        data.lastSessionID = session.puzzle.id
        data.recentIDs.removeAll { $0 == session.puzzle.id }
        data.recentIDs.append(session.puzzle.id)
        // Keep the save small: drop stale games beyond the most recent dozen.
        while data.recentIDs.count > 12 {
            data.inProgress.removeValue(forKey: data.recentIDs.removeFirst())
        }
    }

    func clearSession(id: String) {
        data.inProgress.removeValue(forKey: id)
        data.recentIDs.removeAll { $0 == id }
        if data.lastSessionID == id { data.lastSessionID = nil }
    }

    func resetAll() {
        let settings = data.settings
        data = SaveData()
        data.settings = settings
    }

    // MARK: Persistence

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    func flush() {
        if let blob = try? JSONEncoder().encode(data) {
            defaults.set(blob, forKey: key)
        }
    }
}
