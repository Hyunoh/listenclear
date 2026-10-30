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
    /// Watch → iPhone: 단어 뜻 찾기 (PRD F3-2)
    case lookupRequest(LookupRequestPayload)
    /// iPhone → Watch: 뜻 찾기 결과 (또는 노트 저장 완료)
    case lookupResult(LookupResultPayload)
    /// Watch → iPhone: 방금 찾은 단어를 노트에 저장
    case lookupSave(LookupSavePayload)
    /// Watch → iPhone: 녹음 중 화면 유지 방식·늦게 보낸 오디오·최근 사건 기록 (진단용, 5초마다)
    case watchStatus(WatchStatusPayload)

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
        case .lookupRequest: return "lookup.request"
        case .lookupResult: return "lookup.result"
        case .lookupSave: return "lookup.save"
        case .watchStatus: return "watch.status"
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
        case .lookupRequest(let p): payload = try? encoder.encode(p)
        case .lookupResult(let p): payload = try? encoder.encode(p)
        case .lookupSave(let p): payload = try? encoder.encode(p)
        case .watchStatus(let p): payload = try? encoder.encode(p)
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
        case "lookup.request":
            guard let p = decode(LookupRequestPayload.self) else { return nil }
            self = .lookupRequest(p)
        case "lookup.result":
            guard let p = decode(LookupResultPayload.self) else { return nil }
            self = .lookupResult(p)
        case "lookup.save":
            guard let p = decode(LookupSavePayload.self) else { return nil }
            self = .lookupSave(p)
        case "watch.status":
            guard let p = decode(WatchStatusPayload.self) else { return nil }
            self = .watchStatus(p)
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
    /// Watch가 녹음을 시작할 때마다 새로 만드는 요청 번호 (iPhone이 상태 메시지에 되돌려 준다 → RecordingSync)
    public var requestID: String?
    public init(inputSource: InputSource, requestID: String? = nil) {
        self.inputSource = inputSource
        self.requestID = requestID
    }
}

public struct SessionStatePayload: Codable, Equatable, Sendable {
    public var isRecording: Bool
    public var engine: EngineKind
    public var inputSource: InputSource
    public var preset: String
    /// iPhone 쪽에서 세션을 시작하지 못한 경우 등, Watch에 보여줄 안내 문구
    public var notice: String?
    /// 번역 켜짐/꺼짐 (iPhone·Watch 연동). 이전 버전 iPhone이 보내면 nil.
    public var translateMode: Bool?
    /// Watch 앱을 열면 바로 녹음 (iPhone 설정). 이전 버전 iPhone이 보내면 nil.
    public var autoRecordOnOpen: Bool?
    /// iPhone이 마지막으로 처리한 Watch 녹음 시작 요청 번호 (`SessionStartPayload.requestID`)
    public var startRequestID: String?
    /// 듣기 언어 (iPhone 설정이 기준). 이전 버전 iPhone이 보내면 nil = 영어.
    public var listeningLanguage: ListeningLanguage?
    public init(isRecording: Bool, engine: EngineKind, inputSource: InputSource, preset: String, notice: String? = nil,
                translateMode: Bool? = nil, autoRecordOnOpen: Bool? = nil, startRequestID: String? = nil,
                listeningLanguage: ListeningLanguage? = nil) {
        self.isRecording = isRecording
        self.engine = engine
        self.inputSource = inputSource
        self.preset = preset
        self.notice = notice
        self.translateMode = translateMode
        self.autoRecordOnOpen = autoRecordOnOpen
        self.startRequestID = startRequestID
        self.listeningLanguage = listeningLanguage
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

/// 녹음 중 Watch 화면이 어두워져도 앱·통신을 유지하는 방식
public enum WatchKeeperMode: String, Codable, Sendable {
    /// 운동 세션 (손목을 내려도 iPhone으로 바로 보냄)
    case workout
    /// 대안: 확장 실행 세션 (손목을 내리면 iPhone 전송이 멈추고 보관했다가 나중에 보냄)
    case fallback
    /// 녹음 중이 아님
    case none
}

/// Watch 상태 (iPhone 설정 > 진단 표시용)
public struct WatchStatusPayload: Codable, Equatable, Sendable {
    public var keeper: WatchKeeperMode
    /// 대안 방식을 쓰는 이유 (예: 운동 권한 꺼짐)
    public var keeperDetail: String?
    /// 이번 녹음에서 iPhone에 바로 보내지 못하고 보관했다가 나중에 보낸 오디오 (초)
    public var lateAudioSec: Double
    /// 보관 한도(60초)를 넘어 버린 오디오 (초)
    public var droppedAudioSec: Double
    /// Watch 최근 사건 기록 (최대 8줄, "HH:mm:ss 내용")
    public var recentLog: [String]

    public init(keeper: WatchKeeperMode, keeperDetail: String? = nil, lateAudioSec: Double = 0,
                droppedAudioSec: Double = 0, recentLog: [String] = []) {
        self.keeper = keeper
        self.keeperDetail = keeperDetail
        self.lateAudioSec = lateAudioSec
        self.droppedAudioSec = droppedAudioSec
        self.recentLog = recentLog
    }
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

public struct LookupRequestPayload: Codable, Equatable, Sendable {
    public var id: Int
    /// 고른 단어
    public var selection: String
    /// 그 단어가 들어 있던 문장 (노트의 ‘들었던 문장’)
    public var sentence: String
    public init(id: Int, selection: String, sentence: String) {
        self.id = id
        self.selection = selection
        self.sentence = sentence
    }
}

/// Watch 결과 카드: 품사 + 핵심 뜻 1~2개 (PRD F3-5)
public struct LookupResultPayload: Codable, Equatable, Sendable {
    public struct Sense: Codable, Equatable, Sendable {
        public var definition: String
        public var korean: String?
        public init(definition: String, korean: String?) {
            self.definition = definition
            self.korean = korean
        }
    }
    public var id: Int
    public var headword: String
    public var partOfSpeech: String?
    public var senses: [Sense]
    /// "Oxford Learner's" 또는 "AI 풀이"
    public var source: String?
    /// 찾지 못했거나 오류가 난 경우 안내
    public var error: String?
    /// 노트에 저장됨
    public var saved: Bool
    /// 중국어 병음 (중국어 듣기 모드)
    public var pinyin: String?

    public init(id: Int, headword: String, partOfSpeech: String?, senses: [Sense], source: String?,
                error: String? = nil, saved: Bool = false, pinyin: String? = nil) {
        self.id = id
        self.headword = headword
        self.partOfSpeech = partOfSpeech
        self.senses = senses
        self.source = source
        self.error = error
        self.saved = saved
        self.pinyin = pinyin
    }

    /// 사전 결과 → Watch 카드 (앞쪽 뜻 2개, 각 120자 이내)
    public static func make(id: Int, entry: DictionaryEntry, saved: Bool = false) -> LookupResultPayload {
        let senses = entry.senses.prefix(2).map { sense -> Sense in
            // 중국어 사전은 뜻마다 품사가 있다 → "동사 · 포장하다"
            let text = sense.partOfSpeech.map { "\($0) · \(sense.definition)" } ?? sense.definition
            return Sense(definition: text.count > 120 ? String(text.prefix(119)) + "…" : text, korean: sense.korean)
        }
        return LookupResultPayload(id: id, headword: entry.headword, partOfSpeech: entry.partOfSpeech,
                                   senses: Array(senses), source: entry.source.label, saved: saved, pinyin: entry.pinyin)
    }
}

public struct LookupSavePayload: Codable, Equatable, Sendable {
    public var id: Int
    public init(id: Int) { self.id = id }
}
