import Foundation

/// 번역 오류 (PRD F6-3: 불완전한 번역은 보여 주지 않는다)
public enum TranslationError: Error, Equatable, LocalizedError {
    case missingKey
    case countMismatch(expected: Int, got: Int)
    /// 일부 문장의 번역이 비어 있음
    case incomplete
    case http(status: Int, message: String?)
    case decoding
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .missingKey:
            return "DeepL API 키가 없습니다. 설정 > 번역에서 키를 입력해 주세요."
        case .countMismatch(let expected, let got):
            return "번역 결과 개수가 원문과 다릅니다(원문 \(expected), 번역 \(got)). 불완전한 번역은 표시하지 않습니다."
        case .incomplete:
            return "일부 문장의 번역이 비어 있어 표시하지 않습니다. 다시 시도해 주세요."
        case .http(let status, let message):
            switch status {
            case 401, 403: return "DeepL API 키가 올바르지 않습니다. 설정에서 키를 확인해 주세요."
            case 429: return "DeepL 요청이 너무 많습니다. 잠시 뒤 다시 시도해 주세요."
            case 456: return "이번 달 DeepL 무료 번역 한도(50만 자)를 모두 사용했습니다."
            default: return "DeepL 오류 (\(status))" + (message.map { ": \($0)" } ?? "")
            }
        case .decoding:
            return "DeepL 응답을 해석하지 못했습니다."
        case .network(let text):
            return "네트워크 오류로 번역하지 못했습니다: \(text)"
        }
    }

    /// 다시 시도하면 나아질 수 있는 오류인지
    public var isRetryable: Bool {
        switch self {
        case .countMismatch, .incomplete, .decoding, .network: return true
        case .http(let status, _): return status == 429 || status >= 500
        case .missingKey: return false
        }
    }
}

/// DeepL `/v2/translate` 요청·응답 (TRD 9.1)
public enum DeepLAPI {
    /// 무료 키(끝이 `:fx`)는 api-free 주소를 쓴다
    public static func endpoint(forKey key: String) -> URL {
        let host = key.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(":fx") ? "api-free.deepl.com" : "api.deepl.com"
        return URL(string: "https://\(host)/v2/translate")!
    }

    public struct RequestBody: Codable, Equatable, Sendable {
        public var text: [String]
        public var source_lang = "EN"
        public var target_lang = "KO"
        /// 번역하지 않고 참고만 하는 앞뒤 문맥 (요금에 포함되지 않음)
        public var context: String?
        /// 배열 항목 하나 = 결과 하나. 항목 안의 문장 나눔은 DeepL에 맡긴다.
        public var preserve_formatting = true

        public init(text: [String], context: String?, sourceLang: String = "EN") {
            self.text = text
            self.context = context
            self.source_lang = sourceLang
        }
    }

    struct ResponseBody: Decodable {
        struct Item: Decodable { let text: String }
        let translations: [Item]
    }

    struct ErrorBody: Decodable { let message: String? }

    /// - sourceLang: 원문 언어 (영어 `EN`, 중국어 `ZH` — `ListeningLanguage.deeplSourceCode`)
    public static func makeRequest(key: String, texts: [String], context: String?, sourceLang: String = "EN") throws -> URLRequest {
        var request = URLRequest(url: endpoint(forKey: key))
        request.httpMethod = "POST"
        request.setValue("DeepL-Auth-Key \(key.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(RequestBody(text: texts, context: context, sourceLang: sourceLang))
        request.timeoutInterval = 20
        return request
    }

    /// 응답을 해석하고, 결과 개수가 원문 개수와 같은지 확인한다 (요약·생략 방지)
    public static func parse(status: Int, data: Data, sources: [String]) throws -> [String] {
        let expectedCount = sources.count
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message
            throw TranslationError.http(status: status, message: message)
        }
        guard let body = try? JSONDecoder().decode(ResponseBody.self, from: data) else {
            throw TranslationError.decoding
        }
        guard body.translations.count == expectedCount else {
            throw TranslationError.countMismatch(expected: expectedCount, got: body.translations.count)
        }
        let texts = body.translations.map(\.text)
        for (source, text) in zip(sources, texts)
        where !source.trimmingCharacters(in: .whitespaces).isEmpty && text.trimmingCharacters(in: .whitespaces).isEmpty {
            throw TranslationError.incomplete
        }
        return texts
    }
}

/// 발화 단위를 몇 개씩 묶어 번역 요청을 만든다.
/// 강제 분할된 조각도 어색하지 않게, 묶음 앞뒤 단위를 문맥(context)으로 함께 보낸다 (PRD F6-5).
public enum TranslationBatcher {
    public struct Batch: Equatable, Sendable {
        public var range: Range<Int>
        public var context: String?
    }

    /// - leadingContext: 번역 대상보다 앞에 나온 말 (실시간 연속 번역에서 한두 단위씩 번역할 때 문맥으로 쓴다)
    /// - trailingContext: 번역 대상보다 뒤에 나온 말 (이미 번역된 뒤쪽 단위를 문맥으로 쓴다). 마지막 묶음에만 붙는다.
    public static func batches(_ texts: [String], size: Int = 10, contextRadius: Int = 3,
                               leadingContext: String? = nil, trailingContext: String? = nil) -> [Batch] {
        guard !texts.isEmpty, size > 0 else { return [] }
        return stride(from: 0, to: texts.count, by: size).map { lo in
            let hi = min(lo + size, texts.count)
            let ctxLo = max(0, lo - contextRadius)
            let ctxHi = min(texts.count, hi + contextRadius)
            var parts = Array(texts[ctxLo..<ctxHi])
            if lo == 0, let leadingContext, !leadingContext.isEmpty { parts.insert(leadingContext, at: 0) }
            if hi == texts.count, let trailingContext, !trailingContext.isEmpty { parts.append(trailingContext) }
            let context = parts.joined(separator: " ")
            return Batch(range: lo..<hi, context: context.isEmpty ? nil : context)
        }
    }
}
