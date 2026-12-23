import Foundation
import XCTest
@testable import PuzzleCore

final class AmbientMusicTests: XCTestCase {
    func testAllThemesHaveOriginalBoundedCircularPCM() {
        var fingerprints = Set<UInt64>()
        for theme in SoundTheme.allCases {
            let wave = AmbientMusic.wav(for: theme)
            XCTAssertEqual(wave.count, 44 + AmbientMusic.loopFrames * 2, "\(theme)")
            guard wave.count == 44 + AmbientMusic.loopFrames * 2 else { continue }
            XCTAssertEqual(String(decoding: wave.prefix(4), as: UTF8.self), "RIFF")
            XCTAssertEqual(String(decoding: wave[8..<12], as: UTF8.self), "WAVE")
            XCTAssertEqual(String(decoding: wave[36..<40], as: UTF8.self), "data")
            let samples = stride(from: 44, to: wave.count, by: 2).map {
                Int(Int16(bitPattern: UInt16(wave[$0]) | (UInt16(wave[$0+1]) << 8)))
            }
            let peak = samples.reduce(0) { max($0, abs($1)) }
            let rms = sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count))
            let dc = samples.reduce(0.0) { $0 + Double($1) } / Double(samples.count)
            XCTAssertLessThanOrEqual(peak, 5_244, "quiet headroom: \(theme)")
            XCTAssertGreaterThan(rms, 300, "not empty: \(theme)")
            XCTAssertLessThan(abs(dc), 50, "no DC bias: \(theme)")
            // Check the actual circular sample/slope jumps; no artificially zeroed clip edges.
            let first = samples[0], last = samples[samples.count-1]
            XCTAssertLessThan(abs(first - last), 700, "seam: \(theme)")
            let slopeBefore = last - samples[samples.count-2], slopeAfter = samples[1] - first
            XCTAssertLessThan(abs(slopeAfter - slopeBefore), 1_000, "seam slope: \(theme)")
            let hash = stride(from: 0, to: samples.count, by: 1009).reduce(UInt64(1469598103934665603)) {
                ($0 ^ UInt64(bitPattern: Int64(samples[$1]))) &* 1099511628211
            }
            XCTAssertTrue(fingerprints.insert(hash).inserted, "distinct palette: \(theme)")
        }
    }

    func testRenderingSameThemeIsDeterministic() {
        XCTAssertEqual(AmbientMusic.wav(for: .cosmic), AmbientMusic.wav(for: .cosmic))
    }
}
