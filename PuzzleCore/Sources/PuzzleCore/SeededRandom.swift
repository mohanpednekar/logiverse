import Foundation

/// SplitMix64: a tiny, fast, fully specified PRNG.
///
/// Every generator draws only from this type, so the same seed yields the same
/// puzzle on every device and platform. The Android port must implement the
/// identical algorithm (64-bit wrapping arithmetic) to share daily challenges.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform integer in `0..<upperBound` (Lemire-free modulo with rejection; portable).
    public mutating func int(below upperBound: Int) -> Int {
        precondition(upperBound > 0)
        let bound = UInt64(upperBound)
        let limit = UInt64.max - (UInt64.max % bound)
        var value = next()
        while value >= limit { value = next() }
        return Int(value % bound)
    }

    /// Uniform double in `0..<1`.
    public mutating func unit() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// Fisher–Yates shuffle with a portable, specified draw order.
    public mutating func shuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, to: 0, by: -1) {
            let j = int(below: i + 1)
            array.swapAt(i, j)
        }
    }

    public mutating func shuffled<T>(_ array: [T]) -> [T] {
        var copy = array
        shuffle(&copy)
        return copy
    }
}

public enum Seeds {
    /// Mixes several values into one well-distributed seed.
    public static func combine(_ parts: UInt64...) -> UInt64 {
        var rng = SeededRandom(seed: 0x5055_5A5A_4C45_0001)  // "PUZZLE"
        var acc: UInt64 = 0
        for part in parts {
            rng = SeededRandom(seed: rng.next() ^ part)
            acc = acc &* 31 &+ rng.next()
        }
        return acc
    }

    /// Stable identifier for a kind, independent of Swift's hashing.
    public static func code(for kind: PuzzleKind) -> UInt64 {
        kind.rawValue.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
    }

    public static func code(for difficulty: Difficulty) -> UInt64 {
        switch difficulty {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        case .expert: 4
        case .beginner: 5
        }
    }
}
