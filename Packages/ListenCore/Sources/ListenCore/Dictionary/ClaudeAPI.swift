import Foundation

/// Claude Messages API (사전에 없는 표현의 AI 풀이, PRD F3)
/// SDK가 없는 Swift라 HTTP로 직접 호출한다. 응답은 JSON 스키마로 고정한다(structured outputs).
public enum ClaudeAPI {
    public static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    public enum Model: String, CaseIterable, Codable, Sendable, Identifiable {
        case opus = "claude-opus-5-5"
        case sonnet = "claude-sonnet-5-5"
        case haiku = "claude-haiku-5-5"
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .opus: return "Claude Opus 5.5 (가장 정확)"
            case .sonnet: return "Claude Sonnet 5.5 (균형)"
            case .haiku: return "Claude Haiku 5.5 (가장 빠름·저렴)"
            }
        }
        /// 안전 분류기가 거절하면 서버가 다른 모델로 다시 시도하게 한다 (Opus 5.5·Sonnet 5.5만)
        var supportsDefaultFallback: Bool { self != .haiku }
    }

    /// AI 풀이 결과
    public struct Explanation: Codable, Equatable, Sendable {
        public var headword: String
        public var partOfSpeech: String
        public var definition: String
        public var koreanMeaning: String
        public var meaningInContext: String
        public var example: String

        public init(headword: String, partOfSpeech: String, definition: String, koreanMeaning: String,
                    meaningInContext: String, example: String) {
            self.headword = headword
            self.partOfSpeech = partOfSpeech
            self.definition = definition
            self.koreanMeaning = koreanMeaning
            self.meaningInContext = meaningInContext
            self.example = example
        }

        public var entry: DictionaryEntry {
            DictionaryEntry(headword: headword, partOfSpeech: partOfSpeech.isEmpty ? nil : partOfSpeech,
                            senses: [DictionarySense(id: 0, definition: definition, examples: example.isEmpty ? [] : [example],
                                                     korean: koreanMeaning)],
                            source: .ai, meaningInContext: meaningInContext)
        }
    }

    public enum APIError: Error, Equatable, LocalizedError {
        case missingKey
        case http(status: Int, message: String?)
        case refusal
        case decoding

        public var errorDescription: String? {
            switch self {
            case .missingKey: return "AI 풀이를 쓰려면 설정 > AI 풀이에서 Anthropic API 키를 입력해 주세요."
            case .http(let status, let message):
                switch status {
                case 401, 403: return "Anthropic API 키가 올바르지 않습니다. 설정에서 키를 확인해 주세요."
                case 429: return "AI 요청이 너무 많습니다. 잠시 뒤 다시 시도해 주세요."
                case 529, 500...599: return "AI 서버가 일시적으로 바쁩니다. 잠시 뒤 다시 시도해 주세요."
                default: return "AI 풀이 오류 (\(status))" + (message.map { ": \($0)" } ?? "")
                }
            case .refusal: return "AI가 이 표현에 대한 풀이를 거절했습니다."
            case .decoding: return "AI 응답을 해석하지 못했습니다."
            }
        }
    }

    static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "headword": ["type": "string", "description": "Dictionary form of the expression (e.g. lemma)."],
            "partOfSpeech": ["type": "string", "description": "e.g. noun, verb, idiom, phrasal verb. Empty if unclear."],
            "definition": ["type": "string", "description": "Simple learner-level English definition of the meaning used in the sentence."],
            "koreanMeaning": ["type": "string", "description": "Concise Korean meaning (a few words)."],
            "meaningInContext": ["type": "string", "description": "In Korean, one or two sentences on what it means in the given sentence and any nuance."],
            "example": ["type": "string", "description": "One new natural English example sentence."]
        ],
        "required": ["headword", "partOfSpeech", "definition", "koreanMeaning", "meaningInContext", "example"],
        "additionalProperties": false
    ]

    static let system = """
    You are an English-Korean learner's dictionary for a Korean adult improving English listening. \
    Explain the given English word or phrase as it is used in the sentence the learner heard. \
    The sentence came from speech recognition, so it may contain small transcription errors; \
    if the expression looks misrecognized, explain the most likely intended expression and say so in meaningInContext. \
    Keep the English definition simple and accurate, and keep the Korean natural and concise.
    """

    public static func makeRequest(key: String, model: Model, expression: String, sentence: String) throws -> URLRequest {
        try request(key: key, model: model, system: system, schema: schema,
                    user: "Expression: \(expression)\nSentence heard: \(sentence)")
    }

    // MARK: 퀴즈 재료 (PRD F3-2)

    static let quizSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "synonyms": ["type": "array", "items": ["type": "string"],
                         "description": "1-3 common synonyms with the same meaning as used in the sentence. Empty if none."],
            "antonyms": ["type": "array", "items": ["type": "string"],
                         "description": "1-3 common antonyms of that meaning. Empty if there is no natural antonym."],
            "synonymDistractors": ["type": "array", "items": ["type": "string"],
                                   "description": "4 plausible but wrong choices for a synonym question (same part of speech, different meaning)."],
            "antonymDistractors": ["type": "array", "items": ["type": "string"],
                                   "description": "4 plausible but wrong choices for an antonym question (same part of speech, not opposite)."]
        ],
        "required": ["synonyms", "antonyms", "synonymDistractors", "antonymDistractors"],
        "additionalProperties": false
    ]

    static let quizSystem = """
    You write multiple-choice vocabulary quiz material for a Korean adult learning English. \
    Use single words or short phrases at a similar level to the target expression. \
    Never include the target expression itself, a correct synonym among the synonym distractors, \
    or a correct antonym among the antonym distractors.
    """

    public static func makeQuizMaterialRequest(key: String, model: Model, expression: String, definition: String,
                                               sentence: String) throws -> URLRequest {
        try request(key: key, model: model, system: quizSystem, schema: quizSchema,
                    user: "Expression: \(expression)\nMeaning: \(definition)\nSentence heard: \(sentence)")
    }

    public static func parseQuizMaterial(status: Int, data: Data) throws -> QuizMaterial {
        try parseJSON(QuizMaterial.self, status: status, data: data)
    }

    private static func request(key: String, model: Model, system: String, schema: [String: Any], user: String) throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": 4000,
            "system": system,
            "output_config": [
                "effort": "low",
                "format": ["type": "json_schema", "schema": schema]
            ],
            "messages": [["role": "user", "content": user]]
        ]
        if model.supportsDefaultFallback {
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private struct Response: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        let content: [Block]
        let stop_reason: String?
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable { let message: String? }
        let error: Detail?
    }

    public static func parse(status: Int, data: Data) throws -> Explanation {
        try parseJSON(Explanation.self, status: status, data: data)
    }

    private static func parseJSON<T: Decodable>(_ type: T.Type, status: Int, data: Data) throws -> T {
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error?.message
            throw APIError.http(status: status, message: message)
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw APIError.decoding }
        if response.stop_reason == "refusal" { throw APIError.refusal }
        // 생각(thinking)·대체 모델 안내 블록은 건너뛰고 text 블록만 읽는다
        guard let text = response.content.first(where: { $0.type == "text" })?.text,
              let json = text.data(using: .utf8),
              let value = try? JSONDecoder().decode(T.self, from: json) else {
            throw APIError.decoding
        }
        return value
    }
}
