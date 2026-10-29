import Foundation
import ListenCore

/// 사용자 설정 (UserDefaults 저장). API 키는 여기 두지 않고 KeychainStore에 둔다.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// Watch 대기 모드 (사용자가 켜 두면 앱을 다시 실행해도 유지)
    @Published var watchStandby: Bool { didSet { defaults.set(watchStandby, forKey: "watchStandby") } }
    /// Watch 앱을 열면 바로 녹음 (컴플리케이션·제어 센터·앱 아이콘, 손목 들기는 제외). Watch에 전달해 저장한다.
    @Published var watchAutoRecord: Bool { didSet { defaults.set(watchAutoRecord, forKey: "watchAutoRecord") } }
    /// 듣기 언어 (영어/중국어). 녹음을 시작할 때의 값으로 그 세션을 처리한다 (2026-10-29)
    @Published var listeningLanguage: ListeningLanguage {
        didSet { defaults.set(listeningLanguage.rawValue, forKey: "listeningLanguage") }
    }
    @Published var engine: EngineKind { didSet { defaults.set(engine.rawValue, forKey: "engine") } }
    @Published var segmentPreset: SegmentPreset { didSet { defaults.set(segmentPreset.rawValue, forKey: "segmentPreset") } }
    @Published var customPauseSec: Double { didSet { defaults.set(customPauseSec, forKey: "customPauseSec") } }
    @Published var customMaxSec: Double { didSet { defaults.set(customMaxSec, forKey: "customMaxSec") } }
    @Published var customMaxWords: Int { didSet { defaults.set(customMaxWords, forKey: "customMaxWords") } }
    /// 무음 판정 임계값 (dBFS)
    @Published var silenceThresholdDB: Double { didSet { defaults.set(silenceThresholdDB, forKey: "silenceThresholdDB") } }
    /// 번역 엔진 (현재 DeepL만 사용 가능)
    @Published var translationEngine: TranslationEngine { didSet { defaults.set(translationEngine.rawValue, forKey: "translationEngine") } }
    /// AI 풀이(사전에 없는 표현)에 쓰는 Claude 모델
    @Published var claudeModel: ClaudeAPI.Model { didSet { defaults.set(claudeModel.rawValue, forKey: "claudeModel") } }
    /// 번역 켜짐 (켜져 있으면 끌 때까지 모든 문장을 번역해 원문 아래에 표시, iPhone·Watch 연동)
    @Published var translateOn: Bool { didSet { defaults.set(translateOn, forKey: "translateOn") } }
    /// 클라우드 엔진 실패 시 온디바이스로 자동 전환
    @Published var autoFallback: Bool { didSet { defaults.set(autoFallback, forKey: "autoFallback") } }

    init() {
        defaults.register(defaults: [
            "watchStandby": false,
            "watchAutoRecord": false,
            "listeningLanguage": ListeningLanguage.english.rawValue,
            "engine": EngineKind.deepgram.rawValue,
            "segmentPreset": SegmentPreset.balanced.rawValue,
            "customPauseSec": 2.0,
            "customMaxSec": 9.0,
            "customMaxWords": 26,
            "silenceThresholdDB": -45.0,
            "autoFallback": true,
            "translationEngine": TranslationEngine.deepl.rawValue,
            "translateOn": false,
            "claudeModel": ClaudeAPI.Model.opus.rawValue
        ])
        watchStandby = defaults.bool(forKey: "watchStandby")
        watchAutoRecord = defaults.bool(forKey: "watchAutoRecord")
        listeningLanguage = ListeningLanguage(rawValue: defaults.string(forKey: "listeningLanguage") ?? "") ?? .english
        engine = EngineKind(rawValue: defaults.string(forKey: "engine") ?? "") ?? .deepgram
        segmentPreset = SegmentPreset(rawValue: defaults.string(forKey: "segmentPreset") ?? "") ?? .balanced
        customPauseSec = defaults.double(forKey: "customPauseSec")
        customMaxSec = defaults.double(forKey: "customMaxSec")
        customMaxWords = defaults.integer(forKey: "customMaxWords")
        silenceThresholdDB = defaults.double(forKey: "silenceThresholdDB")
        autoFallback = defaults.bool(forKey: "autoFallback")
        translationEngine = TranslationEngine(rawValue: defaults.string(forKey: "translationEngine") ?? "") ?? .deepl
        translateOn = defaults.bool(forKey: "translateOn")
        claudeModel = ClaudeAPI.Model(rawValue: defaults.string(forKey: "claudeModel") ?? "") ?? .opus
    }

    var segmentConfig: SegmentPolicyConfig { segmentConfig(for: listeningLanguage) }

    /// 언어별 발화 구분 기준 (영어는 지금까지와 같고, 중국어는 글자 수 기준 프리셋)
    func segmentConfig(for language: ListeningLanguage) -> SegmentPolicyConfig {
        SegmentPolicyConfig.preset(segmentPreset, custom: SegmentPolicyConfig(
            pauseSec: customPauseSec, maxSec: customMaxSec, maxWords: customMaxWords), language: language)
    }
}
