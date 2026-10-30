import Foundation

/// 인식 엔진이 돌려준 단어 하나 (세션 타임라인 기준 초).
public struct TimedWord: Equatable, Sendable {
    public var text: String
    public var start: Double
    public var end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text
        self.start = start
        self.end = end
    }

    private var trimmedTail: Substring {
        var s = Substring(text)
        while let last = s.last, "\"')]”’」』）》".contains(last) { s = s.dropLast() }
        return s
    }
    /// `. ? ! …` (중국어 `。？！`) 로 끝나는지
    public var endsSentence: Bool {
        guard let last = trimmedTail.last else { return false }
        return ".?!…。？！".contains(last)
    }
    /// `, ; :` (중국어 `，、；：`) 로 끝나는지
    public var endsWithComma: Bool {
        guard let last = trimmedTail.last else { return false }
        return ",;:，、；：".contains(last)
    }
    /// 소문자, 영문자와 아포스트로피만 남긴 형태
    public var normalized: String {
        String(text.lowercased().filter { $0.isLetter || $0 == "'" })
    }
}

public enum SegmentPreset: String, Codable, CaseIterable, Sendable {
    case fast, balanced, complete, custom
    public var label: String {
        switch self {
        case .fast: return "빠름"
        case .balanced: return "균형"
        case .complete: return "문장 완결성"
        case .custom: return "사용자 지정"
        }
    }
}

/// 발화 단위 확정 기준 (PRD F1-9, TRD 5.6). 모든 값은 테스트하면서 조정한다.
public struct SegmentPolicyConfig: Codable, Equatable, Sendable {
    /// 문장부호(. ? !) 없이 끝난 말은 이 시간 이상 쉬어야 확정한다.
    /// (문장부호로 끝난 말은 punctPauseSec만 쉬어도 확정한다)
    public var pauseSec: Double
    /// 쉬지 않고 이 시간에 도달하면 강제 분할
    public var maxSec: Double
    /// 쉬지 않고 이 단어 수에 도달하면 강제 분할
    public var maxWords: Int
    /// 문장부호로 끝난 뒤 이 시간 이상 쉬면 확정
    public var punctPauseSec: Double = 0.3
    /// 이보다 짧은 단위는 다음 단위와 합친다
    public var minWords: Int = 2
    /// 짧은 단위라도 이 시간 이상 쉬면 단독 확정
    public var soloPauseSec: Double = 1.5
    /// 쉼이 감지됐지만 엔진이 아직 단어를 확정하지 않았을 때 기다리는 최대 시간
    public var engineFinalWaitSec: Double = 0.4
    /// 엔진이 아직 확정하지 않은(interim) 단어라도 끝난 지 이 시간이 지났으면 바뀔 가능성이 낮다고 보고
    /// 문장 끝·쉼표·강제 분할 판단에 사용한다. 쉼 없이 말하면 엔진이 단어 확정을 몇 초씩 미루기 때문이다
    /// (2026-10-14 실측: 강제 분할 24개 중 11개가 이미 문장이 끝난 자리였음).
    public var interimAgeSec: Double = 0.5
    /// 강제 분할 위치가 단위 앞쪽 이 비율 이내이면 무시한다
    public var minSplitFraction: Double = 0.3
    /// 문장이 끝나고(. ? !) 다음 말이 이미 이어졌으면 쉼을 기다리지 않고 바로 확정한다
    /// (쉼 없이 말하는 사람에게서 확정이 늦어지는 문제 대응, Phase 0 실측)
    public var commitOnSentenceEnd: Bool = true
    /// 음량 기준 쉼 판정이 엔진이 처리한 오디오 위치보다 앞설 수 있는 최대 시간.
    /// 엔진 응답이 늦으면 다음 단어가 아직 도착하지 않았을 뿐인데 ‘쉼’으로 잘라 버린다
    /// (2026-10-30 실측: 엔진이 약 2초 늦을 때 41개 단위 중 22개가 이렇게 잘렸고, 잘린 뒤 다음 말은 1초 안에 이어졌음).
    public var maxEngineLeadSec: Double = 1.0
    /// 엔진이 결과를 보내지 않을 때(실제 무음 등) 음량 기준 쉼을 엔진 때문에 더 기다리는 최대 시간
    public var maxEngineWaitSec: Double = 1.5
    /// 이 단어 수 이상 이어진 뒤 쉼표가 나오고 다음 말이 이어졌으면 그 자리에서 확정한다 (0이면 사용 안 함)
    public var clauseMinWords: Int

    public init(pauseSec: Double, maxSec: Double, maxWords: Int, clauseMinWords: Int = 10) {
        self.pauseSec = pauseSec
        self.maxSec = maxSec
        self.maxWords = maxWords
        self.clauseMinWords = clauseMinWords
    }

    /// 2026-10-15 조정 ①: 문장이 너무 잘게 나뉜다는 의견 → 최대 길이·쉼표 기준을 늘렸다(6초/18단어/쉼표 10 → 9초/26단어/쉼표 16).
    /// 2026-10-15 조정 ②: 문장 중간의 짧은 쉼(0.6~0.8초)에서 잘려 번역이 조각나는 문제 → 문장부호 없이 끝난 말의 쉼 기준을
    ///   0.8초에서 2초로 늘렸다. 문장부호로 끝난 말은 여전히 0.3초 쉼(또는 다음 말 시작)으로 바로 확정한다.
    /// (화면에는 인식 중인 단어가 바로 흐린 글씨로 나오므로 체감 표시 속도에는 영향이 없다)
    public static let fast = SegmentPolicyConfig(pauseSec: 1.0, maxSec: 4, maxWords: 12, clauseMinWords: 6)
    public static let balanced = SegmentPolicyConfig(pauseSec: 2.0, maxSec: 9, maxWords: 26, clauseMinWords: 16)
    public static let complete = SegmentPolicyConfig(pauseSec: 2.5, maxSec: 12, maxWords: 36, clauseMinWords: 22)

    public static func preset(_ preset: SegmentPreset, custom: SegmentPolicyConfig? = nil) -> SegmentPolicyConfig {
        switch preset {
        case .fast: return .fast
        case .balanced: return .balanced
        case .complete: return .complete
        case .custom: return custom ?? .balanced
        }
    }

    /// 중국어 프리셋: 길이 기준이 글자 수다(영어 1단어 ≈ 중국어 1.5자로 잡음, 2026-10-29 시작값 — 실기기에서 조정).
    public static let mandarinFast = SegmentPolicyConfig(pauseSec: 1.0, maxSec: 4, maxWords: 18, clauseMinWords: 10)
    public static let mandarinBalanced = SegmentPolicyConfig(pauseSec: 2.0, maxSec: 9, maxWords: 40, clauseMinWords: 24)
    public static let mandarinComplete = SegmentPolicyConfig(pauseSec: 2.5, maxSec: 12, maxWords: 55, clauseMinWords: 32)

    /// 듣기 언어에 맞는 프리셋. 영어는 `preset(_:custom:)`과 같다.
    public static func preset(_ preset: SegmentPreset, custom: SegmentPolicyConfig? = nil,
                              language: ListeningLanguage) -> SegmentPolicyConfig {
        guard language == .mandarin else { return self.preset(preset, custom: custom) }
        switch preset {
        case .fast: return .mandarinFast
        case .balanced: return .mandarinBalanced
        case .complete: return .mandarinComplete
        case .custom:
            guard let custom else { return .mandarinBalanced }
            var config = custom
            config.maxWords = Int((Double(custom.maxWords) * 1.5).rounded())
            config.clauseMinWords = Int((Double(custom.clauseMinWords) * 1.5).rounded())
            return config
        }
    }

    public var summary: String {
        "쉼 \(Self.fmt(pauseSec))초 · \(Self.fmt(maxSec))초 · \(maxWords)단어"
    }

    public func summary(for language: ListeningLanguage) -> String {
        language == .mandarin ? "쉼 \(Self.fmt(pauseSec))초 · \(Self.fmt(maxSec))초 · \(maxWords)자" : summary
    }
    private static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}

public enum CommitReason: String, Codable, Sendable {
    case punctuation, clause, pause, maxDuration, maxWords, sessionEnd

    public var label: String {
        switch self {
        case .punctuation: return "문장 끝"
        case .clause: return "쉼표 (긴 문장)"
        case .pause: return "쉼"
        case .maxDuration: return "최대 시간 → 분할"
        case .maxWords: return "최대 단어 수 → 분할"
        case .sessionEnd: return "세션 종료"
        }
    }
    public var isForcedSplit: Bool { self == .maxDuration || self == .maxWords }
}

/// 확정된 발화 단위
public struct CommittedUnit: Equatable, Sendable, Identifiable {
    public var id: Int { index }
    public var index: Int
    public var words: [TimedWord]
    public var reason: CommitReason
    /// 강제 분할되어 말이 이어지는 경우 true → 화면에 "…" 표시
    public var continues: Bool
    /// 마지막 단어가 끝난 시점부터 확정까지 걸린 시간(ms)
    public var speechEndToCommitMs: Int
    public var config: SegmentPolicyConfig
    /// 듣기 언어 (중국어는 단어를 띄어쓰기 없이 잇는다)
    public var language: ListeningLanguage = .english

    public var text: String { words.map(\.text).joined(separator: language.separator) }
    public var start: Double { words.first?.start ?? 0 }
    public var end: Double { words.last?.end ?? 0 }
    public var duration: Double { end - start }
    /// 마지막 단어가 문장부호(. ? !)로 끝나는지
    public var endsSentence: Bool { words.last?.endsSentence ?? false }
}

/// 단어 스트림과 무음 신호로 발화 단위를 확정한다 (TRD 5.6).
///
/// - 엔진이 확정한 단어는 `appendFinal`, 아직 바뀔 수 있는 단어는 `setInterim`으로 넣는다.
/// - 오디오 청크가 들어올 때마다(약 100ms) `evaluate`를 호출한다.
///   `silentSince`는 무음이 시작된 타임라인 시각이고, 말소리가 있으면 nil이다.
/// - 설정 변경은 다음 단위부터 적용된다.
public final class SegmentPolicy {
    /// 영어 접속사 (언어별 목록은 `ListeningLanguage.splitConjunctions`)
    public static let splitConjunctions: Set<String> = ListeningLanguage.english.splitConjunctions

    public private(set) var config: SegmentPolicyConfig
    /// 듣기 언어. 길이 기준(영어 = 단어 수, 중국어 = 글자 수)과 단어 잇기에 쓴다.
    public let language: ListeningLanguage
    private var pendingConfig: SegmentPolicyConfig?
    private var stable: [TimedWord] = []
    private var interim: [TimedWord] = []
    private var committedUntil: Double = -.infinity
    private var nextIndex = 0
    private let overlapTolerance = 0.05

    public init(config: SegmentPolicyConfig = .balanced, language: ListeningLanguage = .english) {
        self.config = config
        self.language = language
    }

    /// 단위 길이 (영어는 단어 수 그대로라 기존 동작과 같다)
    private func length(_ words: ArraySlice<TimedWord>) -> Int { language.length(of: words) }

    /// 아직 확정되지 않은 단어 (화면의 흐린 글씨)
    public var openWords: [TimedWord] { stable + interim }
    public var hasOpenUnit: Bool { !stable.isEmpty || !interim.isEmpty }

    public func setConfig(_ newConfig: SegmentPolicyConfig) {
        if hasOpenUnit {
            pendingConfig = newConfig
        } else {
            config = newConfig
            pendingConfig = nil
        }
    }

    /// 엔진이 확정한 단어를 추가한다. 이미 확정한 구간과 겹치는 단어는 버린다.
    public func appendFinal(_ words: [TimedWord]) {
        let lastStableEnd = stable.last?.end ?? committedUntil
        let fresh = words.filter {
            $0.start >= committedUntil - overlapTolerance && $0.start >= lastStableEnd - overlapTolerance
        }
        stable.append(contentsOf: fresh)
        let boundary = stable.last?.end ?? committedUntil
        interim.removeAll { $0.start < boundary - overlapTolerance }
    }

    /// 엔진의 현재 가설(아직 바뀔 수 있는 단어)로 교체한다.
    public func setInterim(_ words: [TimedWord]) {
        let boundary = max(committedUntil, stable.last?.end ?? -.infinity)
        interim = words.filter { $0.start >= boundary - overlapTolerance }
    }

    /// - engineHeardUntil: 엔진이 처리를 마친 오디오 위치. 주면 음량 기준 쉼이 엔진보다 너무 앞서지 않게 한다
    ///   (`maxEngineLeadSec`, 최대 `maxEngineWaitSec`까지 기다림). nil이면 `now` 그대로 쓴다.
    public func evaluate(now: Double, silentSince: Double?, engineHeardUntil: Double? = nil) -> [CommittedUnit] {
        var committed: [CommittedUnit] = []
        while let unit = evaluateOnce(now: now, silentSince: silentSince, engineHeardUntil: engineHeardUntil) {
            committed.append(unit)
        }
        return committed
    }

    /// 세션 종료: 남은 단어를 모두 확정한다.
    public func flush(now: Double) -> [CommittedUnit] {
        let all = openWords
        guard let last = all.last else { return [] }
        return [commit(count: all.count, reason: .sessionEnd, continues: false, now: now, speechEnd: last.end)]
    }

    // MARK: - 판정

    private func evaluateOnce(now: Double, silentSince: Double?, engineHeardUntil: Double?) -> CommittedUnit? {
        let all = openWords
        guard let first = all.first, let last = all.last else { return nil }
        let c = config

        // 쉼을 재는 시계: 엔진이 들은 위치보다 최대 maxEngineLeadSec까지만 앞서고, 엔진을 maxEngineWaitSec 넘게 기다리지는 않는다
        let pauseClock = engineHeardUntil.map { max(min(now, $0 + c.maxEngineLeadSec), now - c.maxEngineWaitSec) } ?? now
        let gap: Double = silentSince.map { max(0, pauseClock - max($0, last.end)) } ?? 0
        let longEnough = length(all[...]) >= c.minWords || gap >= c.soloPauseSec

        // ① 문장부호 + 짧은 쉼
        if last.endsSentence, gap >= c.punctPauseSec, longEnough,
           interim.isEmpty || gap >= c.punctPauseSec + c.engineFinalWaitSec {
            return commit(count: all.count, reason: .punctuation, continues: false, now: now, speechEnd: last.end)
        }
        // ② 쉼
        if gap >= c.pauseSec, longEnough,
           interim.isEmpty || gap >= c.pauseSec + c.engineFinalWaitSec {
            return commit(count: all.count, reason: .pause, continues: false, now: now, speechEnd: last.end)
        }
        // ③ 문장 끝·긴 절의 쉼표: 엔진이 확정한 단어 뒤로 다음 말이 이미 이어졌으면 바로 확정
        if let boundary = earlyBoundary(all: all, now: now) {
            let (n, reason) = boundary
            return commit(count: n, reason: reason, continues: reason == .clause,
                          now: now, speechEnd: all[n - 1].end)
        }
        // ④ 최대 길이 강제 분할
        let overWords = length(all[...]) >= c.maxWords
        let overTime = last.end - first.start >= c.maxSec
        guard overWords || overTime else { return nil }
        let agedInterim = interim.prefix { $0.end <= now - c.interimAgeSec }
        let committableCount = stable.count + agedInterim.count
        guard length(all.prefix(committableCount)) >= c.minWords else { return nil }
        let n = splitCount(all: all, committableCount: committableCount)
        // 문장이 끝난 자리에서 나눴으면 이어짐 표시("…")를 붙이지 않는다
        return commit(count: n, reason: overWords ? .maxWords : .maxDuration,
                      continues: !all[n - 1].endsSentence, now: now, speechEnd: all[n - 1].end)
    }

    /// 엔진이 확정한 단어(+ 충분히 지난 interim 단어) 중 가장 앞쪽의 "문장 끝" 또는 "긴 절의 쉼표"로, 뒤에 다음 단어가 이어진 위치.
    /// 반환값: (앞 단위에 넣을 단어 수, 확정 이유)
    func earlyBoundary(all: [TimedWord], now: Double) -> (Int, CommitReason)? {
        let c = config
        let agedInterim = interim.prefix { $0.end <= now - c.interimAgeSec }.count
        var soFar = 0   // 앞에서부터 이 단어까지의 길이 (영어 = 단어 수, 중국어 = 글자 수)
        for i in 0..<(stable.count + agedInterim) where i + 1 < all.count {
            let count = i + 1
            soFar += language.length(of: [all[i]])
            if c.commitOnSentenceEnd, all[i].endsSentence, soFar >= c.minWords {
                return (count, .punctuation)
            }
            if c.clauseMinWords > 0, all[i].endsWithComma, soFar >= c.clauseMinWords {
                return (count, .clause)
            }
        }
        return nil
    }

    /// 강제 분할 시 앞쪽 단위에 넣을 단어 수.
    /// 1순위: 가장 뒤쪽의 문장부호·쉼표 뒤, 2순위: 가장 뒤쪽의 접속사 앞, 없으면 확정 가능한 단어 전체.
    func splitCount(all: [TimedWord], committableCount: Int) -> Int {
        let minK = max(config.minWords, Int((Double(committableCount) * config.minSplitFraction).rounded(.up)))
        let maxK = min(committableCount, all.count - 1)
        guard maxK >= minK else { return committableCount }
        let range = stride(from: maxK, through: minK, by: -1)
        if let k = range.first(where: { all[$0 - 1].endsWithComma || all[$0 - 1].endsSentence }) {
            return k
        }
        if let k = range.first(where: { language.splitConjunctions.contains(all[$0].normalized) }) {
            return k
        }
        return committableCount
    }

    private func commit(count n: Int, reason: CommitReason, continues: Bool, now: Double, speechEnd: Double) -> CommittedUnit {
        let words = Array(openWords.prefix(n))
        let fromStable = min(n, stable.count)
        stable.removeFirst(fromStable)
        interim.removeFirst(n - fromStable)
        committedUntil = words.last?.end ?? committedUntil

        let unit = CommittedUnit(
            index: nextIndex,
            words: words,
            reason: reason,
            continues: continues,
            speechEndToCommitMs: max(0, Int(((now - speechEnd) * 1000).rounded())),
            config: config,
            language: language
        )
        nextIndex += 1
        if let pendingConfig {
            config = pendingConfig
            self.pendingConfig = nil
        }
        return unit
    }
}
