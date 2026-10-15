import Foundation
import SwiftUI
import ListenCore

/// Watch 앱 상태. 녹음은 Watch에서 하고, 인식·확정은 iPhone이 해서 결과 스냅샷을 보내 준다.
///
/// 녹음 중 화면이 어두워지거나 시스템이 앱을 잠시 멈추거나 다시 실행해도
/// "녹음 중이어야 한다"는 상태를 저장해 두었다가, 앱이 다시 활성화되면 자동으로 이어서 녹음한다.
@MainActor
final class WatchModel: ObservableObject {
    private let connectivity = WatchSessionManager()
    private let mic = WatchMicCapture()
    private let screenKeeper = ScreenKeeper()
    private let defaults = UserDefaults.standard

    @Published private(set) var isRecording = false
    @Published private(set) var engine: EngineKind = .deepgram
    @Published private(set) var units: [TranscriptPayload.Unit] = []
    @Published private(set) var interim = ""
    @Published var notice: String?
    @Published private(set) var phoneReachable = false
    @Published private(set) var startedAt: Date?
    /// 종단 지연: Watch 캡처 → iPhone 인식 → Watch 화면 반영 (같은 Watch 시계로 측정, 화면에는 표시하지 않음)
    @Published private(set) var endToEnd = LatencyStats()
    @Published private(set) var sendFailures = 0
    @Published private(set) var linkStatus = ""
    /// 진단 기록: 앱 시작·화면 상태 변화·녹음 중단 원인 (최근 8개, 앱을 다시 실행해도 유지)
    @Published private(set) var eventLog: [String] = []

    private var pingTimer: Timer?

    private enum Key {
        static let shouldRecord = "watch.shouldRecord"
        static let startedAt = "watch.recordStartedAt"
        static let eventLog = "watch.eventLog"
    }

    init() {
        eventLog = defaults.stringArray(forKey: Key.eventLog) ?? []
        connectivity.onMessage = { [weak self] message in self?.handle(message) }
        connectivity.onReachabilityChange = { [weak self] reachable in
            guard let self else { return }
            if self.phoneReachable != reachable { self.log(reachable ? "iPhone 연결됨" : "iPhone 연결 끊김") }
            if reachable { self.connectivity.flushAudio() }
            self.phoneReachable = reachable
            self.linkStatus = self.connectivity.statusText
        }
        // 오디오 스레드에서 바로 전송 대기열에 넣는다 (메인 스레드를 거치는 지연을 피한다)
        let connectivity = self.connectivity
        mic.onChunk = { chunk in connectivity.enqueueAudio(chunk) }
        connectivity.onAudioSendError = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.sendFailures += 1
                if [1, 50, 300].contains(self.sendFailures) {
                    self.log("오디오 전송 실패 \(self.sendFailures)회")
                }
            }
        }
        connectivity.onAudioDropped = { [weak self] count in
            Task { @MainActor in self?.log("보관 한도(60초) 초과로 오디오 \(count)개 버림") }
        }
        connectivity.onBacklogFlushed = { [weak self] count in
            Task { @MainActor in self?.log("끊긴 동안 보관한 오디오 \(count)개 전송") }
        }
        mic.onEvent = { [weak self] text in self?.log(text) }
        mic.onInterruptionEnded = { [weak self] in self?.resumeIfNeeded(reason: "오디오 중단 후") }
        screenKeeper.onNotice = { [weak self] text in
            DispatchQueue.main.async { self?.notice = text }
        }
        screenKeeper.onEvent = { [weak self] text in
            DispatchQueue.main.async { self?.log(text) }
        }
        connectivity.activate()

        if defaults.bool(forKey: Key.shouldRecord) {
            log("녹음 중이던 앱이 다시 실행됨")
        } else {
            log("앱 시작")
        }
    }

    // MARK: - 화면 상태 변화

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            log("화면 활성")
            resumeIfNeeded(reason: "화면 활성화 후")
        case .inactive:
            log("화면 비활성(어두워짐)")
        case .background:
            log("백그라운드 전환")
        @unknown default:
            break
        }
    }

    /// 녹음 중이어야 하는데 마이크가 멈춰 있으면 다시 시작한다.
    private func resumeIfNeeded(reason: String) {
        guard defaults.bool(forKey: Key.shouldRecord), !mic.isRunning else { return }
        // 오래전에 끊긴 녹음(2시간 이상)은 이어가지 않는다
        if let started = defaults.object(forKey: Key.startedAt) as? Date, Date().timeIntervalSince(started) > 2 * 3600 {
            defaults.set(false, forKey: Key.shouldRecord)
            return
        }
        do {
            try mic.start(resetSequence: false)
        } catch {
            log("녹음 재개 실패: \(error.localizedDescription)")
            notice = "녹음을 이어가지 못했습니다. 녹음 버튼을 다시 눌러 주세요."
            return
        }
        isRecording = true
        startedAt = defaults.object(forKey: Key.startedAt) as? Date ?? Date()
        screenKeeper.begin()
        startPing()
        // iPhone이 이미 녹음 중이면 무시하고, 멈춰 있으면 새로 시작한다
        connectivity.send(.sessionStart(SessionStartPayload(inputSource: .watch)))
        log("녹음 자동 재개 (\(reason))")
    }

    // MARK: - 녹음 제어

    func toggleRecording() {
        isRecording ? stop() : start()
    }

    func start() {
        guard !isRecording else { return }
        linkStatus = connectivity.statusText
        guard connectivity.isReachable else {
            notice = "iPhone ListenClear 앱과 통신할 수 없습니다. iPhone에서 ListenClear를 한 번 열어 둔 뒤 다시 눌러 주세요. (\(linkStatus))"
            return
        }
        do {
            try mic.start()
        } catch {
            notice = "마이크를 시작하지 못했습니다: \(error.localizedDescription)"
            return
        }
        notice = nil
        units = []
        interim = ""
        endToEnd.reset()
        sendFailures = 0
        isRecording = true
        let now = Date()
        startedAt = now
        defaults.set(true, forKey: Key.shouldRecord)
        defaults.set(now, forKey: Key.startedAt)
        screenKeeper.begin()
        log("녹음 시작")
        connectivity.sendConfirmed(.sessionStart(SessionStartPayload(inputSource: .watch))) { [weak self] error in
            guard let self, let error else { return }
            // iPhone이 시작 명령을 받지 못했으면 녹음을 멈추고 원인을 보여 준다
            self.endLocalRecording(reason: "iPhone이 시작 명령을 받지 못함")
            self.notice = error
        }
        startPing()
    }

    func stop() {
        endLocalRecording(reason: "사용자가 정지")
        connectivity.send(.sessionStop)
    }

    /// Watch 쪽 녹음 상태만 정리한다 (iPhone에 알리지 않음)
    private func endLocalRecording(reason: String) {
        mic.stop()
        connectivity.clearAudioBacklog()
        screenKeeper.end()
        isRecording = false
        startedAt = nil
        pingTimer?.invalidate()
        defaults.set(false, forKey: Key.shouldRecord)
        log("녹음 종료: \(reason)")
    }

    func cycleEngine() {
        let next: EngineKind = engine == .deepgram ? .apple : .deepgram
        engine = next
        connectivity.send(.engineSet(EngineSetPayload(engine: next)))
    }

    /// 번역 버튼. 번역 기능(Phase 4)이 붙기 전까지는 안내만 한다.
    func translateTapped() {
        notice = "문장별 한국어 번역은 Phase 4에서 제공됩니다. (DeepL API 키 필요)"
    }

    private func startPing() {
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.connectivity.send(.ping(PingPayload(t: ProcessInfo.processInfo.systemUptime)))
            }
        }
    }

    private func log(_ text: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        eventLog.append("\(f.string(from: Date())) \(text)")
        if eventLog.count > 8 { eventLog.removeFirst(eventLog.count - 8) }
        defaults.set(eventLog, forKey: Key.eventLog)
    }

    private func handle(_ message: WCMessage) {
        switch message {
        case .transcript(let payload):
            units = payload.units
            interim = payload.interim
            if let echo = payload.echoCaptureTime {
                endToEnd.add((ProcessInfo.processInfo.systemUptime - echo) * 1000)
            }
        case .sessionState(let state):
            engine = state.engine
            if let text = state.notice { notice = text }
            // iPhone에서 세션을 멈췄으면 Watch 녹음도 멈춘다
            if !state.isRecording, isRecording, mic.isRunning {
                endLocalRecording(reason: "iPhone에서 세션 종료")
            }
        default:
            break
        }
    }
}
