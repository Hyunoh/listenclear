import Foundation
import ListenCore

/// 사용자 설정 (UserDefaults 저장). API 키는 여기 두지 않고 KeychainStore에 둔다.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var inputSource: InputSource { didSet { defaults.set(inputSource.rawValue, forKey: "inputSource") } }
    @Published var engine: EngineKind { didSet { defaults.set(engine.rawValue, forKey: "engine") } }
    @Published var segmentPreset: SegmentPreset { didSet { defaults.set(segmentPreset.rawValue, forKey: "segmentPreset") } }
    @Published var customPauseSec: Double { didSet { defaults.set(customPauseSec, forKey: "customPauseSec") } }
    @Published var customMaxSec: Double { didSet { defaults.set(customMaxSec, forKey: "customMaxSec") } }
    @Published var customMaxWords: Int { didSet { defaults.set(customMaxWords, forKey: "customMaxWords") } }
    /// PRD F8-7: 확정 이유 배지 표시
    @Published var showCommitReason: Bool { didSet { defaults.set(showCommitReason, forKey: "showCommitReason") } }
    /// 개발자: 지연·발화 통계 표시
    @Published var showDiagnostics: Bool { didSet { defaults.set(showDiagnostics, forKey: "showDiagnostics") } }
    /// 무음 판정 임계값 (dBFS)
    @Published var silenceThresholdDB: Double { didSet { defaults.set(silenceThresholdDB, forKey: "silenceThresholdDB") } }
    /// 클라우드 엔진 실패 시 온디바이스로 자동 전환
    @Published var autoFallback: Bool { didSet { defaults.set(autoFallback, forKey: "autoFallback") } }

    init() {
        defaults.register(defaults: [
            "inputSource": InputSource.watch.rawValue,
            "engine": EngineKind.deepgram.rawValue,
            "segmentPreset": SegmentPreset.balanced.rawValue,
            "customPauseSec": 0.8,
            "customMaxSec": 9.0,
            "customMaxWords": 26,
            "showCommitReason": true,
            "showDiagnostics": true,
            "silenceThresholdDB": -45.0,
            "autoFallback": true
        ])
        inputSource = InputSource(rawValue: defaults.string(forKey: "inputSource") ?? "") ?? .watch
        engine = EngineKind(rawValue: defaults.string(forKey: "engine") ?? "") ?? .deepgram
        segmentPreset = SegmentPreset(rawValue: defaults.string(forKey: "segmentPreset") ?? "") ?? .balanced
        customPauseSec = defaults.double(forKey: "customPauseSec")
        customMaxSec = defaults.double(forKey: "customMaxSec")
        customMaxWords = defaults.integer(forKey: "customMaxWords")
        showCommitReason = defaults.bool(forKey: "showCommitReason")
        showDiagnostics = defaults.bool(forKey: "showDiagnostics")
        silenceThresholdDB = defaults.double(forKey: "silenceThresholdDB")
        autoFallback = defaults.bool(forKey: "autoFallback")
    }

    var segmentConfig: SegmentPolicyConfig {
        SegmentPolicyConfig.preset(segmentPreset, custom: SegmentPolicyConfig(
            pauseSec: customPauseSec, maxSec: customMaxSec, maxWords: customMaxWords))
    }
}
