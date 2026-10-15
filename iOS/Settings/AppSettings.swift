import Foundation
import ListenCore

/// 사용자 설정 (UserDefaults 저장). API 키는 여기 두지 않고 KeychainStore에 둔다.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// Watch 대기 모드 (사용자가 켜 두면 앱을 다시 실행해도 유지)
    @Published var watchStandby: Bool { didSet { defaults.set(watchStandby, forKey: "watchStandby") } }
    @Published var engine: EngineKind { didSet { defaults.set(engine.rawValue, forKey: "engine") } }
    @Published var segmentPreset: SegmentPreset { didSet { defaults.set(segmentPreset.rawValue, forKey: "segmentPreset") } }
    @Published var customPauseSec: Double { didSet { defaults.set(customPauseSec, forKey: "customPauseSec") } }
    @Published var customMaxSec: Double { didSet { defaults.set(customMaxSec, forKey: "customMaxSec") } }
    @Published var customMaxWords: Int { didSet { defaults.set(customMaxWords, forKey: "customMaxWords") } }
    /// PRD F8-7: 확정 이유 배지 표시
    @Published var showCommitReason: Bool { didSet { defaults.set(showCommitReason, forKey: "showCommitReason") } }
    /// 무음 판정 임계값 (dBFS)
    @Published var silenceThresholdDB: Double { didSet { defaults.set(silenceThresholdDB, forKey: "silenceThresholdDB") } }
    /// 번역 엔진 (현재 DeepL만 사용 가능)
    @Published var translationEngine: TranslationEngine { didSet { defaults.set(translationEngine.rawValue, forKey: "translationEngine") } }
    /// AI 풀이(사전에 없는 표현)에 쓰는 Claude 모델
    @Published var claudeModel: ClaudeAPI.Model { didSet { defaults.set(claudeModel.rawValue, forKey: "claudeModel") } }
    /// 번역을 원문 아래에 표시
    @Published var showTranslation: Bool { didSet { defaults.set(showTranslation, forKey: "showTranslation") } }
    /// 클라우드 엔진 실패 시 온디바이스로 자동 전환
    @Published var autoFallback: Bool { didSet { defaults.set(autoFallback, forKey: "autoFallback") } }

    init() {
        defaults.register(defaults: [
            "watchStandby": false,
            "engine": EngineKind.deepgram.rawValue,
            "segmentPreset": SegmentPreset.balanced.rawValue,
            "customPauseSec": 2.0,
            "customMaxSec": 9.0,
            "customMaxWords": 26,
            "showCommitReason": true,
            "silenceThresholdDB": -45.0,
            "autoFallback": true,
            "translationEngine": TranslationEngine.deepl.rawValue,
            "showTranslation": true,
            "claudeModel": ClaudeAPI.Model.opus.rawValue
        ])
        watchStandby = defaults.bool(forKey: "watchStandby")
        engine = EngineKind(rawValue: defaults.string(forKey: "engine") ?? "") ?? .deepgram
        segmentPreset = SegmentPreset(rawValue: defaults.string(forKey: "segmentPreset") ?? "") ?? .balanced
        customPauseSec = defaults.double(forKey: "customPauseSec")
        customMaxSec = defaults.double(forKey: "customMaxSec")
        customMaxWords = defaults.integer(forKey: "customMaxWords")
        showCommitReason = defaults.bool(forKey: "showCommitReason")
        silenceThresholdDB = defaults.double(forKey: "silenceThresholdDB")
        autoFallback = defaults.bool(forKey: "autoFallback")
        translationEngine = TranslationEngine(rawValue: defaults.string(forKey: "translationEngine") ?? "") ?? .deepl
        showTranslation = defaults.bool(forKey: "showTranslation")
        claudeModel = ClaudeAPI.Model(rawValue: defaults.string(forKey: "claudeModel") ?? "") ?? .opus
    }

    var segmentConfig: SegmentPolicyConfig {
        SegmentPolicyConfig.preset(segmentPreset, custom: SegmentPolicyConfig(
            pauseSec: customPauseSec, maxSec: customMaxSec, maxWords: customMaxWords))
    }
}
