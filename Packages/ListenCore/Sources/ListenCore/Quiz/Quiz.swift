import Foundation

/// 동의어·반의어 문제 재료 (노트 저장 시 AI가 만들어 함께 저장, PRD F3-2)
public struct QuizMaterial: Codable, Equatable, Sendable {
    public var synonyms: [String]
    public var antonyms: [String]
    /// 동의어 문제의 오답 보기 (뜻이 다른 단어)
    public var synonymDistractors: [String]
    /// 반의어 문제의 오답 보기
    public var antonymDistractors: [String]

    public init(synonyms: [String], antonyms: [String], synonymDistractors: [String], antonymDistractors: [String]) {
        self.synonyms = synonyms
        self.antonyms = antonyms
        self.synonymDistractors = synonymDistractors
        self.antonymDistractors = antonymDistractors
    }
}

public enum QuizKind: String, Codable, Sendable {
    case meaning, synonym, antonym
    public var label: String {
        switch self {
        case .meaning: return "뜻"
        case .synonym: return "동의어"
        case .antonym: return "반의어"
        }
    }
}

/// 4지선다 문제 하나
public struct QuizQuestion: Equatable, Sendable, Identifiable {
    public var id: Int
    public var noteID: UUID
    public var kind: QuizKind
    /// 묻는 표현
    public var expression: String
    /// 들었던 문장 (뜻 문제의 힌트)
    public var context: String
    public var choices: [String]
    public var answerIndex: Int
    public var answer: String { choices[answerIndex] }

    public var instruction: String {
        switch kind {
        case .meaning: return "뜻으로 알맞은 것은?"
        case .synonym: return "비슷한 뜻(동의어)은?"
        case .antonym: return "반대 뜻(반의어)은?"
        }
    }
}

/// 노트 → 퀴즈 세트·문제 (PRD F3-2)
/// - 저장 순서대로 20개씩 세트를 만든다 (마지막 세트는 남은 개수만큼).
/// - 문제 유형은 뜻·동의어·반의어를 섞는다. 재료가 없는 유형은 건너뛴다(재료가 없으면 뜻 문제만).
/// - 오답 보기는 다른 노트의 뜻에서 고르고, 모자라면 내장 기본 보기에서 채운다.
public enum QuizBuilder {
    public static let setSize = 20

    public struct QuizSet: Equatable, Sendable, Identifiable {
        public var id: Int { number }
        /// 1부터
        public var number: Int
        public var items: [NoteItem]
        /// 전체 노트 중 몇 번째부터 몇 번째까지 (1부터)
        public var range: ClosedRange<Int>
    }

    public static func sets(_ notes: [NoteItem], size: Int = setSize) -> [QuizSet] {
        let ordered = notes.sorted { $0.savedAt < $1.savedAt }
        return stride(from: 0, to: ordered.count, by: size).enumerated().map { number, start in
            let end = min(start + size, ordered.count)
            return QuizSet(number: number + 1, items: Array(ordered[start..<end]), range: (start + 1)...end)
        }
    }

    /// 뜻 문제의 정답: 한국어 뜻이 있으면 한국어, 없으면 영영 뜻
    public static func meaning(of note: NoteItem) -> String {
        if let korean = note.korean?.trimmingCharacters(in: .whitespacesAndNewlines), !korean.isEmpty { return korean }
        return note.definition
    }

    public static func questions<R: RandomNumberGenerator>(for items: [NoteItem], allNotes: [NoteItem],
                                                         using rng: inout R) -> [QuizQuestion] {
        var questions: [QuizQuestion] = []
        for note in items.shuffled(using: &rng) {
            var kinds: [QuizKind] = [.meaning]
            if let m = note.quiz {
                if !m.synonyms.isEmpty && Set(m.synonymDistractors).count >= 3 { kinds.append(.synonym) }
                if !m.antonyms.isEmpty && Set(m.antonymDistractors).count >= 3 { kinds.append(.antonym) }
            }
            let kind = kinds.randomElement(using: &rng)!
            let answer: String
            var pool: [String]
            switch kind {
            case .meaning:
                answer = meaning(of: note)
                let usesKorean = note.korean?.isEmpty == false
                let others = allNotes.filter { $0.id != note.id && $0.expression.lowercased() != note.expression.lowercased() }
                // 정답이 한국어면 한국어 뜻만, 영어면 영영 뜻만 보기로 쓴다 (보기 언어를 섞지 않음)
                pool = others.compactMap { other in
                    usesKorean ? (other.korean?.isEmpty == false ? other.korean : nil) : other.definition
                }
                pool += usesKorean ? fallbackKorean : fallbackEnglish
            case .synonym:
                answer = note.quiz!.synonyms.randomElement(using: &rng)!
                pool = note.quiz!.synonymDistractors
            case .antonym:
                answer = note.quiz!.antonyms.randomElement(using: &rng)!
                pool = note.quiz!.antonymDistractors
            }
            let distractors = pickDistractors(from: pool, excluding: answer, count: 3, using: &rng)
            var choices = distractors + [answer]
            choices.shuffle(using: &rng)
            questions.append(QuizQuestion(id: questions.count, noteID: note.id, kind: kind, expression: note.expression,
                                          context: note.heardSentence, choices: choices,
                                          answerIndex: choices.firstIndex(of: answer)!))
        }
        return questions
    }

    /// 정답과 겹치지 않는 서로 다른 보기 (앞쪽 = 다른 노트의 뜻을 우선, 같은 비중이면 무작위)
    static func pickDistractors<R: RandomNumberGenerator>(from pool: [String], excluding answer: String,
                                                          count: Int, using rng: inout R) -> [String] {
        let key = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var seen: Set<String> = [key(answer)]
        var unique: [String] = []
        for item in pool where !key(item).isEmpty && seen.insert(key(item)).inserted { unique.append(item) }
        // 다른 노트의 뜻을 먼저 쓰고, 모자랄 때만 기본 보기를 쓴다
        let fromNotes = unique.filter { !fallbackKorean.contains($0) && !fallbackEnglish.contains($0) }.shuffled(using: &rng)
        let fallback = unique.filter { fallbackKorean.contains($0) || fallbackEnglish.contains($0) }.shuffled(using: &rng)
        return Array((fromNotes + fallback).prefix(count))
    }

    /// 노트가 적을 때 쓰는 기본 오답 보기
    static let fallbackKorean = [
        "포기하다", "설명하다", "미루다", "확인하다", "줄이다", "견디다", "제안하다", "주장하다", "피하다", "늘리다",
        "기대하다", "참다", "준비하다", "바꾸다", "빌리다", "알아차리다", "드러내다", "놓치다", "고집하다", "망설이다",
        "중요한", "흔한", "어색한", "놀라운", "편리한", "애매한", "솔직한", "엄격한", "느긋한", "꾸준한"
    ]
    static let fallbackEnglish = [
        "to stop trying to do something", "to make something clear by describing it", "to delay something until later",
        "to make sure that something is true", "to make something smaller", "to deal with something unpleasant",
        "to suggest an idea or plan", "very important or necessary", "happening often", "not comfortable or relaxed",
        "surprising and impressive", "easy to use or suitable", "not clear in meaning", "honest and direct"
    ]
}

/// 무작위 순서를 재현할 수 있는 난수 생성기 (테스트·같은 세트 다시 풀기용)
public struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
