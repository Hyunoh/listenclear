import XCTest
@testable import ListenCore

/// 중국어 듣기 모드 (2026-10-29): 문장부호, 글자 수 기준 분할, 단어 나누기, 병음, 네이버 결과 해석
final class MandarinTests: XCTestCase {
    /// 토큰을 `start`부터 토큰당 `step`초 간격으로 배치한다.
    private func tokens(_ list: [String], from start: Double = 0, step: Double = 0.3) -> [TimedWord] {
        list.enumerated().map { i, w in
            let s = start + Double(i) * step
            return TimedWord(text: w, start: s, end: s + step * 0.9)
        }
    }

    func testChinesePunctuation() {
        XCTAssertTrue(TimedWord(text: "北京。", start: 0, end: 1).endsSentence)
        XCTAssertTrue(TimedWord(text: "吗？", start: 0, end: 1).endsSentence)
        XCTAssertTrue(TimedWord(text: "光临！", start: 0, end: 1).endsSentence)
        XCTAssertTrue(TimedWord(text: "你好，", start: 0, end: 1).endsWithComma)
        XCTAssertTrue(TimedWord(text: "苹果、", start: 0, end: 1).endsWithComma)
        XCTAssertFalse(TimedWord(text: "北京", start: 0, end: 1).endsSentence)
        // 영어는 그대로
        XCTAssertTrue(TimedWord(text: "today?", start: 0, end: 1).endsSentence)
        XCTAssertFalse(TimedWord(text: "today", start: 0, end: 1).endsWithComma)
    }

    func testLengthCountsCharacters() {
        let ws = tokens(["你好，", "欢迎", "光临！"])
        XCTAssertEqual(ListeningLanguage.mandarin.length(of: ws), 6)
        XCTAssertEqual(ListeningLanguage.english.length(of: ws), 3)
    }

    func testUnitTextJoinsWithoutSpaces() {
        let policy = SegmentPolicy(config: SegmentPolicyConfig(pauseSec: 0.6, maxSec: 30, maxWords: 40), language: .mandarin)
        let ws = tokens(["我们", "明天", "去", "北京。"])
        policy.appendFinal(ws)
        let end = ws.last!.end
        let units = policy.evaluate(now: end + 0.35, silentSince: end)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].reason, .punctuation)
        XCTAssertEqual(units[0].text, "我们明天去北京。")
        XCTAssertEqual(units[0].language, .mandarin)
    }

    func testEnglishUnitStillUsesSpaces() {
        let policy = SegmentPolicy(config: SegmentPolicyConfig(pauseSec: 0.6, maxSec: 30, maxWords: 40))
        let ws = tokens(["See", "you", "tomorrow."])
        policy.appendFinal(ws)
        let end = ws.last!.end
        let units = policy.evaluate(now: end + 0.35, silentSince: end)
        XCTAssertEqual(units.first?.text, "See you tomorrow.")
    }

    func testForcedSplitByCharacterCount() {
        // 최대 10자: 2자 토큰 6개(12자)를 쉬지 않고 말하면 강제 분할
        let policy = SegmentPolicy(config: SegmentPolicyConfig(pauseSec: 0.6, maxSec: 60, maxWords: 10, clauseMinWords: 0),
                                   language: .mandarin)
        let ws = tokens(["我们", "今天", "下午", "一起", "出去", "吃饭"])
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end + 0.6, silentSince: nil)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].reason, .maxWords)
        XCTAssertTrue(units[0].continues)
    }

    func testCharacterCountDoesNotSplitShortChineseUnit() {
        // 토큰은 6개지만 글자 수(8자)가 기준(10자)보다 적으면 나누지 않는다
        let policy = SegmentPolicy(config: SegmentPolicyConfig(pauseSec: 0.6, maxSec: 60, maxWords: 10, clauseMinWords: 0),
                                   language: .mandarin)
        let ws = tokens(["我", "想", "喝", "茶", "你们", "好吗"])
        policy.appendFinal(ws)
        XCTAssertTrue(policy.evaluate(now: ws.last!.end + 0.3, silentSince: nil).isEmpty)
    }

    func testMandarinConjunctionSplit() {
        let policy = SegmentPolicy(config: SegmentPolicyConfig(pauseSec: 0.6, maxSec: 60, maxWords: 12, clauseMinWords: 0),
                                   language: .mandarin)
        let ws = tokens(["我", "很", "想", "去", "看看", "但是", "今天", "太", "忙了"])
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end + 0.6, silentSince: nil)
        XCTAssertEqual(units.first?.text, "我很想去看看", "접속사(但是) 앞에서 나눈다")
    }

    func testMandarinPresets() {
        XCTAssertEqual(SegmentPolicyConfig.preset(.balanced, language: .mandarin), .mandarinBalanced)
        XCTAssertEqual(SegmentPolicyConfig.preset(.balanced, language: .english), .balanced)
        let custom = SegmentPolicyConfig(pauseSec: 1.5, maxSec: 8, maxWords: 20, clauseMinWords: 10)
        let zh = SegmentPolicyConfig.preset(.custom, custom: custom, language: .mandarin)
        XCTAssertEqual(zh.maxWords, 30)
        XCTAssertEqual(zh.clauseMinWords, 15)
        XCTAssertEqual(zh.pauseSec, 1.5)
        XCTAssertTrue(SegmentPolicyConfig.mandarinBalanced.summary(for: .mandarin).hasSuffix("자"))
    }

    func testEnglishTokensUnchanged() {
        XCTAssertEqual(TextTokens.split("Let me grab a wrench.", language: .english), ["Let", "me", "grab", "a", "wrench."])
        XCTAssertEqual(TextTokens.join(["grab", "a"], language: .english), "grab a")
    }

    func testMandarinTokens() {
        let text = "我们明天去北京。"
        let parts = TextTokens.split(text, language: .mandarin)
        XCTAssertEqual(parts.joined(), text, "조각을 이으면 원문과 같아야 한다")
        XCTAssertEqual(parts.first, "我们")
        XCTAssertEqual(parts.last?.hasSuffix("。"), true, "문장부호는 앞 단어에 붙는다")
        XCTAssertGreaterThanOrEqual(parts.count, 3)
        XCTAssertTrue(parts.allSatisfy { !"。，？！".contains($0.first!) }, "문장부호로 시작하는 조각이 없어야 한다")
        XCTAssertEqual(TextTokens.join(["欢迎", "光临！"], language: .mandarin), "欢迎光临！")
        XCTAssertEqual(TextTokens.split("", language: .mandarin), [])
    }

    func testMandarinQuery() {
        XCTAssertEqual(TextTokens.mandarinQuery("宫保鸡丁，再"), "宫保鸡丁再")
        XCTAssertEqual(TextTokens.mandarinQuery("“打包”？"), "打包")
    }

    func testPinyin() {
        XCTAssertTrue(Pinyin.of("我们").contains("wǒ"))
        XCTAssertTrue(Pinyin.of("打包。").contains("dǎ"))
        XCTAssertEqual(Pinyin.of("hello"), "")
    }

    func testNaverParsePrefersExactWordAndLimitsSenses() {
        let json = """
        {"items":[
          {"word":"打包机","pinyin":"dǎbāojī","means":[{"pos":"명사","text":"포장기"}]},
          {"word":"打包","pinyin":"dǎbāo","means":[
            {"pos":"동사","text":" (남은 음식을)  포장하다 "},
            {"pos":"동사","text":"(남은 음식을) 포장하다"},
            {"pos":"동사","text":"짐을 꾸리다"},
            {"pos":"명사","text":"포장"},
            {"pos":"명사","text":"꾸러미"}]}
        ]}
        """
        let entry = NaverZhParser.parse(json: json, query: "打包")
        XCTAssertEqual(entry?.headword, "打包")
        XCTAssertEqual(entry?.pinyin, "dǎbāo")
        XCTAssertEqual(entry?.source, .naver)
        XCTAssertEqual(entry?.senses.map(\.definition), ["(남은 음식을) 포장하다", "짐을 꾸리다", "포장"], "중복 제거, 최대 3개")
        XCTAssertEqual(entry?.senses.first?.partOfSpeech, "동사")
    }

    func testNaverParseEmptyOrBroken() {
        XCTAssertNil(NaverZhParser.parse(json: #"{"items":[]}"#, query: "打包"))
        XCTAssertNil(NaverZhParser.parse(json: #"{"items":[{"word":"打包","means":[]}]}"#, query: "打包"))
        XCTAssertNil(NaverZhParser.parse(json: "not json", query: "打包"))
    }

    func testNaverFallbackUsesDeepLAndPinyin() {
        let entry = NaverZhParser.fallback(query: "我们，", korean: "우리")
        XCTAssertEqual(entry.headword, "我们")
        XCTAssertEqual(entry.source, .deepl)
        XCTAssertEqual(entry.senses.first?.definition, "우리")
        XCTAssertTrue(entry.pinyin?.contains("wǒ") ?? false)
    }

    func testMandarinNote() {
        let entry = NaverZhParser.parse(json: #"{"items":[{"word":"打包","pinyin":"dǎbāo","means":[{"pos":"동사","text":"포장하다"},{"pos":"동사","text":"짐을 꾸리다"}]}]}"#,
                                        query: "打包")!
        let note = NoteItem.mandarin(entry, heardSentence: "可以打包吗？", sessionID: "s1")
        XCTAssertTrue(note.isMandarin)
        XCTAssertEqual(note.expression, "打包")
        XCTAssertEqual(note.definition, "포장하다 / 짐을 꾸리다")
        XCTAssertEqual(note.partOfSpeech, "동사")
        XCTAssertEqual(note.pinyin, "dǎbāo")
        XCTAssertTrue(note.source.isChinese)
        XCTAssertFalse(DictionarySource.oxford.isChinese)
    }

    func testNaverSearchURL() {
        let url = NaverZhParser.searchURL("打包").absoluteString
        XCTAssertTrue(url.hasPrefix("https://zh.dict.naver.com/#/search?query=%E6%89%93"))
    }

    func testDeepLSourceLanguage() throws {
        let body = DeepLAPI.RequestBody(text: ["你好"], context: nil, sourceLang: ListeningLanguage.mandarin.deeplSourceCode)
        XCTAssertEqual(body.source_lang, "ZH")
        XCTAssertEqual(DeepLAPI.RequestBody(text: ["hi"], context: nil).source_lang, "EN")
        let request = try DeepLAPI.makeRequest(key: "k:fx", texts: ["你好"], context: nil, sourceLang: "ZH")
        let sent = try JSONDecoder().decode(DeepLAPI.RequestBody.self, from: request.httpBody!)
        XCTAssertEqual(sent.source_lang, "ZH")
    }

    func testOldNotesDecodeAsEnglish() throws {
        let note = NoteItem(expression: "leak", partOfSpeech: "verb", definition: "to let liquid out", korean: "새다",
                            example: nil, heardSentence: "It leaks.", source: .oxford, sessionID: nil)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(note)) as! [String: Any]
        json.removeValue(forKey: "language")
        json.removeValue(forKey: "pinyin")
        let decoded = try JSONDecoder().decode(NoteItem.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.language)
        XCTAssertFalse(decoded.isMandarin)
    }
}
