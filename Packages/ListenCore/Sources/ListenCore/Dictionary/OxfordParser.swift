import Foundation

/// Oxford Learner's Dictionaries 표제어 페이지를 해석한다 (PRD F3).
/// 사이트 구조가 바뀌면 해석에 실패할 수 있으므로, 화면에서는 항상 ‘Oxford에서 보기’로 원문 페이지를 열 수 있게 한다.
public enum OxfordParser {
    /// 검색 결과가 표제어 페이지가 아니면(철자 제안 페이지 등) 결과 없음
    public static func isDefinitionPage(_ url: URL) -> Bool {
        url.path.contains("/definition/")
    }

    /// - query: 사용자가 고른 검색어(정규화된 것)
    /// - 여러 단어 검색어는 표제어가 일치하거나, 페이지 안의 숙어(idiom)가 일치할 때만 결과로 본다.
    public static func parse(html: String, query: String, pageURL: URL?) -> DictionaryEntry? {
        let page = Substring(html)
        // 본문: 숙어·구동사 목록이 시작되기 전까지
        let mainEnd = ["class=\"idioms\"", "class=\"phrasal_verb_links\"", "class=\"pv-g\""]
            .compactMap { page.range(of: $0)?.lowerBound }
            .min() ?? page.endIndex
        let main = page[page.startIndex..<mainEnd]

        guard let headwordHTML = HTMLText.inner(tag: "h1", className: "headword", in: main) else { return nil }
        let headword = HTMLText.plain(headwordHTML)
        let pos = HTMLText.inner(tag: "span", className: "pos", in: main).map(HTMLText.plain)
        let br = phonetic(in: main, block: "phons_br")
        let am = phonetic(in: main, block: "phons_n_am")

        let isPhrase = query.contains(" ")
        if isPhrase && LookupText.phraseKey(headword) != LookupText.phraseKey(query) {
            // 페이지 안의 숙어에서 찾는다
            for idiom in HTMLText.allInner(tag: "span", className: "idm-g", in: page) {
                guard let name = HTMLText.inner(tag: "span", className: "idm", in: idiom).map(HTMLText.plain),
                      LookupText.phraseKey(name) == LookupText.phraseKey(query) else { continue }
                let senses = parseSenses(in: idiom)
                guard !senses.isEmpty else { continue }
                return DictionaryEntry(headword: name, partOfSpeech: "idiom", senses: senses, source: .oxford, pageURL: pageURL)
            }
            return nil
        }

        let senses = parseSenses(in: main)
        guard !senses.isEmpty else { return nil }
        return DictionaryEntry(headword: headword, partOfSpeech: pos, phoneticBritish: br, phoneticAmerican: am,
                               senses: senses, source: .oxford, pageURL: pageURL)
    }

    private static func phonetic(in html: Substring, block: String) -> String? {
        guard let section = HTMLText.inner(tag: "div", className: block, in: html),
              let phon = HTMLText.inner(tag: "span", className: "phon", in: section) else { return nil }
        let text = HTMLText.plain(phon)
        return text.isEmpty ? nil : text
    }

    /// `<li class="sense">`마다 뜻(def)과 예문(x) 최대 2개
    static func parseSenses(in html: Substring, limit: Int = 8) -> [DictionarySense] {
        var senses: [DictionarySense] = []
        for sense in HTMLText.allInner(tag: "li", className: "sense", in: html) {
            guard let defHTML = HTMLText.inner(tag: "span", className: "def", in: sense) else { continue }
            let definition = HTMLText.plain(defHTML)
            guard !definition.isEmpty else { continue }
            let examples = HTMLText.allInner(tag: "span", className: "x", in: sense)
                .map(HTMLText.plain)
                .filter { !$0.isEmpty }
                .prefix(2)
            senses.append(DictionarySense(id: senses.count, definition: definition, examples: Array(examples)))
            if senses.count >= limit { break }
        }
        return senses
    }
}
