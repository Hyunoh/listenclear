import XCTest
@testable import ListenCore

final class DictionaryTests: XCTestCase {
    /// Oxford Learner's 표제어 페이지 구조를 줄인 예시
    private let goPage = """
    <html><body><div id="entryContent"><div class="entry" id="go_1">
    <div class="top-container"><div class="top-g"><div class="webtop">
      <h1 class="headword" htag="h1" hclass="headword">go</h1> <span class="pos" hclass="pos">verb</span>
      <span class="phonetics"><div class="phons_br" geo="br"><div class="sound audio_play_button"></div><span class="phon">/ɡəʊ/</span></div>
      <div class="phons_n_am" geo="n_am"><span class="phon">/ɡoʊ/</span></div></span>
    </div></div></div>
    <ol class="senses_multiple">
      <li class="sense" sensenum="1" id="go_sng_1"><span class="sensetop"><span class="def" hclass="def">to move or travel from one place to another</span></span>
        <ul class="examples"><li><span class="x">She went into her room.</span></li><li><span class="x">I&#8217;ll go by car.</span></li><li><span class="x">Third example.</span></li></ul></li>
      <li class="sense" sensenum="2"><span class="def">to leave one place in order to reach <span class="ndv">another</span></span>
        <ul class="examples"><li><span class="x">It&apos;s time to <span class="cl">go</span>.</span></li></ul></li>
    </ol>
    <div class="idioms"><span class="idm-g"><div class="top-container"><span class="idm">go all out</span></div>
      <ol class="sense_single"><li class="sense"><span class="def">to make the greatest possible effort</span>
      <ul class="examples"><li><span class="x">She went all out to win.</span></li></ul></li></ol></span>
    <span class="idm-g"><span class="idm">go for it</span><ol><li class="sense"><span class="def">to try hard to get something</span></li></ol></span>
    </div></div></div></body></html>
    """

    private let pageURL = URL(string: "https://www.oxfordlearnersdictionaries.com/definition/english/go_1")!

    func testParseMainEntry() throws {
        let entry = try XCTUnwrap(OxfordParser.parse(html: goPage, query: "went", pageURL: pageURL))
        XCTAssertEqual(entry.headword, "go")
        XCTAssertEqual(entry.partOfSpeech, "verb")
        XCTAssertEqual(entry.phoneticBritish, "/ɡəʊ/")
        XCTAssertEqual(entry.phoneticAmerican, "/ɡoʊ/")
        XCTAssertEqual(entry.senses.count, 2, "숙어 안의 뜻은 본문 뜻에 섞지 않는다")
        XCTAssertEqual(entry.senses[0].definition, "to move or travel from one place to another")
        XCTAssertEqual(entry.senses[0].examples, ["She went into her room.", "I’ll go by car."])
        XCTAssertEqual(entry.senses[1].definition, "to leave one place in order to reach another")
        XCTAssertEqual(entry.senses[1].examples, ["It's time to go."])
        XCTAssertEqual(entry.source, .oxford)
    }

    func testParseIdiomForPhraseQuery() throws {
        let entry = try XCTUnwrap(OxfordParser.parse(html: goPage, query: "go all out", pageURL: pageURL))
        XCTAssertEqual(entry.headword, "go all out")
        XCTAssertEqual(entry.partOfSpeech, "idiom")
        XCTAssertEqual(entry.senses.first?.definition, "to make the greatest possible effort")
        XCTAssertEqual(entry.senses.first?.examples, ["She went all out to win."])
    }

    func testUnmatchedPhraseReturnsNil() {
        XCTAssertNil(OxfordParser.parse(html: goPage, query: "go big chunk", pageURL: pageURL))
    }

    func testNonEntryPageReturnsNil() {
        XCTAssertNil(OxfordParser.parse(html: "<html><body>Did you mean</body></html>", query: "xyzzy", pageURL: nil))
        XCTAssertFalse(OxfordParser.isDefinitionPage(URL(string: "https://www.oxfordlearnersdictionaries.com/spellcheck/english/?q=xyzzy")!))
        XCTAssertTrue(OxfordParser.isDefinitionPage(pageURL))
    }

    func testPlainTextDecodesEntities() {
        XCTAssertEqual(HTMLText.plain("a&nbsp;<b>b</b> &amp; c&#x2019;s  \n d"), "a b & c’s d")
    }

    func testNormalizeSelection() {
        XCTAssertEqual(LookupText.normalize("“Difference.”"), "difference")
        XCTAssertEqual(LookupText.normalize("Look forward, to"), "look forward to")
        XCTAssertEqual(LookupText.normalize("I'm"), "i'm")
        XCTAssertEqual(LookupText.normalize("I"), "I")
        XCTAssertEqual(LookupText.phraseKey("look forward to something"), "look forward to")
        XCTAssertEqual(LookupText.oxfordSearchURL("look forward to").absoluteString,
                       "https://www.oxfordlearnersdictionaries.com/search/english/?q=look%20forward%20to")
    }

    func testClaudeRequestShape() throws {
        let request = try ClaudeAPI.makeRequest(key: "k", model: .opus, expression: "chunk", sentence: "Explains a big chunk of the difference.")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual(body["fallbacks"] as? String, "default")
        XCTAssertNil(body["thinking"])
        let output = try XCTUnwrap(body["output_config"] as? [String: Any])
        XCTAssertEqual((output["format"] as? [String: Any])?["type"] as? String, "json_schema")

        let haiku = try ClaudeAPI.makeRequest(key: "k", model: .haiku, expression: "chunk", sentence: "s")
        XCTAssertNil(haiku.value(forHTTPHeaderField: "anthropic-beta"))
    }

    func testClaudeResponseParsing() throws {
        let json = #"{"headword":"chunk","partOfSpeech":"noun","definition":"a large part of something","koreanMeaning":"상당 부분","meaningInContext":"차이의 큰 부분을 설명한다는 뜻입니다.","example":"A big chunk of my salary goes on rent."}"#
        let escaped = String(data: try JSONEncoder().encode(json), encoding: .utf8)!
        let data = Data(#"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":\#(escaped)}],"stop_reason":"end_turn"}"#.utf8)
        let explanation = try ClaudeAPI.parse(status: 200, data: data)
        XCTAssertEqual(explanation.koreanMeaning, "상당 부분")
        XCTAssertEqual(explanation.entry.source, .ai)
        XCTAssertEqual(explanation.entry.senses.first?.korean, "상당 부분")

        let refusal = Data(#"{"content":[],"stop_reason":"refusal"}"#.utf8)
        XCTAssertThrowsError(try ClaudeAPI.parse(status: 200, data: refusal)) { XCTAssertEqual($0 as? ClaudeAPI.APIError, .refusal) }
        XCTAssertThrowsError(try ClaudeAPI.parse(status: 401, data: Data())) {
            XCTAssertEqual($0 as? ClaudeAPI.APIError, .http(status: 401, message: nil))
        }
    }

    func testNotesGroupedByDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        func note(_ hoursAgo: Double, _ word: String) -> NoteItem {
            NoteItem(savedAt: base.addingTimeInterval(-hoursAgo * 3600), expression: word, partOfSpeech: nil, definition: "",
                     korean: nil, example: nil, heardSentence: "", source: .oxford, sessionID: nil)
        }
        let days = NoteBook.groupedByDay([note(30, "a"), note(1, "b"), note(2, "c"), note(50, "d")], calendar: calendar)
        XCTAssertEqual(days.count, 3)
        XCTAssertEqual(days[0].items.map(\.expression), ["b", "c"], "최근 날짜·최근 저장 순")
        XCTAssertTrue(days[0].day > days[1].day)
    }
}
