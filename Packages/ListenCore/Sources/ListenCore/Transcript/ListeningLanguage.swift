import Foundation

/// 듣기 언어 (2026-10-29 중국어 듣기 모드). 녹음을 시작할 때의 값으로 그 세션 전체를 처리한다.
/// 영어는 지금까지의 동작을 그대로 쓰고, 중국어일 때만 띄어쓰기 없는 처리·글자 수 기준을 쓴다.
/// 나중에 ‘자동(Deepgram multi)’을 추가할 수 있도록 엔진 코드는 이 열거형에서만 꺼내 쓴다.
public enum ListeningLanguage: String, Codable, CaseIterable, Sendable {
    case english
    /// 중국어(보통화, 간체)
    case mandarin

    public var label: String {
        switch self {
        case .english: return "영어"
        case .mandarin: return "중국어 (간체)"
        }
    }

    /// 실시간 화면 언어 칩·Watch 표시용 짧은 이름
    public var badge: String {
        switch self {
        case .english: return "EN"
        case .mandarin: return "中"
        }
    }

    /// Deepgram `language` 값
    public var deepgramCode: String {
        switch self {
        case .english: return "en"
        case .mandarin: return "zh"
        }
    }

    /// Apple 음성 인식 로캘
    public var appleLocaleIdentifier: String {
        switch self {
        case .english: return "en-US"
        case .mandarin: return "zh-CN"
        }
    }

    /// DeepL 원문 언어 코드
    public var deeplSourceCode: String {
        switch self {
        case .english: return "EN"
        case .mandarin: return "ZH"
        }
    }

    /// 단어를 이어 붙일 때 사이에 넣는 문자 (중국어는 띄어쓰기가 없다)
    public var separator: String {
        switch self {
        case .english: return " "
        case .mandarin: return ""
        }
    }

    /// 강제 분할 때 그 앞에서 나누기 좋은 접속사
    public var splitConjunctions: Set<String> {
        switch self {
        case .english:
            return ["and", "but", "so", "because", "which", "that", "when", "if", "or",
                    "then", "while", "although", "though", "where", "since", "unless"]
        case .mandarin:
            return ["但是", "可是", "不过", "所以", "因为", "然后", "而且", "如果", "或者", "还是",
                    "虽然", "因此", "并且", "于是", "接着", "要是", "就是"]
        }
    }

    /// 단위 길이: 영어는 단어 수, 중국어는 글자 수(문장부호·공백 제외).
    /// 분할 기준(`maxWords`, `clauseMinWords`, `minWords`)은 이 길이와 비교한다.
    public func length<S: Sequence>(of words: S) -> Int where S.Element == TimedWord {
        switch self {
        case .english:
            return words.reduce(0) { n, _ in n + 1 }
        case .mandarin:
            return words.reduce(0) { n, word in
                n + word.text.unicodeScalars.filter { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) }.count
            }
        }
    }
}
