import Foundation
import ListenCore

/// Watch 앱 상태. 녹음은 Watch에서 하고, 인식·확정은 iPhone이 해서 결과 스냅샷을 보내 준다.
@MainActor
final class WatchModel: ObservableObject {
    private let connectivity = WatchSessionManager()
    private let mic = WatchMicCapture()
    private let screenKeeper = ScreenKeeper()

    @Published private(set) var isRecording = false
    @Published private(set) var engine: EngineKind = .deepgram
    @Published private(set) var units: [TranscriptPayload.Unit] = []
    @Published private(set) var interim = ""
    @Published var notice: String?
    @Published private(set) var phoneReachable = false
    @Published private(set) var startedAt: Date?
    /// 종단 지연: Watch 캡처 → iPhone 인식 → Watch 화면 반영 (같은 Watch 시계로 측정)
    @Published private(set) var endToEnd = LatencyStats()
    @Published private(set) var roundTripMs: Double?
    @Published private(set) var sendFailures = 0
    @Published private(set) var linkStatus = ""

    private var pingTimer: Timer?

    init() {
        connectivity.onMessage = { [weak self] message in self?.handle(message) }
        connectivity.onReachabilityChange = { [weak self] reachable in
            guard let self else { return }
            self.phoneReachable = reachable
            self.linkStatus = self.connectivity.statusText
        }
        // 오디오 스레드에서 바로 전송한다 (메인 스레드를 거치는 지연을 피한다)
        let connectivity = self.connectivity
        mic.onChunk = { [weak self] chunk in
            connectivity.sendAudio(chunk) {
                Task { @MainActor in self?.sendFailures += 1 }
            }
        }
        screenKeeper.onNotice = { [weak self] text in
            DispatchQueue.main.async { self?.notice = text }
        }
        connectivity.activate()
    }

    /// Watch 쪽 녹음 상태만 정리한다 (iPhone에 알리지 않음)
    private func endLocalRecording() {
        mic.stop()
        screenKeeper.end()
        isRecording = false
        startedAt = nil
        pingTimer?.invalidate()
    }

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
        startedAt = Date()
        screenKeeper.begin()
        connectivity.sendConfirmed(.sessionStart(SessionStartPayload(inputSource: .watch))) { [weak self] error in
            guard let self, let error else { return }
            // iPhone이 시작 명령을 받지 못했으면 녹음을 멈추고 원인을 보여 준다
            self.endLocalRecording()
            self.notice = error
        }
        startPing()
    }

    func stop() {
        endLocalRecording()
        connectivity.send(.sessionStop)
    }

    func cycleEngine() {
        let next: EngineKind = engine == .deepgram ? .apple : .deepgram
        engine = next
        connectivity.send(.engineSet(EngineSetPayload(engine: next)))
    }

    private func startPing() {
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.connectivity.send(.ping(PingPayload(t: ProcessInfo.processInfo.systemUptime)))
            }
        }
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
                endLocalRecording()
            }
        case .pong(let ping):
            roundTripMs = (ProcessInfo.processInfo.systemUptime - ping.t) * 1000
        default:
            break
        }
    }
}
