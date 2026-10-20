import XCTest
@testable import ListenCore

final class ParagraphGroupingTests: XCTestCase {
    private func item(_ i: Int, _ start: Double, _ end: Double, _ ends: Bool = true) -> PlaybackRange.Item {
        .init(index: i, start: start, end: end, endsSentence: ends)
    }

    func testEmpty() {
        XCTAssertEqual(ParagraphGrouping.group([]), [])
    }

    func testLongPauseStartsNewParagraph() {
        // 0,1은 이어서 말함 / 1→2 사이 3초 쉼 / 2,3은 이어서 말함
        let items = [item(0, 0, 2), item(1, 2.5, 4), item(2, 7, 9), item(3, 9.3, 11)]
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<2, 2..<4])
    }

    func testShortPausesStayTogether() {
        let items = [item(0, 0, 2), item(1, 3.9, 5), item(2, 6.5, 8)]
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<3])
    }

    func testExactlyTwoSecondsSplits() {
        let items = [item(0, 0, 2), item(1, 4, 5)]
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<1, 1..<2])
    }

    func testSoftMaxSplitsAtSentenceEnd() {
        // 쉼 없이 10문장: 8번째 문장 뒤(문장부호로 끝남)에서 나눈다
        let items = (0..<10).map { item($0, Double($0), Double($0) + 0.9) }
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<8, 8..<10])
    }

    func testSoftMaxWaitsForSentenceEnd() {
        // 7~9번째가 문장부호 없이 이어지면 문장이 끝난 뒤에 나눈다
        let items = (0..<11).map { item($0, Double($0), Double($0) + 0.9, !(7...8).contains($0)) }
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<10, 10..<11])
    }

    func testHardMaxWithoutPunctuation() {
        let items = (0..<15).map { item($0, Double($0), Double($0) + 0.9, false) }
        XCTAssertEqual(ParagraphGrouping.group(items), [0..<12, 12..<15])
    }
}
