import Foundation

/// Original synthesized timbres: puzzle surfaces, regions, and cosmic navigation.
public enum SoundTheme: String, CaseIterable, Hashable, Sendable {
    case cosmic, number, paint, tactile, water
    case world, eastAsia, southAsia, southeastAsia, westAsia, africa, europe, americas

    public static func puzzle(_ kind: PuzzleKind?) -> Self {
        guard let kind else { return .cosmic }
        switch kind {
        case .waterJugs: return .water
        case .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .shapeFit, .slidingTiles: return .tactile
        case .nonogram, .mapColouring, .lightUp, .maze: return .paint
        default: return .number
        }
    }

    public static func region(_ id: String, fallback: PuzzleKind?) -> Self {
        switch id {
        case "world": return .world
        case "east-asia": return .eastAsia
        case "south-asia": return .southAsia
        case "southeast-asia": return .southeastAsia
        case "west-asia": return .westAsia
        case "africa": return .africa
        case "europe": return .europe
        case "americas": return .americas
        default: return .puzzle(fallback)
        }
    }

    fileprivate var tone: (pitch: Double, brightness: Double) {
        switch self {
        case .cosmic: (1.0, 0.14)
        case .number: (1.07, 0.08)
        case .paint: (1.16, 0.04)
        case .tactile: (0.78, 0.27)
        case .water: (0.94, 0.03)
        case .world: (1.0, 0.10)
        case .eastAsia: (1.16, 0.20)
        case .southAsia: (0.94, 0.17)
        case .southeastAsia: (1.05, 0.24)
        case .westAsia: (0.87, 0.12)
        case .africa: (0.78, 0.22)
        case .europe: (1.04, 0.09)
        case .americas: (0.90, 0.26)
        }
    }
}

/// Deterministic, original one-shot sound effects, generated from oscillators and envelopes.
/// No sampled recordings, audio frameworks, downloads, or music.
public enum SoundEffects {
    public static let sampleRate = 22_050

    private struct Tone {
        let at: Double
        let length: Double
        let from: Double
        let to: Double
        let gain: Double
    }

    private static func t(_ at: Double, _ length: Double, _ from: Double, _ to: Double? = nil, _ gain: Double = 0.30) -> Tone {
        Tone(at: at, length: length, from: from, to: to ?? from, gain: gain)
    }

    /// Related sounds share a motif, but each event has a deliberately different cue.
    private static func notes(_ event: HapticEvent) -> [Tone] {
        switch event {
        case .select: [t(0, 0.034, 700, 900, 0.12)]
        case .place: [t(0, 0.070, 520, 740, 0.26)]
        case .clear: [t(0, 0.075, 620, 380, 0.20)]
        case .mark: [t(0, 0.042, 980, 780, 0.10)]
        case .paint: [t(0, 0.037, 440, 480, 0.10)]
        case .undo: [t(0, 0.09, 680, 400, 0.23)]
        case .hint: [t(0, 0.09, 580), t(0.09, 0.14, 880)]
        case .conflict: [t(0, 0.11, 330, 260, 0.23), t(0.09, 0.10, 220, nil, 0.12)]
        case .lineComplete: [t(0, 0.11, 660), t(0.08, 0.17, 990)]
        case .checkClean: [t(0, 0.11, 720), t(0.10, 0.20, 1080)]
        case .mistakesRemoved: [t(0, 0.12, 470, 350), t(0.12, 0.13, 330)]
        case .toggle: [t(0, 0.045, 620, 820, 0.13)]
        case .confirm: [t(0, 0.12, 440, 660, 0.23)]
        case .destructive: [t(0, 0.15, 320, 160, 0.25)]
        case .reward: [t(0, 0.12, 660), t(0.09, 0.18, 880), t(0.19, 0.22, 1320, nil, 0.20)]
        case .move: [t(0, 0.06, 340, 460, 0.20), t(0.055, 0.085, 260, nil, 0.16)]
        case .stuck: [t(0, 0.13, 460, 280, 0.20), t(0.10, 0.12, 260, 180, 0.12)]
        case .countdownTick: [t(0, 0.045, 520, nil, 0.10)]
        case .clockTick: [t(0, 0.028, 430, nil, 0.045)]
        case .countdownGo: [t(0, 0.16, 520, 1040, 0.32)]
        case .relegated: [t(0, 0.17, 560, 460), t(0.16, 0.20, 370, 280, 0.20)]
        case .launch: [t(0, 0.85, 150, 370, 0.22), t(0.20, 0.65, 310, 680, 0.13)]
        case .arrive: [t(0, 0.22, 420, 160, 0.25), t(0.05, 0.22, 660, 440, 0.11)]
        case .gather: [t(0, 0.95, 200, 510, 0.18), t(0.24, 0.7, 320, 640, 0.15), t(0.62, 0.55, 480, 810, 0.13)]
        case .solved: [t(0, 0.15, 523), t(0.12, 0.19, 659), t(0.25, 0.27, 784)]
        case .personalBest: [t(0, 0.12, 659), t(0.09, 0.15, 880), t(0.19, 0.25, 1318)]
        case .streakExtended: [t(0, 0.17, 440), t(0.15, 0.23, 660), t(0.29, 0.32, 880)]
        case .unlock: [t(0, 0.18, 440), t(0.14, 0.24, 740), t(0.32, 0.35, 990)]
        case .promoted: [t(0, 0.15, 392), t(0.12, 0.18, 523), t(0.24, 0.24, 784), t(0.38, 0.37, 1046)]
        case .packFinished: [t(0, 0.15, 440), t(0.12, 0.15, 554), t(0.24, 0.18, 659), t(0.38, 0.42, 880)]
        case .milestone: [t(0, 0.22, 330), t(0.18, 0.24, 523), t(0.37, 0.26, 660), t(0.60, 0.55, 990)]
        case .meteorShower: [t(0, 0.21, 1100, 660), t(0.12, 0.20, 1300, 700), t(0.27, 0.24, 1430, 880), t(0.42, 0.34, 1000, 523)]
        case .tierReward: [t(0, 0.48, 330, 523, 0.22), t(0.24, 0.65, 440, 784, 0.17), t(0.52, 0.46, 660, 880, 0.12)]
        case .fullClear: [t(0, 0.43, 300, 100, 0.19), t(0.48, 0.52, 150, 460, 0.32), t(0.54, 0.48, 880, 660, 0.21)]
        case .tierRewardGroup: [t(0, 0.40, 330, 523, 0.20), t(0.21, 0.42, 440, 660, 0.19), t(0.40, 0.48, 523, 880, 0.17), t(0.62, 0.68, 660, 1100, 0.18)]
        case .fullClearGroup: [t(0, 0.48, 290, 90, 0.20), t(0.54, 0.65, 190, 420, 0.32), t(0.68, 0.70, 660, 1320, 0.16), t(0.89, 0.55, 1046, 660, 0.15)]
        case .promotedGrand: [t(0, 0.14, 392), t(0.10, 0.15, 523), t(0.20, 0.17, 659), t(0.30, 0.2, 784), t(0.40, 0.26, 1046), t(0.52, 0.7, 784, 1318, 0.2)]
        case .arriveGrand: [t(0, 0.3, 330, 140, 0.28), t(0.08, 0.5, 523, 784, 0.16), t(0.42, 0.75, 659, 1046, 0.14)]
        case .voyage: [t(0, 1.0, 130, 330, 0.22), t(0.5, 0.9, 260, 620, 0.14), t(1.1, 0.6, 520, 880, 0.11)]
        }
    }

    private static func resolvedTheme(_ theme: SoundTheme, for event: HapticEvent) -> SoundTheme {
        switch event {
        case .launch, .arrive, .gather, .voyage, .arriveGrand, .promotedGrand, .promoted, .relegated, .streakExtended, .milestone,
             .meteorShower, .tierReward, .fullClear, .tierRewardGroup, .fullClearGroup, .unlock:
            return .cosmic
        default: return theme
        }
    }

    /// A mono PCM16 wave, with short attack/release envelopes and gentle peak headroom.
    public static func wav(for event: HapticEvent, theme: SoundTheme = .cosmic) -> Data {
        let tones = notes(event)
        let profile = resolvedTheme(theme, for: event).tone
        let duration = tones.map { $0.at + $0.length }.max() ?? 0
        let count = Int(ceil(duration * Double(sampleRate))) + 1
        var mix = [Double](repeating: 0, count: count)
        for tone in tones {
            let start = Int((tone.at * Double(sampleRate)).rounded())
            let length = Int((tone.length * Double(sampleRate)).rounded())
            guard length > 1 else { continue }
            let attack = min(0.012, tone.length * 0.20), release = min(0.045, tone.length * 0.35)
            for offset in 0..<length where start + offset < count {
                let time = Double(offset) / Double(sampleRate)
                let edge = max(0, min(1, time / attack, (tone.length - time) / release))
                let envelope = edge * edge * exp(-2 * time / tone.length)
                let phase = 2 * Double.pi * profile.pitch * (tone.from * time + (tone.to - tone.from) * time * time / (2 * tone.length))
                mix[start + offset] += tone.gain * envelope * (sin(phase) + profile.brightness * sin(phase * 2))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); put(UInt32(36 + count * 2)); data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(sampleRate)); put(UInt32(sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(UInt32(count * 2))
        for sample in mix {
            put(Int16((max(-0.6, min(0.6, sample * 0.45)) * Double(Int16.max)).rounded()))
        }
        return data
    }
}
