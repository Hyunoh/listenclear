import XCTest
@testable import ListenCore

final class PlaybackTests: XCTestCase {
    private func item(_ i: Int, _ start: Double, _ end: Double, _ ends: Bool) -> PlaybackRange.Item {
        .init(index: i, start: start, end: end, endsSentence: ends)
    }

    func testSentenceJoinsContinuedUnits() {
        // 0: 끝난 문장 / 1,2: 이어지는 두 조각 / 3: 새 문장
        let items = [item(0, 0, 2, true), item(1, 2.2, 5, false), item(2, 5.1, 7, true), item(3, 7.2, 9, true)]
        XCTAssertEqual(PlaybackRange.sentence(around: 1, in: items), 1...2)
        XCTAssertEqual(PlaybackRange.sentence(around: 2, in: items), 1...2)
        XCTAssertEqual(PlaybackRange.sentence(around: 0, in: items), 0...0)
        XCTAssertEqual(PlaybackRange.sentence(around: 3, in: items), 3...3)
    }

    func testLongGapBreaksSentence() {
        let items = [item(0, 0, 2, false), item(1, 4, 6, true)]
        XCTAssertEqual(PlaybackRange.sentence(around: 1, in: items), 1...1)
    }

    func testSentenceIsCapped() {
        let items = (0..<10).map { item($0, Double($0), Double($0) + 0.9, false) }
        XCTAssertEqual(PlaybackRange.sentence(around: 0, in: items).count, PlaybackRange.maxUnitsPerSentence)
    }

    func testPaddingIsClampedToFile() {
        let items = [item(0, 0.2, 2, true), item(1, 2.4, 5, true)]
        let r = PlaybackRange.padded(1...1, in: items, leadIn: 0.5, tail: 0.8, duration: 10)
        XCTAssertEqual(r.start, 1.9, accuracy: 0.001)
        XCTAssertEqual(r.end, 5.8, accuracy: 0.001)
        let last = PlaybackRange.padded(1...1, in: items, leadIn: 0.5, tail: 0.8, duration: 5.5)
        XCTAssertEqual(last.end, 5.5, accuracy: 0.001)
        let first = PlaybackRange.padded(0...1, in: items, leadIn: 0.5, tail: 0.8, duration: 10)
        XCTAssertEqual(first.start, 0)
        XCTAssertEqual(first.end, 5.8, accuracy: 0.001)
    }

    func testQuietAudioIsAmplifiedWithoutClipping() {
        var samples = (0..<1600).map { Float(sin(Double($0) * 0.2)) * 0.01 }
        let g = samples.withUnsafeMutableBufferPointer { PlaybackGain.normalize($0) }
        XCTAssertEqual(g, PlaybackGain.maxGain)
        XCTAssertTrue(samples.allSatisfy { abs($0) <= 1 })
        XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0.1)
    }

    func testLoudAudioIsUnchanged() {
        var samples = (0..<1600).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let before = samples
        let g = samples.withUnsafeMutableBufferPointer { PlaybackGain.normalize($0) }
        XCTAssertEqual(g, 1)
        XCTAssertEqual(samples, before)
    }

    func testLimiterNeverExceedsOne() {
        for x in stride(from: -20.0 as Float, through: 20, by: 0.5) {
            XCTAssertLessThanOrEqual(abs(PlaybackGain.limit(x)), 1)
        }
        XCTAssertEqual(PlaybackGain.limit(0.5), 0.5)
    }
}
