import XCTest
@testable import ListenCore

final class TranscriptExportTests: XCTestCase {
    private func row(_ i: Int, _ start: Double, _ end: Double, _ text: String, continues: Bool = false) -> SegmentLogCSV.Row {
        .init(index: i, start: start, end: end, words: text.split(separator: " ").count,
              reason: nil, continues: continues, text: text)
    }

    private let date = "10월 19일 (월) 오후 6:14"
    private let head = "ListenClear 기록 · 10월 19일 (월) 오후 6:14 · 영어"

    /// 0,1은 이어서 말함 / 1→2 사이 3초 쉼 (새 문단)
    private var sample: [SegmentLogCSV.Row] {
        [row(0, 0, 2, "Hi, how are you doing?"),
         row(1, 2.3, 4, "I'm good, thanks."),
         row(2, 7, 9, "So what are we going to talk about today?")]
    }

    private let korean = [0: "안녕하세요, 잘 지내세요?", 1: "잘 지내요, 고마워요.", 2: "그럼 오늘은 무슨 이야기를 할까요?"]

    func testOriginalIsParagraphs() {
        let text = TranscriptExport.text(rows: sample, translations: [:], language: .english,
                                         dateLabel: date, mode: .original)
        XCTAssertEqual(text, """
        \(head)

        Hi, how are you doing? I'm good, thanks.

        So what are we going to talk about today?

        """)
    }

    func testWithTranslationAlternatesBySentence() {
        let text = TranscriptExport.text(rows: sample, translations: korean, language: .english,
                                         dateLabel: date, mode: .withTranslation)
        XCTAssertEqual(text, """
        \(head)

        Hi, how are you doing?
        안녕하세요, 잘 지내세요?

        I'm good, thanks.
        잘 지내요, 고마워요.

        So what are we going to talk about today?
        그럼 오늘은 무슨 이야기를 할까요?

        """)
    }

    func testUnitsCutWithoutPunctuationFormOneSentence() {
        let rows = [row(0, 0, 3, "I was thinking that maybe we could", continues: true),
                    row(1, 3.4, 5, "go to the park tomorrow."),
                    row(2, 5.5, 6.5, "Sounds good!")]
        let ko = [0: "나는 아마 우리가", 1: "내일 공원에 갈 수 있겠다고 생각했어.", 2: "좋아!"]
        XCTAssertEqual(TranscriptExport.sentences(in: rows), [[0..<2, 2..<3]])
        let text = TranscriptExport.text(rows: rows, translations: ko, language: .english,
                                         dateLabel: date, mode: .withTranslation)
        XCTAssertEqual(text, """
        \(head)

        I was thinking that maybe we could go to the park tomorrow.
        나는 아마 우리가 내일 공원에 갈 수 있겠다고 생각했어.

        Sounds good!
        좋아!

        """)
    }

    func testDistantUnitsAreNotJoined() {
        // 문장부호는 없지만 1.5초 이상 떨어져 있으면 따로 (2초 미만이라 문단은 같음)
        let rows = [row(0, 0, 2, "so anyway"), row(1, 3.7, 5, "let's start.")]
        XCTAssertEqual(TranscriptExport.sentences(in: rows), [[0..<1, 1..<2]])
    }

    func testSentenceDoesNotCrossParagraph() {
        // 문장부호 없이 끝났어도 2초 이상 쉬면 새 문단 → 새 문장
        let rows = [row(0, 0, 2, "well I guess"), row(1, 4.5, 6, "we should go.")]
        XCTAssertEqual(TranscriptExport.sentences(in: rows), [[0..<1], [1..<2]])
    }

    func testSentenceHasAtMostMaxUnits() {
        let rows = (0..<8).map { row($0, Double($0), Double($0) + 0.9, "and then") }
        let sentences = TranscriptExport.sentences(in: rows).flatMap { $0 }
        XCTAssertEqual(sentences.first, 0..<PlaybackRange.maxUnitsPerSentence)
        XCTAssertEqual(sentences.map(\.count).reduce(0, +), 8)
    }

    func testMandarinJoinsWithoutSpaces() {
        let rows = [row(0, 0, 2, "我觉得", continues: true), row(1, 2.2, 3, "今天很好。")]
        let text = TranscriptExport.text(rows: rows, translations: [0: "내 생각에", 1: "오늘은 좋아."],
                                         language: .mandarin, dateLabel: date, mode: .withTranslation)
        XCTAssertEqual(text, """
        ListenClear 기록 · 10월 19일 (월) 오후 6:14 · 중국어

        我觉得今天很好。
        내 생각에 오늘은 좋아.

        """)
    }

    func testMissingTranslationBlocksTranslatedExport() {
        var partial = korean
        partial[1] = nil
        XCTAssertEqual(TranscriptExport.missingTranslations(rows: sample, translations: partial), [1])
        XCTAssertNil(TranscriptExport.text(rows: sample, translations: partial, language: .english,
                                           dateLabel: date, mode: .withTranslation))
        // 원문만은 번역이 없어도 된다
        XCTAssertNotNil(TranscriptExport.text(rows: sample, translations: partial, language: .english,
                                              dateLabel: date, mode: .original))
    }

    func testEmptyTextUnitsAreSkipped() {
        let rows = [row(0, 0, 2, "Hello."), row(1, 2.2, 2.5, "  "), row(2, 2.7, 4, "Bye.")]
        XCTAssertEqual(TranscriptExport.missingTranslations(rows: rows, translations: [0: "안녕.", 2: "잘 가."]), [])
        let text = TranscriptExport.text(rows: rows, translations: [0: "안녕.", 2: "잘 가."], language: .english,
                                         dateLabel: date, mode: .withTranslation)
        XCTAssertEqual(text, "\(head)\n\nHello.\n안녕.\n\nBye.\n잘 가.\n")
    }

    func testBlankTranslationCountsAsMissing() {
        var blank = korean
        blank[1] = "   "
        blank[2] = ""
        XCTAssertEqual(TranscriptExport.missingTranslations(rows: sample, translations: blank), [1, 2])
        // 빈 번역이 있으면 번역 포함 내보내기는 막힌다 (번역 줄이 조용히 빠지지 않게)
        XCTAssertNil(TranscriptExport.text(rows: sample, translations: blank, language: .english,
                                           dateLabel: date, mode: .withTranslation))
    }

    /// 0~6번 단위 (글은 t0~t6)
    private var seven: [SegmentLogCSV.Row] {
        (0..<7).map { row($0, Double($0) * 3, Double($0) * 3 + 1, "t\($0)") }
    }

    func testFillRequestsSplitIntoContiguousRunsWithContext() {
        // 2, 3, 6번이 빠짐 → [2, 3]과 [6] 두 구간
        let done = [0: "가", 1: "나", 4: "다", 5: "라"]
        let requests = TranscriptExport.fillRequests(rows: seven, translations: done, language: .english)
        XCTAssertEqual(requests, [
            // 앞은 0, 1번(둘뿐), 뒤는 4, 5, 6번(반경 3)
            .init(ids: [2, 3], texts: ["t2", "t3"], leadingContext: "t0 t1", trailingContext: "t4 t5 t6"),
            // 앞은 3, 4, 5번(반경 3), 뒤는 없음
            .init(ids: [6], texts: ["t6"], leadingContext: "t3 t4 t5", trailingContext: nil),
        ])
    }

    func testFillRequestsRespectContextRadius() {
        let done = [0: "가", 1: "나", 4: "다", 5: "라"]
        let requests = TranscriptExport.fillRequests(rows: seven, translations: done, language: .english,
                                                     contextRadius: 1)
        XCTAssertEqual(requests.map(\.leadingContext), ["t1", "t5"])
        XCTAssertEqual(requests.map(\.trailingContext), ["t4", nil])
    }

    func testFillRequestsSkipBlankRows() {
        let rows = [row(0, 0, 1, "Hello."), row(1, 1.2, 1.5, "  "), row(2, 1.7, 3, "x"), row(3, 3.2, 4, "y")]
        // 빈 단위는 번역 대상도, 문맥도 아니다
        let requests = TranscriptExport.fillRequests(rows: rows, translations: [0: "안녕."], language: .english)
        XCTAssertEqual(requests, [.init(ids: [2, 3], texts: ["x", "y"], leadingContext: "Hello.", trailingContext: nil)])
        // 빈 단위가 구간을 나누고, 문맥은 빈 단위를 건너뛴다
        let split = TranscriptExport.fillRequests(
            rows: [row(0, 0, 1, "a."), row(1, 1.2, 1.5, "  "), row(2, 1.7, 3, "b.")],
            translations: [:], language: .english)
        XCTAssertEqual(split, [
            .init(ids: [0], texts: ["a."], leadingContext: nil, trailingContext: "b."),
            .init(ids: [2], texts: ["b."], leadingContext: "a.", trailingContext: nil),
        ])
    }

    func testFillRequestsTreatBlankTranslationAsMissing() {
        var blank = korean
        blank[1] = " "
        let requests = TranscriptExport.fillRequests(rows: sample, translations: blank, language: .english)
        XCTAssertEqual(requests, [
            .init(ids: [1], texts: ["I'm good, thanks."], leadingContext: "Hi, how are you doing?",
                  trailingContext: "So what are we going to talk about today?"),
        ])
    }

    func testFillRequestsJoinContextWithLanguageSeparator() {
        let rows = [row(0, 0, 1, "我"), row(1, 1.2, 2, "你"), row(2, 2.2, 3, "他")]
        let requests = TranscriptExport.fillRequests(rows: rows, translations: [0: "나", 1: "너"], language: .mandarin)
        XCTAssertEqual(requests, [.init(ids: [2], texts: ["他"], leadingContext: "我你", trailingContext: nil)])
    }

    func testFillRequestsEmptyWhenNothingMissing() {
        XCTAssertEqual(TranscriptExport.fillRequests(rows: sample, translations: korean, language: .english), [])
        XCTAssertEqual(TranscriptExport.fillRequests(rows: [], translations: [:], language: .english), [])
    }

    func testEmptySession() {
        XCTAssertEqual(TranscriptExport.sentences(in: []), [])
        XCTAssertEqual(TranscriptExport.text(rows: [], translations: [:], language: .english,
                                             dateLabel: date, mode: .original), "\(head)\n")
    }
}
