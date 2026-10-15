import Foundation

/// Thesaurus.com 동의어·반의어 (사전 결과 오른쪽 페이지, 퀴즈 재료)
public struct ThesaurusResult: Codable, Equatable, Sendable {
    public var word: String
    public var synonyms: [String]
    public var antonyms: [String]
    public var pageURL: URL?

    public init(word: String, synonyms: [String], antonyms: [String], pageURL: URL? = nil) {
        self.word = word
        self.synonyms = synonyms
        self.antonyms = antonyms
        self.pageURL = pageURL
    }

    public var isEmpty: Bool { synonyms.isEmpty && antonyms.isEmpty }

    /// 퀴즈 재료로 변환 (오답 보기는 퀴즈를 낼 때 다른 노트·기본 단어에서 고른다)
    public var quizMaterial: QuizMaterial {
        QuizMaterial(synonyms: synonyms, antonyms: antonyms, synonymDistractors: [], antonymDistractors: [])
    }
}

/// Thesaurus.com 검색 결과 페이지 해석.
/// 사이트 구조를 미리 확인하지 못해(작업 환경에서 접속 불가) 두 가지 방식을 차례로 시도한다.
/// 1) 페이지에 들어 있는 데이터(JSON)의 "synonyms":[…{"term":"…"}…], "antonyms":[…]
/// 2) 화면의 "Synonyms for …" / "Antonyms for …" 제목 아래에 있는 /browse/단어 링크
public enum ThesaurusParser {
    public static let maxWords = 30

    public static func searchURL(_ query: String) -> URL {
        let path = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        return URL(string: "https://www.thesaurus.com/browse/\(path)")!
    }

    public static func parse(html: String, query: String, pageURL: URL? = nil) -> ThesaurusResult? {
        let page = Substring(html)
        var result = fromJSON(page, query: query) ?? fromHeadings(page, query: query)
        result?.pageURL = pageURL
        guard let result, !result.isEmpty else { return nil }
        return result
    }

    // MARK: - 1) 페이지 데이터(JSON)

    static func fromJSON(_ page: Substring, query: String) -> ThesaurusResult? {
        // Next.js 페이지는 데이터를 문자열 안에 한 번 더 감싸(\"synonyms\":[…]) 넣기도 하므로 풀어서도 찾는다
        let unescaped = Substring(String(page).replacingOccurrences(of: "\\\"", with: "\""))
        let synonyms = terms(inArraysNamed: "synonyms", in: page, query: query)
            + (page.contains("\\\"synonyms\\\"") ? terms(inArraysNamed: "synonyms", in: unescaped, query: query) : [])
        let antonyms = terms(inArraysNamed: "antonyms", in: page, query: query)
            + (page.contains("\\\"antonyms\\\"") ? terms(inArraysNamed: "antonyms", in: unescaped, query: query) : [])
        let result = ThesaurusResult(word: query, synonyms: clean(synonyms, query: query), antonyms: clean(antonyms, query: query))
        return result.isEmpty ? nil : result
    }

    // MARK: - 3) 웹 화면에서 읽은 결과

    /// 앱 안의 웹 화면(Safari와 같은 엔진)이 페이지를 그린 뒤 읽어 온 결과 `{"synonyms":[…],"antonyms":[…]}`
    public static func fromWebResult(_ json: String, query: String, pageURL: URL? = nil) -> ThesaurusResult? {
        struct Raw: Decodable { var synonyms: [String]?; var antonyms: [String]? }
        guard let data = json.data(using: .utf8), let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return nil }
        let result = ThesaurusResult(word: query, synonyms: clean(raw.synonyms ?? [], query: query),
                                     antonyms: clean(raw.antonyms ?? [], query: query), pageURL: pageURL)
        return result.isEmpty ? nil : result
    }

    /// `"name":[ … ]` 배열들 안의 `"term":"…"` 값 (대괄호 짝을 맞춰 배열 끝을 찾는다)
    private static func terms(inArraysNamed name: String, in page: Substring, query: String) -> [String] {
        var words: [String] = []
        var rest = page
        while let open = rest.range(of: "\"\(name)\":[") {
            var depth = 1
            var i = open.upperBound
            while i < rest.endIndex, depth > 0 {
                if rest[i] == "[" { depth += 1 } else if rest[i] == "]" { depth -= 1 }
                i = rest.index(after: i)
            }
            let array = rest[open.upperBound..<i]
            var cursor = array
            while let r = cursor.range(of: "\"term\":\"([^\"\\\\]|\\\\.)*\"", options: .regularExpression) {
                let raw = cursor[r].dropFirst("\"term\":\"".count).dropLast()
                words.append(unescapeJSON(String(raw)))
                cursor = cursor[r.upperBound...]
            }
            rest = rest[i...]
        }
        return clean(words, query: query)
    }

    private static func unescapeJSON(_ s: String) -> String {
        guard let data = "\"\(s)\"".data(using: .utf8),
              let value = try? JSONDecoder().decode(String.self, from: data) else { return s }
        return value
    }

    // MARK: - 2) 제목 + 링크

    private enum RegionKind { case synonym, antonym, other }

    static func fromHeadings(_ page: Substring, query: String) -> ThesaurusResult? {
        // 스크립트·스타일 안의 글은 제외
        let body = Substring(String(page)
            .replacingOccurrences(of: "<script\\b[\\s\\S]*?</script>", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<style\\b[\\s\\S]*?</style>", with: "", options: [.regularExpression, .caseInsensitive]))

        // 제목(h1~h6)마다 영역을 나눈다: 동의어 제목 → 다음 제목까지, 반의어 제목 → 다음 제목까지
        var markers: [(start: Substring.Index, kind: RegionKind)] = []
        var cursor = body[...]
        while let r = cursor.range(of: "<h[1-6]\\b[^>]*>[\\s\\S]*?</h[1-6]>", options: [.regularExpression, .caseInsensitive]) {
            let text = HTMLText.plain(cursor[r]).lowercased()
            // "Synonyms & Antonyms of happy" 같은 페이지 제목은 둘 다 들어 있으므로 경계로만 쓴다
            let hasAnt = text.contains("antonym"), hasSyn = text.contains("synonym")
            let kind: RegionKind = hasAnt && hasSyn ? .other : hasAnt ? .antonym : hasSyn ? .synonym : .other
            markers.append((r.upperBound, kind))
            cursor = cursor[r.upperBound...]
        }
        var synonyms: [String] = []
        var antonyms: [String] = []
        for (n, marker) in markers.enumerated() where marker.kind != .other {
            let end = n + 1 < markers.count ? markers[n + 1].start : body.endIndex
            let words = browseLinks(in: body[marker.start..<end])
            if marker.kind == .synonym { synonyms += words } else { antonyms += words }
        }
        let result = ThesaurusResult(word: query, synonyms: clean(synonyms, query: query), antonyms: clean(antonyms, query: query))
        return result.isEmpty ? nil : result
    }

    /// `<a href="/browse/단어">단어</a>` 링크 글
    private static func browseLinks(in html: Substring) -> [String] {
        var words: [String] = []
        var cursor = html
        let pattern = "<a\\b[^>]*href=\"(?:https://www\\.thesaurus\\.com)?/browse/[^\"]+\"[^>]*>[\\s\\S]*?</a>"
        while let r = cursor.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
            words.append(HTMLText.plain(cursor[r]))
            cursor = cursor[r.upperBound...]
        }
        return words
    }

    // MARK: - 정리

    /// 빈 값·검색어 자신·중복·너무 긴 글을 빼고 최대 maxWords개
    static func clean(_ words: [String], query: String) -> [String] {
        var seen: Set<String> = [query.lowercased()]
        var out: [String] = []
        for word in words {
            let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !w.isEmpty, w.count <= 40, w.rangeOfCharacter(from: .letters) != nil,
                  seen.insert(w.lowercased()).inserted else { continue }
            out.append(w)
            if out.count >= maxWords { break }
        }
        return out
    }
}
