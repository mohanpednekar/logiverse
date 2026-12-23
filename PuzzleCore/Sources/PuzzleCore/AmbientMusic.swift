import Foundation

/// Original eight-bar ambient score, synthesized as a circular PCM loop. No recordings or sampled melodies.
public enum AmbientMusic {
    public static let sampleRate = 22_050
    public static let samplesPerBeat = 18_375 // 72 bpm, integral samples per beat
    public static let loopFrames = 32 * samplesPerBeat

    private struct Profile {
        let root: Int
        let scale: [Int]
        let brightness: Double
        let phraseShift: Int
    }

    private static let major = [0, 2, 4, 5, 7, 9, 11]
    private static let minor = [0, 2, 3, 5, 7, 8, 10]
    private static let dorian = [0, 2, 3, 5, 7, 9, 10]

    private static func profile(_ theme: SoundTheme) -> Profile {
        switch theme {
        case .cosmic: return .init(root: 50, scale: dorian, brightness: 0.16, phraseShift: 0)
        case .number: return .init(root: 48, scale: major, brightness: 0.19, phraseShift: 1)
        case .paint: return .init(root: 53, scale: major, brightness: 0.10, phraseShift: 2)
        case .tactile: return .init(root: 45, scale: minor, brightness: 0.23, phraseShift: 3)
        case .water: return .init(root: 52, scale: dorian, brightness: 0.07, phraseShift: 4)
        case .world: return .init(root: 48, scale: dorian, brightness: 0.12, phraseShift: 5)
        case .eastAsia: return .init(root: 51, scale: major, brightness: 0.18, phraseShift: 6)
        case .southAsia: return .init(root: 49, scale: dorian, brightness: 0.20, phraseShift: 7)
        case .southeastAsia: return .init(root: 54, scale: major, brightness: 0.24, phraseShift: 8)
        case .westAsia: return .init(root: 46, scale: minor, brightness: 0.13, phraseShift: 9)
        case .africa: return .init(root: 47, scale: dorian, brightness: 0.25, phraseShift: 10)
        case .europe: return .init(root: 50, scale: major, brightness: 0.09, phraseShift: 11)
        case .americas: return .init(root: 45, scale: dorian, brightness: 0.17, phraseShift: 12)
        }
    }

    /// Degree indices are allowed to extend into higher octaves; profile changes are musical
    /// variation, not imitation of a region's traditional melodies or instruments.
    private static func pitch(_ degree: Int, _ profile: Profile) -> Double {
        let midi = profile.root + profile.scale[degree % 7] + 12 * (degree / 7)
        return 440 * pow(2, Double(midi - 69) / 12)
    }

    public static func wav(for theme: SoundTheme) -> Data {
        let p = profile(theme)
        let roots = [0, 5, 3, 4, 0, 2, 3, 4]
        // Two four-bar phrases: opening, response, rest, resolve. Sparse and unmetered-sounding
        // in play; the score never follows the puzzle clock, input or success.
        let melody: [[Int?]] = [[2, 4], [3, nil], [2, 1], [nil, 4],
                                 [4, 6], [5, nil], [3, 2], [1, nil]]
        var mix = [Double](repeating: 0, count: loopFrames)
        func note(beat: Double, length: Double, frequency: Double, gain: Double,
                  attack: Double, release: Double, bright: Double) {
            let start = Int((beat * Double(samplesPerBeat)).rounded())
            let count = Int((length * Double(samplesPerBeat)).rounded())
            let a = max(1, Int(attack * Double(samplesPerBeat)))
            let r = max(1, Int(release * Double(samplesPerBeat)))
            let step = 2 * Double.pi * frequency / Double(sampleRate)
            for i in 0..<count {
                let edge = min(1, Double(i) / Double(a), Double(count - 1 - i) / Double(r))
                // Raised-cosine edges are differentiable; tails wrap on the circular timeline.
                let envelope = 0.5 - 0.5 * cos(.pi * max(0, edge))
                let phase = step * Double(i)
                let signal = sin(phase) + bright * sin(phase * 2) + bright * 0.22 * sin(phase * 3)
                mix[(start + i) % loopFrames] += gain * envelope * signal
            }
        }
        for bar in roots.indices {
            // Rendering is done in a cancellable utility task; do not spend time on a departed route.
            if Task.isCancelled { return Data() }
            let beat = Double(bar * 4), root = roots[bar]
            note(beat: beat, length: 4.8, frequency: pitch(root, p) / 2, gain: 0.055,
                 attack: 0.9, release: 1.3, bright: p.brightness * 0.4)
            for degree in [root + 2, root + 4, root + 8] {
                note(beat: beat, length: 4.8, frequency: pitch(degree, p), gain: 0.029,
                     attack: 1.15, release: 1.45, bright: p.brightness)
            }
            let phrase = melody[bar]
            for (i, relative) in phrase.enumerated() {
                guard let relative else { continue }
                let degree = 7 + (root + relative + (p.phraseShift % 2)) % 7
                let delay = i == 0 ? 0.65 : 2.45
                note(beat: beat + delay, length: 2.0, frequency: pitch(degree, p), gain: 0.026,
                     attack: 0.16, release: 1.45, bright: p.brightness * 1.3)
            }
            if bar.isMultiple(of: 2) == (p.phraseShift.isMultiple(of: 2)) {
                note(beat: beat + 3.05, length: 1.45, frequency: pitch(root + 11, p), gain: 0.011,
                     attack: 0.1, release: 1.25, bright: p.brightness * 0.7)
            }
        }
        if Task.isCancelled { return Data() }
        let peak = max(mix.reduce(0.0) { max($0, abs($1)) }, 0.001)
        let gain = 0.16 / peak
        var result = Data()
        result.reserveCapacity(44 + loopFrames * 2)
        func put<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { result.append(contentsOf: $0) }
        }
        result.append(contentsOf: "RIFF".utf8); put(UInt32(36 + loopFrames * 2)); result.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(sampleRate)); put(UInt32(sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        result.append(contentsOf: "data".utf8); put(UInt32(loopFrames * 2))
        for sample in mix { put(Int16((sample * gain * Double(Int16.max)).rounded())) }
        return result
    }
}
