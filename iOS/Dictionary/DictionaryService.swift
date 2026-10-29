import Foundation
import NaturalLanguage
import ListenCore

/// 사전 조회 (PRD F3)
/// 1) Oxford Learner's에서 고른 그대로 검색 → 2) 없으면 기본형(went → go)으로 다시 검색
/// 3) 그래도 없으면 AI 풀이(Claude, 키가 있을 때) — 출처를 구분해 표시한다.
/// Oxford 결과에는 DeepL로 한국어 뜻을 붙인다(키가 있을 때).
/// 동의어·반의어는 Thesaurus.com에서 따로 가져온다 (`thesaurus(_:)`).
final class DictionaryService {
    struct Result {
        var entry: DictionaryEntry?
        /// 검색어 (화면 표시·‘Oxford에서 보기’용)
        var query: String
        /// Oxford에 없어서 AI 풀이로 보완했는지
        var usedAI: Bool
        /// AI 풀이를 하지 못한 이유 (키 없음 등)
        var aiError: String?
    }

    private let translator: TranslationService
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            "Accept-Language": "en-GB,en;q=0.9"
        ]
        return URLSession(configuration: config)
    }()

    var claudeModel: () -> ClaudeAPI.Model = { .opus }
    private var thesaurusCache: [String: ThesaurusResult] = [:]
    private var chineseCache: [String: DictionaryEntry] = [:]

    init(translator: TranslationService) {
        self.translator = translator
    }

    var hasClaudeKey: Bool { KeychainStore.get(.anthropic) != nil }

    func lookup(_ selection: String, sentence: String) async -> Result {
        let query = LookupText.normalize(selection)
        guard !query.isEmpty else { return Result(entry: nil, query: selection, usedAI: false) }

        for candidate in candidates(for: query) {
            if var entry = try? await oxford(candidate) {
                await addKorean(to: &entry, sentence: sentence)
                return Result(entry: entry, query: query, usedAI: false)
            }
        }

        // Oxford에 없음 → AI 풀이
        do {
            let explanation = try await explain(query, sentence: sentence)
            return Result(entry: explanation.entry, query: query, usedAI: true)
        } catch {
            return Result(entry: nil, query: query, usedAI: false, aiError: error.localizedDescription)
        }
    }

    // MARK: - 중국어 (2026-10-29)

    struct ChineseResult {
        var entry: DictionaryEntry
        /// 네이버 사전을 읽지 못한 이유 (DeepL로 대신한 경우, 뜻 시트에 작게 표시)
        var naverFailure: String?
    }

    /// 중국어 단어 뜻: ① 네이버 중국어사전(보이지 않는 웹 화면으로 읽기) → ② 없으면 DeepL 한국어 뜻 + 기기에서 계산한 병음.
    /// 같은 단어는 앱 실행 중 한 번만 찾는다.
    /// 캐시를 여러 곳(뜻 시트·Watch)에서 동시에 고치지 않도록 메인 스레드에서 실행한다.
    @MainActor
    func lookupChinese(_ selection: String) async -> ChineseResult {
        let query = TextTokens.mandarinQuery(selection)
        if let cached = chineseCache[query] { return ChineseResult(entry: cached) }
        guard !query.isEmpty else { return ChineseResult(entry: NaverZhParser.fallback(query: selection, korean: nil)) }
        let outcome = await NaverZhWebFetcher.shared.fetch(query)
        if let entry = outcome.entry {
            chineseCache[query] = entry
            return ChineseResult(entry: entry)
        }
        let korean = try? await translator.translate([query], source: ListeningLanguage.mandarin.deeplSourceCode).first
        return ChineseResult(entry: NaverZhParser.fallback(query: query, korean: korean), naverFailure: outcome.failure)
    }

    /// 중국어 문장 → 한국어 (뜻 시트의 문장 번역, 실패하면 nil)
    func translateChinese(_ sentence: String) async -> String? {
        guard translator.hasKey else { return nil }
        return try? await translator.translate([sentence], source: ListeningLanguage.mandarin.deeplSourceCode).first
    }

    /// AI 풀이만 따로 (사전 결과가 있어도 문맥 풀이를 보고 싶을 때)
    func explain(_ expression: String, sentence: String) async throws -> ClaudeAPI.Explanation {
        guard let key = KeychainStore.get(.anthropic) else { throw ClaudeAPI.APIError.missingKey }
        let request = try ClaudeAPI.makeRequest(key: key, model: claudeModel(), expression: expression, sentence: sentence)
        let (data, response) = try await session.data(for: request)
        return try ClaudeAPI.parse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
    }

    /// Thesaurus.com 동의어·반의어 (무료, 같은 단어는 앱 실행 중 한 번만 가져온다)
    func thesaurus(_ word: String) async -> ThesaurusResult? {
        let key = LookupText.normalize(word)
        guard !key.isEmpty else { return nil }
        if let cached = thesaurusCache[key] { return cached }
        let url = ThesaurusParser.searchURL(key)
        // ① 페이지 원본에서 바로 읽기 (빠름) → ② 안 되면 웹 화면으로 실제로 열어서 읽기
        var result: ThesaurusResult?
        if let fetched = try? await session.data(from: url),
           (fetched.1 as? HTTPURLResponse)?.statusCode == 200,
           let html = String(data: fetched.0, encoding: .utf8) {
            result = ThesaurusParser.parse(html: html, query: key, pageURL: url)
        }
        if result == nil {
            result = await ThesaurusWebFetcher.shared.fetch(key)
        }
        if let result { thesaurusCache[key] = result }
        return result
    }

    /// 퀴즈 재료 = Thesaurus.com 동의어·반의어 (PRD F3-2, AI 비용 없이)
    func quizMaterial(for note: NoteItem) async -> QuizMaterial? {
        await thesaurus(note.expression)?.quizMaterial
    }

    // MARK: - 내부

    /// 고른 그대로, 그리고 기본형(went → go, looked forward → look forward)
    private func candidates(for query: String) -> [String] {
        var list = [query]
        let lemma = Self.lemmatize(query)
        if lemma != query { list.append(lemma) }
        return list
    }

    static func lemmatize(_ text: String) -> String {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        var words: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            words.append(tag?.rawValue.lowercased() ?? String(text[range]).lowercased())
            return true
        }
        return words.isEmpty ? text : words.joined(separator: " ")
    }

    private func oxford(_ query: String) async throws -> DictionaryEntry? {
        let (data, response) = try await session.data(from: LookupText.oxfordSearchURL(query))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let finalURL = http.url, OxfordParser.isDefinitionPage(finalURL),
              let html = String(data: data, encoding: .utf8) else { return nil }
        return OxfordParser.parse(html: html, query: query, pageURL: finalURL)
    }

    /// 앞쪽 뜻 3개에 한국어를 붙인다 (DeepL, 실패해도 사전 결과는 그대로 보여 준다)
    private func addKorean(to entry: inout DictionaryEntry, sentence: String) async {
        guard translator.hasKey else { return }
        let count = min(3, entry.senses.count)
        guard count > 0 else { return }
        let texts = entry.senses.prefix(count).map { "\(entry.headword): \($0.definition)" }
        guard let korean = try? await translator.translate(Array(texts)) else { return }
        for i in 0..<count {
            // "go: 이동하다…" 형태로 오면 앞의 표제어 부분을 뗀다
            var text = korean[i]
            if let colon = text.firstIndex(of: ":"), text.distance(from: text.startIndex, to: colon) <= entry.headword.count + 6 {
                text = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
            entry.senses[i].korean = text
        }
    }
}
