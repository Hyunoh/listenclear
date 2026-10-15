import Foundation

/// 동의어·반의어 문제 재료 (노트 저장 시 Thesaurus.com에서 가져와 함께 저장, PRD F3-2)
public struct QuizMaterial: Codable, Equatable, Sendable {
    public var synonyms: [String]
    public var antonyms: [String]
    /// 동의어 문제의 추가 오답 보기 (없으면 퀴즈를 낼 때 반의어·다른 노트·기본 단어에서 고른다)
    public var synonymDistractors: [String]
    /// 반의어 문제의 추가 오답 보기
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
    /// 보기마다의 한국어 힌트 (뜻 문제: 영영 뜻의 한국어 번역, 없으면 nil)
    public var hints: [String?]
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
/// - 문제 유형은 뜻·동의어·반의어를 섞는다. 재료(Thesaurus.com)가 없는 유형은 건너뛴다.
/// - 동의어 문제의 오답은 그 단어의 반의어 → 다른 노트의 동의어·반의어 → 기본 단어 순으로 고르고,
///   그 단어의 동의어는 오답에서 뺀다(반의어 문제는 반대로).
/// - 뜻 문제의 보기는 Oxford 영영 뜻이고, 보기마다 한국어 뜻을 힌트로 붙인다(화면에서 눌러야 보임).
/// - 오답 보기는 다른 노트의 영영 뜻에서 고르고, 모자라면 내장 기본 보기에서 채운다.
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

    /// 보기 하나 (글 + 한국어 힌트)
    struct Choice: Equatable {
        var text: String
        var hint: String?
    }

    public static func questions<R: RandomNumberGenerator>(for items: [NoteItem], allNotes: [NoteItem],
                                                         using rng: inout R) -> [QuizQuestion] {
        var questions: [QuizQuestion] = []
        for note in items.shuffled(using: &rng) {
            var kinds: [QuizKind] = [.meaning]
            if let m = note.quiz {
                if !m.synonyms.isEmpty { kinds.append(.synonym) }
                if !m.antonyms.isEmpty { kinds.append(.antonym) }
            }
            let kind = kinds.randomElement(using: &rng)!
            let answer: Choice
            var fromNotes: [Choice] = []
            var fallback: [Choice] = []
            var excluded: Set<String> = []
            switch kind {
            case .meaning:
                answer = Choice(text: note.definition, hint: note.korean)
                fromNotes = allNotes
                    .filter { $0.id != note.id && $0.expression.lowercased() != note.expression.lowercased() }
                    .map { Choice(text: $0.definition, hint: $0.korean) }
                    .shuffled(using: &rng)
                fallback = fallbackMeanings.map { Choice(text: $0.english, hint: $0.korean) }
            case .synonym, .antonym:
                let m = note.quiz!
                let same = kind == .synonym ? m.synonyms : m.antonyms
                let opposite = kind == .synonym ? m.antonyms : m.synonyms
                let extra = kind == .synonym ? m.synonymDistractors : m.antonymDistractors
                answer = Choice(text: same.randomElement(using: &rng)!, hint: nil)
                excluded = Set(same.map { $0.lowercased() } + [note.expression.lowercased()])
                // 그 단어의 반대쪽 목록을 먼저 오답으로 쓴다 (헷갈리기 쉬워 학습에 좋다)
                let others = allNotes.filter { $0.id != note.id }.flatMap { ($0.quiz?.synonyms ?? []) + ($0.quiz?.antonyms ?? []) }
                fromNotes = (extra + opposite.shuffled(using: &rng).prefix(2) + others).map { Choice(text: $0, hint: nil) }
                fallback = fallbackWords.map { Choice(text: $0, hint: nil) }
            }
            var choices = pickDistractors(preferred: fromNotes, fallback: fallback, excluding: answer.text,
                                          also: excluded, count: 3, using: &rng) + [answer]
            choices.shuffle(using: &rng)
            questions.append(QuizQuestion(id: questions.count, noteID: note.id, kind: kind, expression: note.expression,
                                          context: note.heardSentence, choices: choices.map(\.text),
                                          hints: choices.map(\.hint),
                                          answerIndex: choices.firstIndex(of: answer)!))
        }
        return questions
    }

    /// 정답과 겹치지 않는 서로 다른 보기. 다른 노트의 뜻을 먼저 쓰고, 모자랄 때만 기본 보기를 쓴다.
    static func pickDistractors<R: RandomNumberGenerator>(preferred: [Choice], fallback: [Choice], excluding answer: String,
                                                          also excluded: Set<String> = [], count: Int,
                                                          using rng: inout R) -> [Choice] {
        let key = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var seen: Set<String> = excluded.union([key(answer)])
        var picked: [Choice] = []
        // preferred는 앞쪽(그 단어의 반대쪽 목록)을 우선하도록 앞 2개는 순서를 지키고 나머지만 섞는다
        let ordered = Array(preferred.prefix(2)) + preferred.dropFirst(2).shuffled(using: &rng)
        for choice in ordered + fallback.shuffled(using: &rng) where picked.count < count {
            let k = key(choice.text)
            guard !k.isEmpty, seen.insert(k).inserted else { continue }
            picked.append(choice)
        }
        return picked
    }

    /// 노트가 적을 때 쓰는 기본 오답 보기 (영영 뜻 + 한국어 힌트)
    static let fallbackMeanings: [(english: String, korean: String)] = [
        ("to stop trying to do something", "포기하다"),
        ("to make something clear by describing it", "설명하다"),
        ("to delay something until a later time", "미루다"),
        ("to make sure that something is true or correct", "확인하다"),
        ("to make something smaller or less", "줄이다"),
        ("to deal with something unpleasant without complaining", "견디다"),
        ("to put forward an idea or plan for others to consider", "제안하다"),
        ("to keep away from somebody or something", "피하다"),
        ("to become or make something larger", "늘리다"),
        ("to think that something will happen", "예상하다"),
        ("to get something ready for use", "준비하다"),
        ("to become aware of something", "알아차리다"),
        ("to fail to catch or notice something", "놓치다"),
        ("to be slow to act because you are not sure", "망설이다"),
        ("of great value or importance", "중요한"),
        ("happening or found often", "흔한"),
        ("making you feel uncomfortable or embarrassed", "어색한"),
        ("useful, easy or quick to do", "편리한"),
        ("not clearly stated or defined", "애매한"),
        ("telling the truth in a direct way", "솔직한")
    ]
}

extension QuizBuilder {
    /// 동의어·반의어 문제에서 오답이 모자랄 때 쓰는 기본 단어 (서로 뜻이 겹치지 않게 고름)
    static let fallbackWords = [
        "quickly", "ancient", "fragile", "generous", "noisy", "remote", "bitter", "curious", "humble", "rigid",
        "vivid", "absent", "eager", "hollow", "loyal", "narrow", "polite", "rare", "steady", "tiny",
        "borrow", "collapse", "decorate", "explore", "freeze", "gather", "hesitate", "invent", "measure", "pretend"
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
