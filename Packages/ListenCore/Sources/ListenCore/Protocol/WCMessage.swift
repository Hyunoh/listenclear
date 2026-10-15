import Foundation

/// Watch ↔ iPhone 메시지 (TRD 6장). `WCSession.sendMessage`용 딕셔너리로 변환한다.
/// 오디오는 이 형식이 아니라 `AudioChunk` 바이너리(`sendMessageData`)로 보낸다.
public enum WCMessage: Equatable, Sendable {
    case sessionStart(SessionStartPayload)
    case sessionStop
    case sessionState(SessionStatePayload)
    case transcript(TranscriptPayload)
    case engineSet(EngineSetPayload)
    case ping(PingPayload)
    case pong(PingPayload)
    /// Watch → iPhone: 이 발화 단위들을 한국어로 번역해 달라 (번역 버튼)
    case translateRequest(TranslateRequestPayload)
    /// Watch → iPhone: 연속 번역 켜기/끄기. 켜져 있는 동안 새로 확정되는 문장을 모두 자동 번역한다.
    case translateMode(TranslateModePayload)

    public static let version = 1

    public var type: String {
        switch self {
        case .sessionStart: return "session.start"
        case .sessionStop: return "session.stop"
        case .sessionState: return "session.state"
        case .transcript: return "transcript.update"
        case .engineSet: return "engine.set"
        case .ping: return "ping"
        case .pong: return "pong"
        case .translateRequest: return "translate.request"
        case .translateMode: return "translate.mode"
        }
    }

    public func dictionary() -> [String: Any] {
        let encoder = JSONEncoder()
        let payload: Data?
        switch self {
        case .sessionStart(let p): payload = try? encoder.encode(p)
        case .sessionStop: payload = nil
        case .sessionState(let p): payload = try? encoder.encode(p)
        case .transcript(let p): payload = try? encoder.encode(p)
        case .engineSet(let p): payload = try? encoder.encode(p)
        case .ping(let p), .pong(let p): payload = try? encoder.encode(p)
        case .translateRequest(let p): payload = try? encoder.encode(p)
        case .translateMode(let p): payload = try? encoder.encode(p)
        }
        var dict: [String: Any] = ["v": Self.version, "type": type]
        if let payload { dict["payload"] = payload }
        return dict
    }

    public init?(dictionary: [String: Any]) {
        guard let type = dictionary["type"] as? String else { return nil }
        let data = dictionary["payload"] as? Data
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ t: T.Type) -> T? {
            guard let data else { return nil }
            return try? decoder.decode(t, from: data)
        }
        switch type {
        case "session.start":
            guard let p = decode(SessionStartPayload.self) else { return nil }
            self = .sessionStart(p)
        case "session.stop":
            self = .sessionStop
        case "session.state":
            guard let p = decode(SessionStatePayload.self) else { return nil }
            self = .sessionState(p)
        case "transcript.update":
            guard let p = decode(TranscriptPayload.self) else { return nil }
            self = .transcript(p)
        case "engine.set":
            guard let p = decode(EngineSetPayload.self) else { return nil }
            self = .engineSet(p)
        case "ping":
            guard let p = decode(PingPayload.self) else { return nil }
            self = .ping(p)
        case "pong":
            guard let p = decode(PingPayload.self) else { return nil }
            self = .pong(p)
        case "translate.request":
            guard let p = decode(TranslateRequestPayload.self) else { return nil }
            self = .translateRequest(p)
        case "translate.mode":
            guard let p = decode(TranslateModePayload.self) else { return nil }
            self = .translateMode(p)
        default:
            return nil
        }
    }
}

public enum InputSource: String, Codable, CaseIterable, Sendable {
    case watch, phone
    public var label: String { self == .watch ? "Apple Watch" : "iPhone" }
}

public enum EngineKind: String, Codable, CaseIterable, Sendable {
    case apple, deepgram, openai
    public var label: String {
        switch self {
        case .apple: return "Apple 온디바이스"
        case .deepgram: return "Deepgram"
        case .openai: return "OpenAI"
        }
    }
    public var shortLabel: String {
        switch self {
        case .apple: return "Apple"
        case .deepgram: return "Deepgram"
        case .openai: return "OpenAI"
        }
    }
}

public struct SessionStartPayload: Codable, Equatable, Sendable {
    public var inputSource: InputSource
    public init(inputSource: InputSource) { self.inputSource = inputSource }
}

public struct SessionStatePayload: Codable, Equatable, Sendable {
    public var isRecording: Bool
    public var engine: EngineKind
    public var inputSource: InputSource
    public var preset: String
    /// iPhone 쪽에서 세션을 시작하지 못한 경우 등, Watch에 보여줄 안내 문구
    public var notice: String?
    public init(isRecording: Bool, engine: EngineKind, inputSource: InputSource, preset: String, notice: String? = nil) {
        self.isRecording = isRecording
        self.engine = engine
        self.inputSource = inputSource
        self.preset = preset
        self.notice = notice
    }
}

/// Watch 화면은 매번 "최근 확정 단위 + 현재 인식 중 텍스트" 스냅샷을 받는다.
/// 메시지가 일부 유실되어도 다음 업데이트로 화면이 복구된다.
public struct TranscriptPayload: Codable, Equatable, Sendable {
    public struct Unit: Codable, Equatable, Sendable, Identifiable {
        public var id: Int
        public var text: String
        public var reason: String
        public var continues: Bool
        /// 한국어 번역 (번역 버튼을 눌러 번역한 단위만)
        public var translation: String?
        public init(id: Int, text: String, reason: String, continues: Bool, translation: String? = nil) {
            self.id = id
            self.text = text
            self.reason = reason
            self.continues = continues
            self.translation = translation
        }
    }
    public var units: [Unit]
    public var interim: String
    /// 이 업데이트에 반영된 가장 최근 오디오 청크의 Watch 캡처 시각 (지연 계측용)
    public var echoCaptureTime: Double?
    public init(units: [Unit], interim: String, echoCaptureTime: Double?) {
        self.units = units
        self.interim = interim
        self.echoCaptureTime = echoCaptureTime
    }
}

public struct EngineSetPayload: Codable, Equatable, Sendable {
    public var engine: EngineKind
    public init(engine: EngineKind) { self.engine = engine }
}

public struct PingPayload: Codable, Equatable, Sendable {
    public var t: Double
    public init(t: Double) { self.t = t }
}

public struct TranslateRequestPayload: Codable, Equatable, Sendable {
    /// 번역할 발화 단위 번호
    public var ids: [Int]
    public init(ids: [Int]) { self.ids = ids }
}

public struct TranslateModePayload: Codable, Equatable, Sendable {
    public var on: Bool
    public init(on: Bool) { self.on = on }
}
