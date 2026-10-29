import Foundation

/// 사전 결과 출처 (PRD F3: 출처를 구분해 표시)
public enum DictionarySource: String, Codable, Sendable {
    case oxford, ai
    /// 중국어: 네이버 중국어사전 / 사전에 없어 DeepL 번역으로 대신함 (2026-10-29)
    case naver, deepl
    public var label: String {
        switch self {
        case .oxford: return "Oxford Learner's"
        case .ai: return "AI 풀이"
        case .naver: return "네이버 중국어사전"
        case .deepl: return "DeepL 번역"
        }
    }
    /// 중국어 듣기 모드의 결과인지
    public var isChinese: Bool { self == .naver || self == .deepl }
}

/// 뜻 하나
public struct DictionarySense: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var definition: String
    public var examples: [String]
    /// 한국어 뜻 (DeepL 번역 또는 AI 풀이)
    public var korean: String?
    /// 뜻마다 품사가 다른 경우 (중국어 사전: 동사·명사·양사 …)
    public var partOfSpeech: String?

    public init(id: Int, definition: String, examples: [String], korean: String? = nil, partOfSpeech: String? = nil) {
        self.id = id
        self.definition = definition
        self.examples = examples
        self.korean = korean
        self.partOfSpeech = partOfSpeech
    }
}

/// 사전 표제어 하나
public struct DictionaryEntry: Codable, Equatable, Sendable {
    public var headword: String
    public var partOfSpeech: String?
    public var phoneticBritish: String?
    public var phoneticAmerican: String?
    public var senses: [DictionarySense]
    public var source: DictionarySource
    /// 원문 페이지 (Oxford)
    public var pageURL: URL?
    /// AI 풀이: 들었던 문장에서 어떤 뜻으로 쓰였는지 (한국어)
    public var meaningInContext: String?
    /// 중국어 병음 (성조 표시)
    public var pinyin: String?

    public init(headword: String, partOfSpeech: String? = nil, phoneticBritish: String? = nil, phoneticAmerican: String? = nil,
                senses: [DictionarySense], source: DictionarySource, pageURL: URL? = nil, meaningInContext: String? = nil,
                pinyin: String? = nil) {
        self.headword = headword
        self.partOfSpeech = partOfSpeech
        self.phoneticBritish = phoneticBritish
        self.phoneticAmerican = phoneticAmerican
        self.senses = senses
        self.source = source
        self.pageURL = pageURL
        self.meaningInContext = meaningInContext
        self.pinyin = pinyin
    }
}

/// 화면에서 고른 단어·구를 사전 검색어로 다듬는다
public enum LookupText {
    /// 앞뒤 문장부호·따옴표를 지우고 소문자로 (I는 그대로)
    public static func normalize(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).map { word -> String in
            let trimmed = word.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols)
                .subtracting(CharacterSet(charactersIn: "'-")))
                .trimmingCharacters(in: CharacterSet(charactersIn: "'\u{2019}"))
            return trimmed == "I" ? trimmed : trimmed.lowercased()
        }
        return words.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Oxford Learner's 검색 주소 (정확히 일치하는 표제어가 있으면 그 페이지로 바로 이동한다)
    public static func oxfordSearchURL(_ query: String) -> URL {
        var components = URLComponents(string: "https://www.oxfordlearnersdictionaries.com/search/english/")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        return components.url!
    }

    /// 숙어 비교용: 소문자, 영문자와 공백만, something/sb/sth 같은 자리표시 단어 제거
    public static func phraseKey(_ text: String) -> String {
        let placeholders: Set<String> = ["something", "somebody", "someone", "sth", "sb", "one's", "your", "yourself", "oneself"]
        return text.lowercased()
            .replacingOccurrences(of: "[^a-z' ]", with: " ", options: .regularExpression)
            .split(separator: " ")
            .map(String.init)
            .filter { !placeholders.contains($0) }
            .joined(separator: " ")
    }
}

/// 노트 항목 (PRD F3-1): 사전 결과에서 ‘저장’한 단어·표현
public struct NoteItem: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var savedAt: Date
    public var expression: String
    public var partOfSpeech: String?
    /// 영영 뜻
    public var definition: String
    /// 한국어 뜻
    public var korean: String?
    public var example: String?
    /// 원래 들었던 문장
    public var heardSentence: String
    public var source: DictionarySource
    public var sessionID: String?
    /// 동의어·반의어 문제 재료 (AI 키가 있을 때 저장 직후 만든다, 없으면 뜻 문제만)
    public var quiz: QuizMaterial?
    /// 듣기 언어 (예전 노트는 nil = 영어). 퀴즈는 영어 노트만 출제한다.
    public var language: ListeningLanguage?
    /// 중국어 병음
    public var pinyin: String?

    /// 중국어 노트인지 (퀴즈 제외, 네이버 사전 버튼)
    public var isMandarin: Bool { language == .mandarin }

    public init(id: UUID = UUID(), savedAt: Date = Date(), expression: String, partOfSpeech: String?, definition: String,
                korean: String?, example: String?, heardSentence: String, source: DictionarySource, sessionID: String?,
                quiz: QuizMaterial? = nil, language: ListeningLanguage? = nil, pinyin: String? = nil) {
        self.id = id
        self.savedAt = savedAt
        self.expression = expression
        self.partOfSpeech = partOfSpeech
        self.definition = definition
        self.korean = korean
        self.example = example
        self.heardSentence = heardSentence
        self.source = source
        self.sessionID = sessionID
        self.quiz = quiz
        self.language = language
        self.pinyin = pinyin
    }
}

extension NoteItem {
    /// 중국어 사전 결과 → 노트: 뜻 1~3개를 " / "로 잇고, 첫 뜻의 품사와 병음을 함께 저장한다
    public static func mandarin(_ entry: DictionaryEntry, heardSentence: String, sessionID: String?) -> NoteItem {
        NoteItem(expression: entry.headword, partOfSpeech: entry.senses.first?.partOfSpeech,
                 definition: entry.senses.map(\.definition).joined(separator: " / "), korean: nil, example: nil,
                 heardSentence: heardSentence, source: entry.source, sessionID: sessionID,
                 language: .mandarin, pinyin: entry.pinyin)
    }
}

/// 노트를 날짜별로 묶는다 (최근 날짜·최근 저장 순)
public enum NoteBook {
    public struct Day: Equatable, Sendable, Identifiable {
        public var id: Date { day }
        public var day: Date
        public var items: [NoteItem]
    }

    public static func groupedByDay(_ items: [NoteItem], calendar: Calendar = .current) -> [Day] {
        let groups = Dictionary(grouping: items) { calendar.startOfDay(for: $0.savedAt) }
        return groups.keys.sorted(by: >).map { day in
            Day(day: day, items: groups[day]!.sorted { $0.savedAt > $1.savedAt })
        }
    }
}
