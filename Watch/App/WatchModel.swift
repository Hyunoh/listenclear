import Foundation
import SwiftUI
import WatchKit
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
    /// 연속 번역 (번역 버튼으로 켜고 끔): 켜져 있는 동안 모든 문장 아래에 한국어 번역을 보여 준다.
    /// 끌 때까지 유지되며, 앱을 다시 실행해도 기억한다.
    @Published private(set) var showTranslation = false
    /// 듣기 언어 (iPhone 설정을 따른다). 중국어면 단어 나누기·뜻 보기를 중국어 방식으로 한다.
    @Published private(set) var language: ListeningLanguage = .english
    /// 단어 뜻 찾기 (PRD F3-2): 지금 보고 있는 단어와 iPhone이 보내 준 결과
    @Published private(set) var lookup: WatchLookup?
    /// 이번 녹음의 화면 유지 방식 (대안 방식이면 위쪽 줄에 ⚠ 표시) 과 대안 방식을 쓰는 이유
    @Published private(set) var keeper: WatchKeeperMode = .none
    @Published private(set) var keeperDetail: String?

    /// 이번 녹음에서 iPhone에 바로 보내지 못하고 보관했다가 나중에 보낸 오디오 / 버린 오디오 (초, iPhone 진단 표시용)
    private var lateAudioSec: Double = 0
    private var droppedAudioSec: Double = 0

    private var pingTimer: Timer?
    private var quickStartObserver: NSObjectProtocol?
    /// 빠른 실행 신호를 받은 시각 (화면이 활성이 되면 녹음 시작, 20초 지나면 버림)
    private var quickStartAt: Date?
    /// 직전 화면 상태: 백그라운드 → 활성이면 앱을 새로 연 것, 비활성 → 활성이면 손목을 든 것
    private var lastPhase: ScenePhase = .background
    /// 이번 실행에서 ‘앱을 열었을 때’ 처리를 한 번이라도 했는지
    private var openHandled = false
    /// 지금 녹음의 시작 요청 번호. iPhone이 이 번호를 처리한 뒤 보낸 ‘녹음 중 아님’에만 Watch 녹음을 끈다 (RecordingSync)
    private var currentStartID: String?
    private var nextLookupID = 0
    private var lookupTimeout: Timer?

    private enum Key {
        static let shouldRecord = "watch.shouldRecord"
        static let startedAt = "watch.recordStartedAt"
        static let eventLog = "watch.eventLog"
        static let translateMode = "watch.translateMode"
        static let autoRecordOnOpen = "watch.autoRecordOnOpen"
        static let listeningLanguage = "watch.listeningLanguage"
    }

    init() {
        eventLog = defaults.stringArray(forKey: Key.eventLog) ?? []
        showTranslation = defaults.bool(forKey: Key.translateMode)
        language = ListeningLanguage(rawValue: defaults.string(forKey: Key.listeningLanguage) ?? "") ?? .english
        // 컴플리케이션·제어 센터 버튼으로 열린 신호는 모두 이 알림으로 모인다 (QuickStart)
        quickStartObserver = NotificationCenter.default.addObserver(forName: QuickStart.notification, object: nil,
                                                                    queue: .main) { [weak self] note in
            let source = note.userInfo?["source"] as? String ?? "알 수 없음"
            Task { @MainActor in self?.quickStartSignal(source) }
        }
        QuickStart.observeDarwin()
        connectivity.onMessage = { [weak self] message in self?.handle(message) }
        connectivity.onReachabilityChange = { [weak self] reachable in
            guard let self else { return }
            if self.phoneReachable != reachable { self.log(reachable ? "iPhone 연결됨" : "iPhone 연결 끊김") }
            if reachable {
                self.connectivity.flushAudio()
            }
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
            Task { @MainActor in
                guard let self else { return }
                let before = self.droppedAudioSec
                self.droppedAudioSec += Double(count) * Self.chunkSec
                // 100ms마다 불리므로 기록은 버린 양이 10초 늘 때마다 한 줄만 남긴다
                if Int(before / 10) != Int(self.droppedAudioSec / 10) || before == 0 {
                    self.log("보관 한도(60초) 초과로 오디오 버림 (누적 \(Self.seconds(self.droppedAudioSec)))")
                }
            }
        }
        connectivity.onBacklogFlushed = { [weak self] count in
            Task { @MainActor in
                guard let self else { return }
                self.lateAudioSec += Double(count) * Self.chunkSec
                self.log("끊긴 동안 보관한 오디오 \(count)개 전송")
                self.sendStatus()
            }
        }
        mic.onEvent = { [weak self] text in self?.log(text) }
        mic.onInterruptionEnded = { [weak self] in self?.resumeIfNeeded(reason: "오디오 중단 후") }
        screenKeeper.onNotice = { [weak self] text in
            DispatchQueue.main.async { self?.notice = text }
        }
        screenKeeper.onEvent = { [weak self] text in
            DispatchQueue.main.async { self?.log(text) }
        }
        screenKeeper.onModeChange = { [weak self] mode, detail in
            DispatchQueue.main.async {
                guard let self, self.isRecording else { return }
                self.keeper = mode
                self.keeperDetail = detail
                self.sendStatus()
            }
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
            // 백그라운드에서 돌아왔거나 이번 실행의 첫 활성화면 앱을 새로 연 것 (손목 들기는 비활성 → 활성)
            appOpened(fresh: lastPhase == .background || !openHandled)
        case .inactive:
            log("화면 비활성(어두워짐)")
        case .background:
            log("백그라운드 전환")
        @unknown default:
            break
        }
        lastPhase = phase
    }

    /// 첫 화면이 나타날 때 (처음 실행하면 화면 상태 변화 알림이 첫 활성화를 놓칠 수 있어 여기서도 확인한다)
    func viewAppeared() {
        guard !openHandled, appIsActive else { return }
        appOpened(fresh: true)
    }

    private var appIsActive: Bool { WKApplication.shared().applicationState == .active }

    /// 앱이 화면에 올라왔을 때: 빠른 실행 요청이 있거나, ‘앱을 열면 바로 녹음’이 켜져 있고 새로 연 것이면 녹음 시작
    private func appOpened(fresh: Bool) {
        openHandled = true
        consumeQuickStart()
        guard fresh, !isRecording, defaults.bool(forKey: Key.autoRecordOnOpen) else { return }
        log("앱을 열어 바로 녹음 시작")
        start()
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
        let startID = UUID().uuidString
        currentStartID = startID
        connectivity.send(.sessionStart(SessionStartPayload(inputSource: .watch, requestID: startID)))
        log("녹음 자동 재개 (\(reason))")
    }

    // MARK: - 녹음 제어

    // MARK: - 빠른 실행 (컴플리케이션·제어 센터 버튼)

    /// `listenclear://record`로 열렸을 때
    func openURL(_ url: URL) {
        guard QuickStart.matches(url) else { return }
        quickStartSignal("URL")
    }

    /// 컴플리케이션을 눌러 열렸을 때 (위젯 kind 이름의 활동)
    func continueActivity(_ activity: NSUserActivity) {
        guard QuickStart.matches(activity) else { return }
        quickStartSignal("컴플리케이션")
    }

    private func quickStartSignal(_ source: String) {
        log("빠른 실행 신호: \(source)")
        quickStartAt = Date()
        consumeQuickStart()
    }

    /// 빠른 실행 요청이 있으면 화면이 활성일 때 녹음을 시작한다 (이미 녹음 중이면 그대로 둔다)
    private func consumeQuickStart() {
        guard let at = quickStartAt else { return }
        guard Date().timeIntervalSince(at) < 20 else {
            quickStartAt = nil
            return
        }
        guard appIsActive else {
            // 앱이 아직 화면에 올라오는 중이면 잠시 뒤 다시 확인한다 (화면 상태 알림이 늦거나 오지 않는 경우 대비)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.consumeQuickStart() }
            return
        }
        quickStartAt = nil
        guard !isRecording else { return }
        log("빠른 실행으로 녹음 시작")
        start()
    }

    func toggleRecording() {
        isRecording ? stop() : start()
    }

    func start() {
        guard !isRecording else { return }
        linkStatus = connectivity.statusText
        // ‘통신 가능’ 표시는 늦게 바뀔 때가 있어 여기서 막지 않는다. 시작 요청을 보내 보고(필요하면 다시 시도),
        // 그동안의 소리는 최대 60초까지 보관했다가 iPhone이 응답하면 이어서 보낸다.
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
        keeper = .none
        keeperDetail = nil
        lateAudioSec = 0
        droppedAudioSec = 0
        isRecording = true
        let now = Date()
        startedAt = now
        defaults.set(true, forKey: Key.shouldRecord)
        defaults.set(now, forKey: Key.startedAt)
        screenKeeper.begin()
        log("녹음 시작")
        currentStartID = UUID().uuidString
        requestPhoneStart(attempt: 1)
        startPing()
    }

    /// iPhone에 녹음 시작을 알린다. iPhone 앱이 꺼져 있으면 이 메시지로 백그라운드에서 깨어나므로
    /// 첫 응답이 늦을 수 있어 2초 간격으로 세 번까지 시도한다.
    private func requestPhoneStart(attempt: Int) {
        let payload = SessionStartPayload(inputSource: .watch, requestID: currentStartID)
        connectivity.sendConfirmed(.sessionStart(payload)) { [weak self] error in
            guard let self, let error, self.isRecording else { return }
            if attempt < 3 {
                self.log("iPhone 응답 없음 → 다시 시도(\(attempt + 1)/3)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    guard let self, self.isRecording else { return }
                    self.requestPhoneStart(attempt: attempt + 1)
                }
                return
            }
            // 세 번 모두 실패하면 녹음을 멈추고 원인을 알려 준다
            self.endLocalRecording(reason: "iPhone이 시작 명령을 받지 못함")
            self.notice = self.connectivity.isReachable
                ? "iPhone 앱이 응답하지 않습니다. iPhone에서 ListenClear를 한 번 연 뒤 다시 눌러 주세요. (\(error))"
                : "iPhone과 연결되어 있지 않습니다. iPhone이 가까이 있고 블루투스·Wi-Fi가 켜져 있는지 확인해 주세요."
        }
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
        // 마지막 상태(이번 녹음의 화면 유지 방식·늦게 보낸 양)를 iPhone 진단에 남긴다
        sendStatus()
    }

    func cycleEngine() {
        let next: EngineKind = engine == .deepgram ? .apple : .deepgram
        engine = next
        connectivity.send(.engineSet(EngineSetPayload(engine: next)))
    }

    /// 번역 버튼 (PRD F6-1, F6-4): 번역을 켜고 끈다 (iPhone과 연동).
    /// 켜면 지금 보이는 문장과 앞으로 확정되는 모든 문장이 영어 원문 바로 아래에 한국어로 표시된다.
    func translateTapped() {
        showTranslation.toggle()
        defaults.set(showTranslation, forKey: Key.translateMode)
        log(showTranslation ? "연속 번역 켬" : "연속 번역 끔")
        if showTranslation && !connectivity.isReachable {
            notice = "iPhone과 연결되면 번역이 표시됩니다."
        }
        sendTranslateMode()
    }

    // MARK: - 단어 뜻 찾기 (PRD F3-2, F3-5)

    /// iPhone에 단어 뜻을 물어본다 (사전 조회는 iPhone이 한다)
    func lookUp(_ word: String, in sentence: String) {
        nextLookupID += 1
        lookup = WatchLookup(id: nextLookupID, word: word)
        guard connectivity.isReachable else {
            lookup?.error = "iPhone과 연결되어 있지 않아 찾을 수 없습니다."
            return
        }
        connectivity.send(.lookupRequest(LookupRequestPayload(id: nextLookupID, selection: word, sentence: sentence)))
        let id = nextLookupID
        lookupTimeout?.invalidate()
        lookupTimeout = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.lookup?.id == id, self.lookup?.result == nil else { return }
                self.lookup?.error = "iPhone에서 응답이 없습니다. 잠시 뒤 다시 시도해 주세요."
            }
        }
    }

    /// 찾은 단어를 노트에 저장 (iPhone 노트에 첫 번째 뜻으로 저장)
    func saveLookup() {
        guard let lookup, lookup.result != nil, !lookup.saving else { return }
        self.lookup?.saving = true
        connectivity.send(.lookupSave(LookupSavePayload(id: lookup.id)))
    }

    func closeLookup() {
        lookupTimeout?.invalidate()
        lookup = nil
    }

    private func sendTranslateMode() {
        connectivity.send(.translateMode(TranslateModePayload(on: showTranslation)))
    }

    private func startPing() {
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.connectivity.send(.ping(PingPayload(t: ProcessInfo.processInfo.systemUptime)))
                self?.sendStatus()
            }
        }
    }

    /// iPhone 설정 > 진단의 ‘Watch 상태’ (녹음 중 5초마다, 방식이 바뀔 때, 녹음을 마칠 때)
    private func sendStatus() {
        connectivity.send(.watchStatus(WatchStatusPayload(
            keeper: keeper, keeperDetail: keeperDetail,
            lateAudioSec: lateAudioSec, droppedAudioSec: droppedAudioSec,
            recentLog: eventLog
        )))
    }

    private static let chunkSec = 0.1
    private static func seconds(_ value: Double) -> String { String(format: "%.1f초", value) }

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
        case .lookupResult(let result):
            guard lookup?.id == result.id else { break }
            lookupTimeout?.invalidate()
            lookup?.result = result
            lookup?.saving = false
            if let error = result.error { lookup?.error = error }
        case .sessionState(let state):
            engine = state.engine
            // iPhone에서 번역을 켜거나 끄면 Watch도 같은 상태로 맞춘다 (연동)
            if let mode = state.translateMode, mode != showTranslation {
                showTranslation = mode
                defaults.set(mode, forKey: Key.translateMode)
                log(mode ? "번역 켬 (iPhone)" : "번역 끔 (iPhone)")
            }
            if let auto = state.autoRecordOnOpen { defaults.set(auto, forKey: Key.autoRecordOnOpen) }
            if let lang = state.listeningLanguage, lang != language {
                language = lang
                defaults.set(lang.rawValue, forKey: Key.listeningLanguage)
            }
            if let text = state.notice, text != notice { notice = text }
            // iPhone에서 세션을 멈췄으면 Watch 녹음도 멈춘다.
            // 단, 지난번 저장 상태나 iPhone이 이번 시작 요청을 처리하기 전의 상태는 무시한다 (빠른 실행 직후 꺼짐 방지)
            if !state.isRecording, isRecording, mic.isRunning {
                if RecordingSync.shouldStopWatch(stateIsRecording: state.isRecording,
                                                 stateStartID: state.startRequestID,
                                                 currentStartID: currentStartID) {
                    endLocalRecording(reason: "iPhone에서 세션 종료")
                } else {
                    // iPhone이 이번 녹음을 아직 모르는 상태 → 시작 요청을 다시 보낸다 (이미 시작했으면 iPhone이 무시)
                    log("이전 상태(녹음 중 아님) 무시, 시작 요청 다시 보냄")
                    connectivity.send(.sessionStart(SessionStartPayload(inputSource: .watch, requestID: currentStartID)))
                }
            }
        default:
            break
        }
    }
}

/// Watch 단어 뜻 찾기 상태
struct WatchLookup: Equatable {
    let id: Int
    let word: String
    var result: LookupResultPayload?
    var error: String?
    var saving = false
}
