import Foundation
import ListenCore

/// 번역 엔진 (PRD F6-2). 현재는 DeepL만 연결되어 있고, Claude·OpenAI는 이후 추가한다.
enum TranslationEngine: String, CaseIterable, Identifiable {
    case deepl, claude, openai
    var id: String { rawValue }
    var label: String {
        switch self {
        case .deepl: return "DeepL"
        case .claude: return "Claude"
        case .openai: return "OpenAI"
        }
    }
    var isAvailable: Bool { self == .deepl }
}

/// 영어(또는 중국어) 발화 단위 → 한국어 번역. 버튼을 눌렀을 때만 호출한다 (PRD F6-1).
/// - 10개씩 묶어 요청하고, 앞뒤 단위를 문맥으로 함께 보낸다 (F6-5).
/// - 결과 개수가 원문과 다르면 한 번 다시 시도하고, 그래도 다르면 오류로 처리한다 (F6-3).
final class TranslationService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    var hasKey: Bool { KeychainStore.get(.deepl) != nil }

    /// texts와 같은 순서·같은 개수의 번역을 돌려준다.
    /// leadingContext: 앞에 나온 말 (번역하지 않고 문맥으로만 보낸다)
    /// trailingContext: 뒤에 나올 말 (이미 번역된 뒤쪽 단위, 문맥으로만 보낸다)
    /// source: 원문 언어 (영어 `EN`, 중국어 `ZH` — `ListeningLanguage.deeplSourceCode`)
    func translate(_ texts: [String], leadingContext: String? = nil, trailingContext: String? = nil,
                   source: String = "EN") async throws -> [String] {
        guard let key = KeychainStore.get(.deepl) else { throw TranslationError.missingKey }
        var results: [String] = []
        for batch in TranslationBatcher.batches(texts, leadingContext: leadingContext, trailingContext: trailingContext) {
            let part = Array(texts[batch.range])
            results += try await translateBatch(part, context: batch.context, key: key, source: source)
        }
        guard results.count == texts.count else {
            throw TranslationError.countMismatch(expected: texts.count, got: results.count)
        }
        return results
    }

    private func translateBatch(_ texts: [String], context: String?, key: String, source: String) async throws -> [String] {
        var attempt = 0
        while true {
            attempt += 1
            do {
                let request = try DeepLAPI.makeRequest(key: key, texts: texts, context: context, sourceLang: source)
                let data: Data
                let response: URLResponse
                do {
                    (data, response) = try await session.data(for: request)
                } catch {
                    throw TranslationError.network(error.localizedDescription)
                }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                return try DeepLAPI.parse(status: status, data: data, sources: texts)
            } catch let error as TranslationError where error.isRetryable && attempt < 2 {
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
        }
    }
}
