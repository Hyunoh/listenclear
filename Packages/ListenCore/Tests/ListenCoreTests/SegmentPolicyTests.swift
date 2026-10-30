import XCTest
@testable import ListenCore

final class SegmentPolicyTests: XCTestCase {

    /// 규칙 검증용 고정 설정(0.6초/6초/18단어/쉼표 10단어). 프리셋 기본값을 조정해도 규칙 테스트는 그대로 유지한다.
    private let rules = SegmentPolicyConfig(pauseSec: 0.6, maxSec: 6, maxWords: 18, clauseMinWords: 10)

    /// 공백으로 나눈 단어를 `start`부터 단어당 `step`초 간격으로 배치한다.
    private func words(_ text: String, from start: Double = 0, step: Double = 0.3) -> [TimedWord] {
        text.split(separator: " ").enumerated().map { i, w in
            let s = start + Double(i) * step
            return TimedWord(text: String(w), start: s, end: s + step * 0.9)
        }
    }

    func testPauseCommitsUnit() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("hello there how are you")
        policy.appendFinal(ws)
        let end = ws.last!.end
        XCTAssertTrue(policy.evaluate(now: end + 0.3, silentSince: end).isEmpty, "0.3초 쉼으로는 확정하지 않는다")
        let units = policy.evaluate(now: end + 0.65, silentSince: end)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].reason, .pause)
        XCTAssertEqual(units[0].words.count, 5)
        XCTAssertFalse(units[0].continues)
        XCTAssertFalse(policy.hasOpenUnit)
    }

    func testNoCommitWhileSpeaking() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("hello there how are you")
        policy.appendFinal(ws)
        XCTAssertTrue(policy.evaluate(now: ws.last!.end + 2, silentSince: nil).isEmpty)
    }

    func testPunctuationWithShortPause() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("What can I get started for you today?")
        policy.appendFinal(ws)
        let end = ws.last!.end
        let units = policy.evaluate(now: end + 0.35, silentSince: end)
        XCTAssertEqual(units.map(\.reason), [.punctuation])
    }

    func testPunctuationWaitsForInterimWords() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("Any pastries with that?")
        policy.setInterim(ws)
        let end = ws.last!.end
        XCTAssertTrue(policy.evaluate(now: end + 0.35, silentSince: end).isEmpty, "엔진 확정을 잠시 기다린다")
        XCTAssertEqual(policy.evaluate(now: end + 0.75, silentSince: end).count, 1)
    }

    func testLongRunOnSplitsBeforeConjunction() {
        let policy = SegmentPolicy(config: rules)
        // 7단어 + ", but …" 12단어 = 19단어, 쉬지 않음
        let ws = words("We're out of whole milk right now, but we've got oat milk if you want to swap it out.")
        policy.appendFinal(Array(ws.prefix(18)))
        let units = policy.evaluate(now: ws[17].end + 0.05, silentSince: nil)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].reason, .maxWords)
        XCTAssertTrue(units[0].continues)
        XCTAssertEqual(units[0].text, "We're out of whole milk right now,")
        XCTAssertEqual(policy.openWords.first?.text, "but")
    }

    func testLongRunOnWithoutBoundaryCutsAtWordBoundary() {
        let policy = SegmentPolicy(config: rules)
        let ws = (0..<18).map { TimedWord(text: "word\($0)", start: Double($0) * 0.3, end: Double($0) * 0.3 + 0.27) }
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].words.count, 18)
        XCTAssertTrue(units[0].continues)
    }

    func testSplitCandidateTooEarlyIsIgnored() {
        let policy = SegmentPolicy(config: rules)
        var ws = (0..<18).map { TimedWord(text: "word\($0)", start: Double($0) * 0.3, end: Double($0) * 0.3 + 0.27) }
        ws[1].text = "word1,"   // 앞쪽 30% 이내의 쉼표는 분할 위치로 쓰지 않는다
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.first?.words.count, 18)
    }

    func testMaxDurationSplit() {
        let policy = SegmentPolicy(config: rules)
        // 느리게 말하는 8단어, 6초 초과
        let ws = words("I was thinking that maybe we could go later", step: 0.8)
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.first?.reason, .maxDuration)
        XCTAssertEqual(units.first?.text, "I was thinking", "접속사 that 앞에서 분할")
    }

    func testSingleWordMergesWithNextUnit() {
        let policy = SegmentPolicy(config: rules)
        let sure = words("Sure.")
        policy.appendFinal(sure)
        XCTAssertTrue(policy.evaluate(now: sure[0].end + 0.8, silentSince: sure[0].end).isEmpty, "1단어는 1.5초 전에는 확정하지 않는다")
        let rest = words("Would you like that for here or to go?", from: sure[0].end + 0.9)
        policy.appendFinal(rest)
        let end = rest.last!.end
        let units = policy.evaluate(now: end + 0.4, silentSince: end)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].words.count, 10)
        XCTAssertTrue(units[0].text.hasPrefix("Sure. Would"))
    }

    func testSingleWordCommitsAloneAfterLongPause() {
        let policy = SegmentPolicy(config: rules)
        let sure = words("Sure.")
        policy.appendFinal(sure)
        let units = policy.evaluate(now: sure[0].end + 1.6, silentSince: sure[0].end)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].text, "Sure.")
    }

    func testConfigChangeAppliesToNextUnit() {
        let policy = SegmentPolicy(config: rules)
        let first = words("hello there how are you")
        policy.appendFinal(first)
        policy.setConfig(.fast)
        XCTAssertEqual(policy.config, rules, "진행 중인 단위에는 기존 설정 유지")
        let end = first.last!.end
        let units = policy.evaluate(now: end + 0.7, silentSince: end)
        XCTAssertEqual(units.first?.config, rules)
        XCTAssertEqual(policy.config, .fast)
    }

    func testConfigChangeWithoutOpenUnitAppliesImmediately() {
        let policy = SegmentPolicy(config: rules)
        policy.setConfig(.complete)
        XCTAssertEqual(policy.config, .complete)
    }

    func testInterimReplacedByFinalHasNoDuplicates() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("we have oat milk")
        policy.setInterim(Array(ws.prefix(3)))
        policy.appendFinal(ws)
        XCTAssertEqual(policy.openWords.map(\.text), ["we", "have", "oat", "milk"])
    }

    func testWordsBeforeCommittedBoundaryAreDropped() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("hello there how are you")
        policy.appendFinal(ws)
        let end = ws.last!.end
        _ = policy.evaluate(now: end + 0.7, silentSince: end)
        policy.setInterim([ws[4]])   // 엔진이 이미 확정된 단어를 다시 보낸 경우
        XCTAssertTrue(policy.openWords.isEmpty)
    }

    func testFlushCommitsRemainingWords() {
        let policy = SegmentPolicy(config: rules)
        policy.setInterim(words("and then we"))
        let units = policy.flush(now: 5)
        XCTAssertEqual(units.map(\.reason), [.sessionEnd])
        XCTAssertEqual(units.first?.words.count, 3)
        XCTAssertFalse(policy.hasOpenUnit)
    }

    func testForcedSplitUsesOnlyAgedInterimWords() {
        let policy = SegmentPolicy(config: rules)
        let ws = (0..<18).map { TimedWord(text: "word\($0)", start: Double($0) * 0.3, end: Double($0) * 0.3 + 0.27) }
        policy.setInterim(ws)
        // now = 5.47 → 끝난 지 0.5초가 지난(end ≤ 4.97) interim 단어 16개만 확정 대상
        let units = policy.evaluate(now: ws.last!.end + 0.1, silentSince: nil)
        XCTAssertEqual(units.count, 1)
        XCTAssertEqual(units[0].words.count, 16)
        XCTAssertTrue(units[0].continues)
        XCTAssertEqual(policy.openWords.count, 2)
    }

    func testSplitAtSentenceEndHasNoContinuationMark() {
        let policy = SegmentPolicy(config: rules)
        // 쉼 없이 이어진 두 문장(18단어): 첫 문장 끝에서 나누고, 문장이 끝났으므로 "…"를 붙이지 않는다
        let ws = words("then giving your AI agent instructions to replicate those features. Pretty much everybody is talking about it and")
        XCTAssertEqual(ws.count, 18)
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.first?.text, "then giving your AI agent instructions to replicate those features.")
        XCTAssertEqual(units.first?.continues, false)
    }

    func testSentenceEndCommitsAsSoonAsNextSentenceStarts() {
        let policy = SegmentPolicy(config: rules)
        // 쉼 없이 이어 말함: 다음 문장 첫 단어가 확정되는 즉시 앞 문장을 확정
        let ws = words("Any pastries with that? The almond")
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.map(\.reason), [.punctuation])
        XCTAssertEqual(units.first?.text, "Any pastries with that?")
        XCTAssertEqual(units.first?.continues, false)
        XCTAssertEqual(policy.openWords.map(\.text), ["The", "almond"])
    }

    func testSentenceEndNotCommittedBeforeNextWordArrives() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("Any pastries with that?")
        policy.appendFinal(ws)
        XCTAssertTrue(policy.evaluate(now: ws.last!.end + 0.1, silentSince: nil).isEmpty)
    }

    func testSentenceEndInFreshInterimWaitsUntilAged() {
        let policy = SegmentPolicy(config: rules)
        // 빠르게 말함(단어당 0.1초): 엔진 미확정 단어는 끝난 지 0.5초가 지나야 문장 끝으로 쓴다
        let ws = words("Any pastries with that? The almond", step: 0.1)
        policy.setInterim(ws)
        let sentenceEnd = ws[3].end
        XCTAssertTrue(policy.evaluate(now: ws.last!.end, silentSince: nil).isEmpty, "막 나온 interim 단어는 바뀔 수 있다")
        let units = policy.evaluate(now: sentenceEnd + 0.55, silentSince: nil)
        XCTAssertEqual(units.first?.text, "Any pastries with that?")
        XCTAssertEqual(units.first?.reason, .punctuation)
    }

    func testOneWordSentenceMergesWithFollowingSentence() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("Cool. Thanks a lot. See")
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.map(\.text), ["Cool. Thanks a lot."])
    }

    func testLongClauseCommitsAtComma() {
        let policy = SegmentPolicy(config: rules)
        // 10단어 이상 이어진 뒤의 쉼표 → 문장이 이어지므로 "…" 표시
        let ws = words("If you download our app before the end of this month, you get")
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.map(\.reason), [.clause])
        XCTAssertEqual(units.first?.text, "If you download our app before the end of this month,")
        XCTAssertEqual(units.first?.continues, true)
    }

    func testShortClauseCommaDoesNotCommit() {
        let policy = SegmentPolicy(config: rules)
        let ws = words("We're out of whole milk right now, but we")
        policy.appendFinal(ws)
        XCTAssertTrue(policy.evaluate(now: ws.last!.end, silentSince: nil).isEmpty)
    }

    func testCommaPreferredOverLaterConjunction() {
        let policy = SegmentPolicy(config: rules)
        // 18단어: 8번째 단어 뒤 쉼표, 16번째 단어가 접속사 and
        let ws = words("We have a new loyalty program for regulars, you get a free drink after ten and you can")
        XCTAssertEqual(ws.count, 18)
        policy.appendFinal(ws)
        let units = policy.evaluate(now: ws.last!.end, silentSince: nil)
        XCTAssertEqual(units.first?.text, "We have a new loyalty program for regulars,")
    }

    func testUnitIndexesIncrease() {
        let policy = SegmentPolicy(config: rules)
        var t = 0.0
        var all: [CommittedUnit] = []
        for sentence in ["Hi there friend.", "How are you doing?"] {
            let ws = words(sentence, from: t)
            policy.appendFinal(ws)
            let end = ws.last!.end
            all += policy.evaluate(now: end + 0.4, silentSince: end)
            t = end + 1
        }
        XCTAssertEqual(all.map(\.index), [0, 1])
    }

    func testBalancedPresetKeepsMediumSentenceTogether() {
        // 균형 기본값: 쉼표 앞 11단어 + 이어지는 말 9단어 = 20단어를 쉬지 않고 말해도 아직 나누지 않는다
        let policy = SegmentPolicy(config: .balanced)
        let ws = words("If you download our app before the end of this month, you get a free drink on your next visit")
        XCTAssertEqual(ws.count, 20)
        policy.appendFinal(ws)
        XCTAssertTrue(policy.evaluate(now: ws.last!.end, silentSince: nil).isEmpty)
        let end = ws.last!.end
        XCTAssertTrue(policy.evaluate(now: end + 1.5, silentSince: end).isEmpty, "문장부호 없이 1.5초 쉰 것으로는 아직 확정하지 않는다")
        XCTAssertEqual(policy.evaluate(now: end + 2.05, silentSince: end).map(\.reason), [.pause])
    }

    func testBalancedPresetStillCommitsPunctuatedSentenceQuickly() {
        let policy = SegmentPolicy(config: .balanced)
        let ws = words("What can I get started for you today?")
        policy.appendFinal(ws)
        let end = ws.last!.end
        XCTAssertEqual(policy.evaluate(now: end + 0.35, silentSince: end).map(\.reason), [.punctuation])
    }
    // MARK: - 엔진 응답이 늦을 때 (2026-10-30 실측 CSV 재현)

    func testLateEngineWordsAreNotCutAsPause() {
        // 음량으로는 무음, 엔진은 마지막 단어 뒤 0.2초까지만 처리한 상태 → 2.5초가 지나도 ‘쉼’으로 자르지 않는다
        let policy = SegmentPolicy(config: .balanced)
        let first = words("you gotta just have a", from: 4.58)
        policy.setInterim(first)
        let end = first.last!.end
        XCTAssertTrue(policy.evaluate(now: end + 2.5, silentSince: end, engineHeardUntil: end + 0.2).isEmpty,
                      "엔진이 아직 듣지 못한 구간을 쉼으로 보지 않는다")
        // 늦게 도착한 다음 말이 같은 단위로 이어진다
        let rest = words("little bit of a banana when", from: end + 0.1)
        policy.setInterim(first + rest)
        let restEnd = rest.last!.end
        XCTAssertTrue(policy.evaluate(now: restEnd + 0.5, silentSince: restEnd, engineHeardUntil: restEnd + 0.3).isEmpty)
        // 엔진이 따라온 뒤 실제로 쉬면 한 번에 확정한다
        let units = policy.evaluate(now: restEnd + 2.5, silentSince: restEnd, engineHeardUntil: restEnd + 2.5)
        XCTAssertEqual(units.map(\.reason), [.pause])
        XCTAssertEqual(units.first?.words.count, 11)
    }

    func testPauseStillCommitsWhenEngineSendsNothing() {
        // 실제 무음에서 엔진이 결과를 보내지 않아도 최대 1.5초만 더 기다린다 (쉼 2초 → 3.5초 뒤 확정)
        let policy = SegmentPolicy(config: .balanced)
        let ws = words("this is a real pause")
        policy.appendFinal(ws)
        let end = ws.last!.end
        XCTAssertTrue(policy.evaluate(now: end + 3.4, silentSince: end, engineHeardUntil: end).isEmpty)
        XCTAssertEqual(policy.evaluate(now: end + 3.55, silentSince: end, engineHeardUntil: end).map(\.reason), [.pause])
    }

    func testPunctuationStaysQuickWhenEngineIsCaughtUp() {
        let policy = SegmentPolicy(config: .balanced)
        let ws = words("What can I get started for you today?")
        policy.appendFinal(ws)
        let end = ws.last!.end
        XCTAssertEqual(policy.evaluate(now: end + 0.35, silentSince: end, engineHeardUntil: end + 0.05).map(\.reason),
                       [.punctuation])
    }
}
