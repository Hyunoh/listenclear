import Foundation

/// 네이버 중국어사전 결과 해석 (2026-10-29).
/// 네이버 중국어사전은 JavaScript로 그리는 페이지라, iPhone 앱이 보이지 않는 브라우저로 페이지를 열고
/// 다 그려진 화면에서 표제어·병음·뜻을 JSON으로 꺼낸다(`NaverZhWebFetcher`). 이 파일은 그 JSON을 사전 결과로 바꾼다.
///
/// JSON 형식: `{"items":[{"word":"打包","pinyin":"dǎbāo","means":[{"pos":"동사","text":"포장하다"}]}]}`
public enum NaverZhParser {
    struct Page: Decodable {
        struct Mean: Decodable { let pos: String?; let text: String? }
        struct Item: Decodable { let word: String?; let pinyin: String?; let means: [Mean]? }
        let items: [Item]?
    }

    /// 한 번에 보여 줄 뜻 수 (네이버는 여러 사전의 뜻을 길게 보여 주므로 앞쪽만)
    public static let maxSenses = 3

    /// 네이버 중국어사전 검색 주소 (앱 안 브라우저로 ‘네이버에서 보기’에도 쓴다)
    public static func searchURL(_ query: String) -> URL {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        return URL(string: "https://zh.dict.naver.com/#/search?query=\(encoded)")!
    }

    /// JSON → 사전 결과. 검색어와 표제어가 같은 항목을 먼저 고르고, 뜻이 하나도 없으면 nil.
    public static func parse(json: String, query: String) -> DictionaryEntry? {
        guard let data = json.data(using: .utf8),
              let page = try? JSONDecoder().decode(Page.self, from: data),
              let items = page.items, !items.isEmpty else { return nil }
        let target = TextTokens.mandarinQuery(query)
        let ordered = items.filter { TextTokens.mandarinQuery($0.word ?? "") == target }
            + items.filter { TextTokens.mandarinQuery($0.word ?? "") != target }

        for item in ordered {
            var seen = Set<String>()
            var senses: [DictionarySense] = []
            for mean in item.means ?? [] {
                let text = clean(mean.text ?? "")
                guard !text.isEmpty, seen.insert(text).inserted else { continue }
                let pos = clean(mean.pos ?? "")
                senses.append(DictionarySense(id: senses.count, definition: text, examples: [],
                                              partOfSpeech: pos.isEmpty ? nil : pos))
                if senses.count == maxSenses { break }
            }
            guard !senses.isEmpty else { continue }
            let word = clean(item.word ?? "")
            let headword = word.isEmpty ? target : word
            let pinyin = clean(item.pinyin ?? "")
            return DictionaryEntry(headword: headword, senses: senses, source: .naver,
                                   pageURL: searchURL(headword),
                                   pinyin: pinyin.isEmpty ? Pinyin.of(headword) : pinyin)
        }
        return nil
    }

    /// 사전에 없을 때: 기기에서 계산한 병음 + DeepL 한국어 뜻
    public static func fallback(query: String, korean: String?) -> DictionaryEntry {
        let word = TextTokens.mandarinQuery(query)
        let senses = korean.map { [DictionarySense(id: 0, definition: $0, examples: [])] } ?? []
        return DictionaryEntry(headword: word, senses: senses, source: .deepl,
                               pageURL: searchURL(word), pinyin: Pinyin.of(word))
    }

    /// 공백·줄바꿈을 하나로, 앞뒤 공백 제거
    static func clean(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
