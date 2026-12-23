import Foundation
import XCTest
@testable import PuzzleCore

final class SoundEffectsTests: XCTestCase {
    private func word(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }
    private func dword(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(word(data, offset)) | (UInt32(word(data, offset + 2)) << 16)
    }

    func testEveryEventHasADistinctDeterministicSafeWave() {
        var waves = Set<Data>()
        for event in HapticEvent.allCases {
            let data = SoundEffects.wav(for: event)
            XCTAssertEqual(data, SoundEffects.wav(for: event), event.rawValue)
            XCTAssertTrue(waves.insert(data).inserted, "distinct cue: \(event)")
            XCTAssertEqual(String(decoding: data[0..<4], as: UTF8.self), "RIFF")
            XCTAssertEqual(String(decoding: data[8..<12], as: UTF8.self), "WAVE")
            XCTAssertEqual(String(decoding: data[36..<40], as: UTF8.self), "data")
            XCTAssertEqual(dword(data, 4), UInt32(data.count - 8))
            XCTAssertEqual(dword(data, 40), UInt32(data.count - 44))
            XCTAssertEqual(dword(data, 24), UInt32(SoundEffects.sampleRate))
            XCTAssertEqual(word(data, 20), 1)
            XCTAssertEqual(word(data, 22), 1)
            XCTAssertEqual(word(data, 34), 16)
            let samples = stride(from: 44, to: data.count, by: 2).map { Int(Int16(bitPattern: word(data, $0))) }
            XCTAssertLessThanOrEqual(samples.count, SoundEffects.sampleRate * 2)
            XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0)
            XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 0, 19_661)
            XCTAssertEqual(samples.first, 0)
            XCTAssertEqual(samples.last, 0)
        }
    }

    func testThemesChangeOrdinaryTouchesButNotCosmicProgression() {
        XCTAssertEqual(SoundTheme.puzzle(.waterJugs), .water)
        XCTAssertEqual(SoundTheme.puzzle(.pegSolitaire), .tactile)
        XCTAssertEqual(SoundTheme.region("east-asia", fallback: .sudoku), .eastAsia)
        XCTAssertEqual(SoundTheme.region("unknown", fallback: .nonogram), .paint)
        let touches = Set(SoundTheme.allCases.map { SoundEffects.wav(for: .place, theme: $0) })
        XCTAssertEqual(touches.count, SoundTheme.allCases.count)
        for theme in SoundTheme.allCases {
            XCTAssertEqual(SoundEffects.wav(for: .promoted, theme: theme), SoundEffects.wav(for: .promoted))
        }
        XCTAssertLessThan(SoundEffects.wav(for: .select).count, SoundEffects.wav(for: .solved).count)
        XCTAssertLessThan(SoundEffects.wav(for: .solved).count, SoundEffects.wav(for: .fullClearGroup).count)
    }
}
