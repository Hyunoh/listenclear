import XCTest
@testable import ListenCore

final class AudioChunkTests: XCTestCase {
    func testRoundTrip() {
        let chunk = AudioChunk(seq: 42, captureTime: 1234.5678, samples: [0, 1, -1, .max, .min, 300])
        let data = chunk.encoded()
        XCTAssertEqual(data.count, AudioChunk.headerSize + 12)
        XCTAssertEqual(AudioChunk.decode(data), chunk)
    }

    func testRejectsBadMagicAndLength() {
        var data = AudioChunk(seq: 1, captureTime: 0, samples: [1, 2]).encoded()
        XCTAssertNil(AudioChunk.decode(data.dropLast()))
        data[0] = 0
        XCTAssertNil(AudioChunk.decode(data))
    }

    func testDuration() {
        XCTAssertEqual(AudioChunk(seq: 0, captureTime: 0, samples: Array(repeating: 0, count: 1600)).duration, 0.1, accuracy: 1e-9)
    }
}

final class WCMessageTests: XCTestCase {
    func testRoundTripAllMessages() {
        let messages: [WCMessage] = [
            .sessionStart(SessionStartPayload(inputSource: .watch)),
            .sessionStart(SessionStartPayload(inputSource: .watch, requestID: "A1")),
            .sessionStop,
            .sessionState(SessionStatePayload(isRecording: false, engine: .deepgram, inputSource: .watch, preset: "balanced",
                                              startRequestID: "A1")),
            .sessionState(SessionStatePayload(isRecording: true, engine: .deepgram, inputSource: .watch, preset: "balanced",
                                              listeningLanguage: .mandarin)),
            .lookupResult(LookupResultPayload(id: 2, headword: "打包", partOfSpeech: nil,
                                              senses: [.init(definition: "동사 · 포장하다", korean: nil)],
                                              source: "네이버 중국어사전", pinyin: "dǎbāo")),
            .sessionState(SessionStatePayload(isRecording: true, engine: .deepgram, inputSource: .watch, preset: "balanced", notice: "안내")),
            .sessionState(SessionStatePayload(isRecording: false, engine: .apple, inputSource: .phone, preset: "fast", translateMode: true)),
            .sessionState(SessionStatePayload(isRecording: false, engine: .deepgram, inputSource: .watch, preset: "balanced",
                                              translateMode: false, autoRecordOnOpen: true)),
            .transcript(TranscriptPayload(units: [.init(id: 3, text: "Hi there!", reason: "punctuation", continues: false)],
                                          interim: "what can", echoCaptureTime: 12.5)),
            .engineSet(EngineSetPayload(engine: .apple)),
            .ping(PingPayload(t: 1)),
            .pong(PingPayload(t: 2)),
            .translateRequest(TranslateRequestPayload(ids: [3, 4])),
            .translateMode(TranslateModePayload(on: true)),
            .lookupRequest(LookupRequestPayload(id: 1, selection: "chunk", sentence: "a big chunk of it")),
            .lookupResult(LookupResultPayload(id: 1, headword: "chunk", partOfSpeech: "noun",
                                              senses: [.init(definition: "a thick solid piece", korean: "덩어리")],
                                              source: "Oxford Learner's", saved: true)),
            .lookupSave(LookupSavePayload(id: 1)),
            .watchStatus(WatchStatusPayload(keeper: .workout, recentLog: ["00:41:02 녹음 시작"])),
            .watchStatus(WatchStatusPayload(keeper: .fallback, keeperDetail: "운동 권한 꺼짐", lateAudioSec: 12.3,
                                            droppedAudioSec: 0.5, recentLog: [])),
            .transcript(TranscriptPayload(units: [.init(id: 4, text: "Sure.", reason: "pause", continues: false, translation: "물론이죠.")],
                                          interim: "", echoCaptureTime: nil))
        ]
        for message in messages {
            XCTAssertEqual(WCMessage(dictionary: message.dictionary()), message, message.type)
        }
    }

    func testUnknownTypeIsIgnored() {
        XCTAssertNil(WCMessage(dictionary: ["v": 1, "type": "nope"]))
        XCTAssertNil(WCMessage(dictionary: ["v": 1]))
    }
}

final class MetricsTests: XCTestCase {
    func testPercentiles() {
        var stats = LatencyStats(capacity: 100)
        (1...100).forEach { stats.add(Double($0)) }
        XCTAssertEqual(stats.p50!, 51, accuracy: 1)
        XCTAssertEqual(stats.p95!, 95, accuracy: 1)
    }

    func testCapacityDropsOldest() {
        var stats = LatencyStats(capacity: 3)
        ([100, 1, 2, 3] as [Double]).forEach { stats.add($0) }
        XCTAssertEqual(stats.values, [1, 2, 3])
    }

    func testRMS() {
        XCTAssertEqual(AudioLevel.rmsDBFS(Array(repeating: 0, count: 100)), -120)
        XCTAssertEqual(AudioLevel.rmsDBFS(Array(repeating: Int16.max, count: 100)), 0, accuracy: 0.01)
        XCTAssertEqual(AudioLevel.rmsDBFS(Array(repeating: 3277, count: 100)), -20, accuracy: 0.1)
    }

    func testSegmentStatsAndCSV() {
        let w = { (t: String, s: Double) in TimedWord(text: t, start: s, end: s + 0.2) }
        let units = [
            CommittedUnit(index: 0, words: [w("Hi", 0), w("there!", 0.3)], reason: .punctuation, continues: false, speechEndToCommitMs: 300, config: .balanced),
            CommittedUnit(index: 1, words: [w("say", 1), w("\"hello\"", 1.3)], reason: .maxWords, continues: true, speechEndToCommitMs: 100, config: .balanced)
        ]
        let stats = SegmentStats(units: units)
        XCTAssertEqual(stats.unitCount, 2)
        XCTAssertEqual(stats.averageWords, 2)
        XCTAssertEqual(stats.reasonCounts[.maxWords], 1)
        XCTAssertEqual(stats.forcedSplitCount, 1)
        XCTAssertEqual(stats.commitP50Ms, 300, "강제 분할 단위는 확정 지연 통계에서 제외")

        let csv = SegmentLogCSV.make(units).split(separator: "\n")
        XCTAssertEqual(csv.count, 3)
        XCTAssertEqual(String(csv[0]), SegmentLogCSV.header)
        XCTAssertTrue(csv[2].hasSuffix("\"say \"\"hello\"\"\""))
        XCTAssertTrue(csv[2].contains(",maxWords,1,100,"))
    }

    func testCSVRoundTrip() {
        let w = { (t: String, s: Double) in TimedWord(text: t, start: s, end: s + 0.2) }
        let units = [
            CommittedUnit(index: 0, words: [w("Sure,", 1.0), w("\"for", 1.3), w("here\",", 1.6), w("ok.", 1.9)],
                          reason: .punctuation, continues: false, speechEndToCommitMs: 300, config: .balanced),
            CommittedUnit(index: 1, words: [w("and", 2.5), w("then", 2.8)],
                          reason: .clause, continues: true, speechEndToCommitMs: 120, config: .balanced)
        ]
        let rows = SegmentLogCSV.parse(SegmentLogCSV.make(units))
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].text, "Sure, \"for here\", ok.", "쉼표·큰따옴표가 들어간 문장도 그대로 복원")
        XCTAssertEqual(rows[0].start, 1.0, accuracy: 0.01)
        XCTAssertEqual(rows[0].end, 2.1, accuracy: 0.01)
        XCTAssertEqual(rows[0].reason, .punctuation)
        XCTAssertEqual(rows[1].reason, .clause)
        XCTAssertTrue(rows[1].continues)
        XCTAssertEqual(rows[1].words, 2)
    }

    func testCSVParseSkipsBrokenLines() {
        let csv = SegmentLogCSV.header + "\n" + "garbage line\n" + "1,2.00,3.00,1.00,2,pause,0,500,0.6,6.0,18,\"hello there\"\n"
        let rows = SegmentLogCSV.parse(csv)
        XCTAssertEqual(rows.map(\.text), ["hello there"])
    }

    func testPresetSummary() {
        XCTAssertEqual(SegmentPolicyConfig.balanced.summary, "쉼 2초 · 9초 · 26단어")
        XCTAssertEqual(SegmentPolicyConfig.preset(.custom, custom: .fast), .fast)
    }
}

final class LookupPayloadTests: XCTestCase {
    func testWatchCardKeepsTwoShortSenses() {
        let long = String(repeating: "a", count: 200)
        let entry = DictionaryEntry(headword: "go", partOfSpeech: "verb",
                                    senses: [DictionarySense(id: 0, definition: long, examples: ["x"], korean: "가다"),
                                             DictionarySense(id: 1, definition: "to leave", examples: []),
                                             DictionarySense(id: 2, definition: "third", examples: [])],
                                    source: .oxford)
        let card = LookupResultPayload.make(id: 7, entry: entry)
        XCTAssertEqual(card.senses.count, 2)
        XCTAssertEqual(card.senses[0].definition.count, 120)
        XCTAssertEqual(card.senses[0].korean, "가다")
        XCTAssertEqual(card.source, "Oxford Learner's")
        XCTAssertFalse(card.saved)
    }
}
