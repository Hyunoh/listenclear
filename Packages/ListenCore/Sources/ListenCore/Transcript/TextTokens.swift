import Foundation
import NaturalLanguage

/// 화면에서 단어를 고를 때 쓰는 단어 나누기 (iPhone 실시간·기록, Watch 단어 뜻 공용).
/// - 영어: 지금까지처럼 띄어쓰기로 나눈다 (동작 그대로).
/// - 중국어: 띄어쓰기가 없으므로 `NLTokenizer`로 단어를 나누고, 문장부호·공백은 앞 단어에 붙인다.
///   나눈 조각을 그대로 이어 붙이면 원문과 같아진다(기록 CSV에는 글만 저장되므로 언제든 같은 결과를 낸다).
public enum TextTokens {
    public static func split(_ text: String, language: ListeningLanguage) -> [String] {
        switch language {
        case .english:
            return text.split(separator: " ").map(String.init)
        case .mandarin:
            return mandarin(text)
        }
    }

    /// 고른 단어들을 다시 이을 때 (영어는 띄어쓰기, 중국어는 그대로)
    public static func join<S: Sequence>(_ tokens: S, language: ListeningLanguage) -> String where S.Element == String {
        tokens.joined(separator: language.separator)
    }

    static func mandarin(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.setLanguage(.simplifiedChinese)
        var pieces: [String] = []
        var cursor = text.startIndex
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            // 앞 단어와 이 단어 사이(문장부호·공백)는 앞 단어에 붙인다
            if cursor < range.lowerBound {
                let gap = String(text[cursor..<range.lowerBound])
                if pieces.isEmpty { pieces.append(gap) } else { pieces[pieces.count - 1] += gap }
            }
            if pieces.count == 1, pieces[0].trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).isEmpty {
                // 맨 앞이 문장부호뿐이었으면 첫 단어 앞에 붙인다
                pieces[0] += String(text[range])
            } else {
                pieces.append(String(text[range]))
            }
            cursor = range.upperBound
            return true
        }
        if cursor < text.endIndex {
            let tail = String(text[cursor...])
            if pieces.isEmpty { pieces.append(tail) } else { pieces[pieces.count - 1] += tail }
        }
        // 공백만 있는 조각은 버린다
        return pieces.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// 사전 검색어로 쓸 때: 문장부호·기호·공백을 모두 뗀다 (영어는 `LookupText.normalize`를 쓴다)
    public static func mandarinQuery(_ text: String) -> String {
        let drop = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols)
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !drop.contains($0) }))
    }
}
