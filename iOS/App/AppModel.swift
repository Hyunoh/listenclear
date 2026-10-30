import Foundation
import Combine
import ListenCore

/// iPhone 앱의 중심: 오디오 입력(Watch 또는 iPhone) → 인식 엔진 → 발화 단위 확정 → 화면·Watch 전송.
@MainActor
final class AppModel: ObservableObject {
    let settings = AppSettings()
    let connectivity = PhoneSessionManager()
    /// 문장 구간 재생 (기록 상세·녹음을 마친 실시간 화면에서 사용)
    let player = SegmentPlayer()
    /// 한국어 번역 (버튼을 눌렀을 때만, PRD F6)
    let translator: TranslationService
    /// 사전 조회 (Oxford → AI 풀이, PRD F3)와 노트 (F3-1)
    let dictionary: DictionaryService
    let notes = NoteStore()
    private let router = EngineRouter()
    private let phoneMic = PhoneMicSource()
    /// 잠금·백그라운드에서도 앱을 살려 두는 무음 재생 (Watch 대기 모드·Watch 녹음 중)
    private let keepAlive = KeepAliveAudio()
    private var policy = SegmentPolicy()
    private var writer: AudioFileWriter?
    private var cancellables: Set<AnyCancellable> = []

    // MARK: 화면 상태
    @Published private(set) var isRecording = false
    @Published private(set) var isFinishing = false
    /// Watch 대기 모드: iPhone 오디오 세션을 유지해 잠금 상태에서도 Watch 명령을 받을 수 있게 한다
    @Published private(set) var standby = false
    @Published private(set) var activeEngine: EngineKind?
    @Published private(set) var currentSource: InputSource = .watch
    @Published private(set) var units: [CommittedUnit] = []
    @Published private(set) var openText = ""
    @Published var notice: String?
    @Published private(set) var watchReachable = false
    @Published private(set) var watchStatus = "확인 중…"
    @Published private(set) var timeline: Double = 0
    @Published private(set) var engineLatency = LatencyStats()
    @Published private(set) var lastCSV: URL?
    /// 방금 마친 세션의 오디오. 실시간 화면에서 문장을 누르면 이 파일의 해당 구간을 재생한다.
    @Published private(set) var lastAudioURL: URL?
    /// 발화 단위 번호 → 한국어 번역 (현재·방금 마친 세션)
    @Published private(set) var translations: [Int: String] = [:]
    @Published private(set) var isTranslating = false
    /// 연속 번역 (Watch의 번역 버튼으로 켜고 끈다): 켜져 있으면 새로 확정되는 문장을 모두 자동 번역한다
    @Published private(set) var autoTranslate = false   // init에서 settings.translateOn으로 복원
    @Published private(set) var droppedChunks = 0
    /// Watch가 5초마다 보내는 상태: 화면 유지 방식, 늦게 보낸 오디오, 최근 사건 기록 (설정 > 진단에 표시)
    @Published private(set) var watchDiagnostics: WatchStatusPayload?
    /// 지금(또는 마지막) 세션의 듣기 언어. 녹음을 시작할 때 설정값으로 정하고, 녹음 중에는 바뀌지 않는다.
    @Published private(set) var sessionLanguage: ListeningLanguage = .english

    // MARK: 내부 상태
    private var sessionID: String?
    private var samplesReceived = 0
    private var lastSeq: UInt32?
    private var silentSince: Double?
    private var chunkLog: [(timelineEnd: Double, captureTime: Double, receivedAt: Double)] = []
    private var lastEcho: Double?
    /// 마지막으로 처리한 Watch 녹음 시작 요청 번호 (상태 메시지에 되돌려 준다)
    private var lastStartRequestID: String?
    /// 엔진이 처리를 마친 오디오의 끝 시각(세션 타임라인). 이 시각까지 새 단어가 없으면 말이 없던 구간이다.
    private var engineHeardUntil: Double = 0
    private var lastWatchSend: Double = 0
    private var watchSendScheduled = false
    /// Watch에서 찾은 단어 (id → 사전 결과·들었던 문장), ‘저장’ 요청에 쓴다
    private var watchLookups: [Int: (entry: DictionaryEntry, sentence: String)] = [:]
    /// 번역 요청을 보낸 뒤 결과를 기다리는 단위 (중복 요청 방지)
    private var translatingIDs: Set<Int> = []

    var segmentStats: SegmentStats { SegmentStats(units: units) }

    /// 지금(또는 방금) 녹음한 세션 (노트에 ‘들었던 세션’으로 기록)
    var currentSessionID: String? { sessionID }

    /// 앱 전체에서 하나만 쓴다 (백그라운드 실행 시에도 바로 만들어지도록 AppLaunchDelegate가 먼저 부른다)
    static let shared = AppModel()

    init() {
        let translator = TranslationService()
        self.translator = translator
        dictionary = DictionaryService(translator: translator)
        KeychainStore.importBundledKeys()
        connectivity.onMessage = { [weak self] message in self?.handle(message) }
        connectivity.onAudio = { [weak self] chunk, receivedAt in self?.receiveWatchChunk(chunk, receivedAt: receivedAt) }
        connectivity.onStatusChange = { [weak self] text in self?.watchStatus = text }
        connectivity.onReachabilityChange = { [weak self] reachable in
            self?.watchReachable = reachable
            if reachable { self?.sendState() }
        }
        connectivity.activate()

        // Watch 대기 모드처럼 iPhone 오디오 세션이 이미 켜져 있으면 그대로 두고 재생한다
        player.isAudioSessionShared = { [weak self] in
            guard let self else { return false }
            return self.phoneMic.isRunning || self.keepAlive.isRunning
        }

        router.onEvent = { [weak self] event in self?.handleEngine(event) }
        router.onNotice = { [weak self] text in self?.notice = text; self?.sendState() }
        router.onEngineChanged = { [weak self] kind in self?.activeEngine = kind; self?.sendState() }

        phoneMic.onChunk = { [weak self] samples, captureTime in
            Task { @MainActor in self?.receivePhoneChunk(samples, captureTime: captureTime) }
        }

        // 발화 구분 설정이 바뀌면 다음 단위부터 적용 (PRD F1-11)
        settings.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.policy.setConfig(self.settings.segmentConfig(for: self.sessionLanguage))
                }
            }
            .store(in: &cancellables)

        let settings = self.settings
        dictionary.claudeModel = { settings.claudeModel }

        // 지난번 번역 켜짐 상태를 복원한다
        autoTranslate = settings.translateOn
        sessionLanguage = settings.listeningLanguage

        // 지난번에 켜 두었던 Watch 대기 모드를 다시 켠다
        if settings.watchStandby { setStandby(true, remember: false) }
    }

    // MARK: - 세션 제어

    func startSession(source: InputSource) {
        guard !isRecording, !isFinishing else { return }
        currentSource = source
        notice = nil
        units = []
        openText = ""
        samplesReceived = 0
        timeline = 0
        lastSeq = nil
        silentSince = nil
        chunkLog = []
        lastEcho = nil
        engineHeardUntil = 0
        droppedChunks = 0
        if source == .watch { watchDiagnostics = nil }
        engineLatency.reset()
        lastCSV = nil
        lastAudioURL = nil
        translations = [:]
        translatingIDs = []
        player.stop()
        // 듣기 언어는 녹음을 시작할 때의 설정으로 이 세션 전체를 처리한다
        sessionLanguage = settings.listeningLanguage
        router.language = sessionLanguage
        policy = SegmentPolicy(config: settings.segmentConfig(for: sessionLanguage), language: sessionLanguage)

        let id = SessionArchive.newSessionID()
        sessionID = id
        SessionArchive.saveLanguage(sessionLanguage, id: id)
        writer = try? AudioFileWriter(url: SessionArchive.audioURL(for: id))

        if source == .phone {
            // iPhone 마이크로 녹음 (마이크가 켜져 있는 동안은 그 자체로 앱이 유지된다)
            keepAlive.stop()
            do {
                try phoneMic.start()
            } catch {
                notice = "iPhone 마이크를 시작하지 못했습니다: \(error.localizedDescription)"
                updateKeepAlive()
                sendState()
                return
            }
        } else {
            // Watch 마이크로 녹음: iPhone은 무음 재생으로 백그라운드·잠금 상태에서도 계속 실행한다
            phoneMic.stop()
            startKeepAlive()
        }

        isRecording = true
        sendState()
        let engine = settings.engine
        let fallback = settings.autoFallback
        Task { await router.start(engine, timelineOffset: 0, allowFallback: fallback) }
    }

    func stopSession() {
        guard isRecording else { return }
        isRecording = false
        isFinishing = true
        phoneMic.stop()
        // 마지막 결과를 받는 동안에도 앱이 멈추지 않게 유지하고, 끝난 뒤 대기 모드가 아니면 끈다
        startKeepAlive()
        sendState()
        Task {
            await router.stop()   // 마지막 결과를 받은 뒤 닫힌다
            let flushed = policy.flush(now: timeline)
            units += flushed
            if autoTranslate, !flushed.isEmpty { translate(ids: flushed.map(\.index)) }
            openText = ""
            writer = nil
            if let id = sessionID {
                lastCSV = SessionArchive.saveCSV(units, id: id)
                lastAudioURL = SessionArchive.audioURL(for: id)
            }
            isFinishing = false
            activeEngine = nil
            updateKeepAlive()
            sendTranscript()
            sendState()
        }
    }

    /// iPhone의 녹음 버튼: iPhone 마이크로 녹음한다.
    /// (Watch의 녹음 버튼을 누르면 Watch가 sessionStart(.watch)를 보내 Watch 마이크로 녹음한다)
    func toggleRecording() {
        isRecording ? stopSession() : startSession(source: .phone)
    }

    /// 녹음 중 다른 기기에서 녹음 시작을 누르면, 세션을 끊지 않고 입력 마이크만 바꾼다
    private func switchSource(to source: InputSource) {
        guard isRecording, currentSource != source else { return }
        currentSource = source
        lastSeq = nil   // Watch는 새 녹음마다 청크 번호를 0부터 보낸다
        silentSince = nil
        if source == .phone {
            keepAlive.stop()
            do {
                try phoneMic.start()
            } catch {
                notice = "iPhone 마이크로 바꾸지 못했습니다: \(error.localizedDescription)"
                currentSource = .watch
                startKeepAlive()
            }
        } else {
            phoneMic.stop()
            startKeepAlive()
        }
        sendState()
    }

    /// Watch 대기 모드 켜기/끄기. 사용자가 고른 값은 저장해 두었다가 앱을 다시 실행하면 그대로 적용한다.
    /// - remember: false이면 저장하지 않는다 (앱 시작 시 저장된 값을 적용할 때)
    func setStandby(_ on: Bool, remember: Bool = true) {
        if remember { settings.watchStandby = on }
        standby = on
        updateKeepAlive()
        if on && !keepAlive.isRunning && !phoneMic.isRunning {
            // 실패해도 앱은 계속 쓸 수 있다 (다음에 앱을 열거나 Watch에서 녹음을 시작하면 다시 시도)
            notice = "대기 모드를 켜지 못했습니다. iPhone에서 앱을 연 상태로 다시 켜 주세요."
        }
    }

    /// 무음 유지가 필요한 상황(대기 모드, Watch 녹음 중·마무리 중)이면 켜고, 아니면 끈다
    private func updateKeepAlive() {
        let needed = standby || ((isRecording || isFinishing) && currentSource == .watch)
        if needed && !phoneMic.isRunning {
            startKeepAlive()
        } else if !needed {
            keepAlive.stop()
        }
    }

    private func startKeepAlive() {
        guard !keepAlive.isRunning else { return }
        do {
            try keepAlive.start()
        } catch {
            // 앱이 화면에 떠 있으면 녹음은 그대로 진행된다. 잠금 상태 유지만 못 하므로 안내한다.
            notice = "iPhone 잠금 상태 유지를 시작하지 못했습니다(\(error.localizedDescription)). iPhone에서 앱을 열어 두면 녹음은 계속됩니다."
        }
    }

    /// Phase 0에서는 Apple ↔ Deepgram 사이를 전환한다 (OpenAI는 Phase 1)
    func cycleEngine() {
        let options: [EngineKind] = [.apple, .deepgram]
        let current = activeEngine ?? settings.engine
        let next = options[((options.firstIndex(of: current) ?? 0) + 1) % options.count]
        switchEngine(next)
    }

    func switchEngine(_ kind: EngineKind) {
        settings.engine = kind
        guard isRecording else { sendState(); return }
        let offset = timeline
        let fallback = settings.autoFallback
        Task { await router.switchTo(kind, timelineOffset: offset, allowFallback: fallback) }
    }

    // MARK: - 오디오 입력

    private func receiveWatchChunk(_ chunk: AudioChunk, receivedAt: Double) {
        guard isRecording, currentSource == .watch else { return }
        if let last = lastSeq {
            if chunk.seq > last + 1 {
                // 유실된 청크는 무음으로 채워 타임라인을 보존한다
                let missing = Int(chunk.seq - last - 1)
                droppedChunks += missing
                let fill = [Int16](repeating: 0, count: min(missing, 50) * chunk.samples.count)
                ingest(fill, captureTime: chunk.captureTime, receivedAt: receivedAt)
            } else if chunk.seq <= last {
                // 번호가 0이면 Watch가 새로 시작한 것, 아니면 늦게·중복으로 도착한 청크라 버린다
                guard chunk.seq == 0 else { return }
                lastSeq = nil
            }
        }
        lastSeq = chunk.seq
        ingest(chunk.samples, captureTime: chunk.captureTime, receivedAt: receivedAt)
    }

    private func receivePhoneChunk(_ samples: [Int16], captureTime: Double) {
        guard isRecording, currentSource == .phone else { return }
        ingest(samples, captureTime: captureTime, receivedAt: captureTime)
    }

    private func ingest(_ samples: [Int16], captureTime: Double, receivedAt: Double) {
        let chunkStart = Double(samplesReceived) / AudioChunk.sampleRate
        samplesReceived += samples.count
        timeline = Double(samplesReceived) / AudioChunk.sampleRate

        writer?.write(samples)
        router.feed(samples)

        if AudioLevel.rmsDBFS(samples) < settings.silenceThresholdDB {
            if silentSince == nil { silentSince = chunkStart }
        } else {
            silentSince = nil
        }

        chunkLog.append((timeline, captureTime, receivedAt))
        if chunkLog.count > 600 { chunkLog.removeFirst(chunkLog.count - 600) }
        evaluate()
    }

    // MARK: - 엔진 결과

    private func handleEngine(_ event: EngineEvent) {
        guard isRecording || isFinishing else { return }
        switch event {
        case .final(let words, let audioEnd):
            policy.appendFinal(words)
            engineHeardUntil = max(engineHeardUntil, audioEnd)
            noteLatency(audioEnd: audioEnd)
        case .interim(let words, let audioEnd):
            policy.setInterim(words)
            engineHeardUntil = max(engineHeardUntil, audioEnd)
            noteLatency(audioEnd: audioEnd)
        case .error(let message):
            notice = message
            if isRecording, settings.autoFallback, activeEngine != .apple {
                let offset = timeline
                Task {
                    await router.switchTo(.apple, timelineOffset: offset, allowFallback: false)
                    notice = "\(message) → Apple 온디바이스로 전환했습니다."
                }
            }
        }
        evaluate()
    }

    /// 결과가 반영한 오디오의 끝을 포함하는 청크를 찾아, iPhone 내부 지연을 기록하고
    /// 그 청크의 Watch 캡처 시각을 Watch에 되돌려 보낸다(종단 지연 계측, TRD 5.5).
    private func noteLatency(audioEnd: Double) {
        guard let entry = chunkLog.last(where: { $0.timelineEnd <= audioEnd + 0.05 }) else { return }
        engineLatency.add((ProcessInfo.processInfo.systemUptime - entry.receivedAt) * 1000)
        if currentSource == .watch { lastEcho = entry.captureTime }
    }

    private func evaluate() {
        var committed: [CommittedUnit] = []
        // ① 엔진 기준 쉼: 엔진이 오디오를 처리했는데 마지막 단어 뒤로 새 단어가 없으면 말이 없던 구간이다.
        //    스피커 재생·주변 소음처럼 음량만으로는 쉼을 알 수 없는 환경에서도 동작한다.
        if let lastEnd = policy.openWords.last?.end, engineHeardUntil - lastEnd >= 0.15 {
            committed += policy.evaluate(now: engineHeardUntil, silentSince: lastEnd)
        }
        // ② 음량 기준 쉼(조용한 환경에서 더 빠름) + 최대 길이 강제 분할
        //    엔진 응답이 늦을 때 아직 도착하지 않은 단어를 ‘쉼’으로 잘못 보지 않도록 엔진 처리 위치도 함께 넘긴다
        committed += policy.evaluate(now: timeline, silentSince: silentSince, engineHeardUntil: engineHeardUntil)
        if !committed.isEmpty {
            units += committed
            if autoTranslate { translate(ids: committed.map(\.index)) }
        }
        openText = policy.openWords.map(\.text).joined(separator: sessionLanguage.separator)
        scheduleWatchUpdate()
    }

    // MARK: - 번역 (PRD F6)

    /// 아직 번역하지 않은 단위를 번역한다. ids가 nil이면 전체.
    /// 녹음 중이어도 지금까지 확정된 단위만 번역하고, 이후 단위는 다시 누를 때 번역한다(버튼을 눌렀을 때만 번역).
    func translate(ids: [Int]? = nil) {
        let wanted = ids.map { Set($0) }
        let targets = units.filter {
            (wanted?.contains($0.index) ?? true) && translations[$0.index] == nil && !translatingIDs.contains($0.index)
        }
        guard !targets.isEmpty else {
            sendTranscript()   // 이미 번역된 단위면 Watch에 다시 보내 준다
            return
        }
        let targetIDs = targets.map(\.index)
        translatingIDs.formUnion(targetIDs)
        isTranslating = true
        let texts = targets.map(\.text)
        // 번역 대상 바로 앞의 문장들을 문맥으로 함께 보낸다 (조각 번역이 어색해지지 않게)
        let firstPosition = units.firstIndex { $0.index == targetIDs[0] } ?? 0
        let leading = units[max(0, firstPosition - 3)..<firstPosition].map(\.text).joined(separator: sessionLanguage.separator)
        let sessionAtRequest = sessionID
        let source = sessionLanguage.deeplSourceCode
        Task {
            do {
                let results = try await translator.translate(texts, leadingContext: leading, source: source)
                // 그사이 새 녹음을 시작했으면 결과를 버린다
                if sessionID == sessionAtRequest {
                    for (id, text) in zip(targetIDs, results) { translations[id] = text }
                    if let id = sessionID { SessionArchive.saveTranslations(translations, id: id) }
                }
            } catch {
                notice = error.localizedDescription
                // 키 문제·한도 초과처럼 다시 해도 안 되는 오류면 연속 번역을 멈춘다
                if let failure = error as? TranslationError, !failure.isRetryable {
                    autoTranslate = false
                    settings.translateOn = false
                }
                sendState()
            }
            translatingIDs.subtract(targetIDs)
            isTranslating = !translatingIDs.isEmpty
            sendTranscript()
        }
    }

    /// 번역 켜기/끄기 (iPhone 버튼·Watch 버튼·설정 공용, 양쪽 연동).
    /// 켜면 지금까지의 문장 중 번역 안 된 것을 모두 번역하고, 끌 때까지 새로 확정되는 문장을 모두 번역한다.
    /// 상태는 저장되어 앱을 다시 실행해도 유지되고, Watch에도 알려 같은 상태로 맞춘다.
    func setAutoTranslate(_ on: Bool) {
        let changed = autoTranslate != on
        autoTranslate = on
        settings.translateOn = on
        if on { translate(ids: units.map(\.index)) }
        if changed { sendState() } else if on { sendTranscript() }
    }

    /// 듣기 언어를 바꾼다 (실시간 화면의 EN/中 버튼·설정 공용). 녹음 중에는 바꿀 수 없다 → false.
    /// 바꾼 언어는 다음 녹음부터 적용되고, Watch에도 알린다.
    @discardableResult
    func setListeningLanguage(_ language: ListeningLanguage) -> Bool {
        guard !isRecording, !isFinishing else {
            notice = "녹음 중에는 듣기 언어를 바꿀 수 없습니다. 녹음을 멈춘 뒤 바꿔 주세요."
            return false
        }
        settings.listeningLanguage = language
        sendState()
        return true
    }

    /// ‘Watch 앱을 열면 바로 녹음’ 설정을 바꾸고 Watch에 알린다 (Watch가 꺼져 있으면 다음 연결 때 전달)
    func setWatchAutoRecord(_ on: Bool) {
        settings.watchAutoRecord = on
        sendState()
    }

    // MARK: - Watch 단어 조회 (PRD F3-2, F3-5)

    /// Watch가 고른 단어를 사전에서 찾아 품사·핵심 뜻 1~2개를 돌려준다
    private func lookupForWatch(_ request: LookupRequestPayload) {
        Task {
            // 중국어 세션: 네이버 중국어사전(없으면 DeepL 뜻·병음)
            if sessionLanguage == .mandarin {
                let found = await dictionary.lookupChinese(request.selection)
                watchLookups[request.id] = (found.entry, request.sentence)
                if watchLookups.count > 20 { watchLookups.removeValue(forKey: watchLookups.keys.min()!) }
                connectivity.send(.lookupResult(.make(id: request.id, entry: found.entry)))
                return
            }
            let result = await dictionary.lookup(request.selection, sentence: request.sentence)
            let reply: LookupResultPayload
            if let entry = result.entry {
                watchLookups[request.id] = (entry, request.sentence)
                if watchLookups.count > 20 { watchLookups.removeValue(forKey: watchLookups.keys.min()!) }
                reply = .make(id: request.id, entry: entry)
            } else {
                reply = LookupResultPayload(id: request.id, headword: result.query, partOfSpeech: nil, senses: [],
                                            source: nil, error: "사전에서 찾지 못했습니다.")
            }
            connectivity.send(.lookupResult(reply))
        }
    }

    /// Watch에서 ‘저장’을 누르면 첫 번째 뜻을 노트에 저장한다 (동의어·반의어도 함께)
    private func saveWatchLookup(_ id: Int) {
        guard let found = watchLookups[id], let sense = found.entry.senses.first else { return }
        if found.entry.source.isChinese {
            // 중국어: 동의어·반의어 없이 뜻 1~3개를 함께 저장 (퀴즈에는 나오지 않음)
            notes.add(NoteItem.mandarin(found.entry, heardSentence: found.sentence, sessionID: sessionID))
            connectivity.send(.lookupResult(.make(id: id, entry: found.entry, saved: true)))
            return
        }
        Task {
            let material = await dictionary.thesaurus(found.entry.headword)?.quizMaterial
            notes.add(NoteItem(expression: found.entry.headword, partOfSpeech: found.entry.partOfSpeech,
                               definition: sense.definition, korean: sense.korean, example: sense.examples.first,
                               heardSentence: found.sentence, source: found.entry.source, sessionID: sessionID,
                               quiz: material))
            connectivity.send(.lookupResult(.make(id: id, entry: found.entry, saved: true)))
        }
    }

    var hasUntranslatedUnits: Bool {
        units.contains { translations[$0.index] == nil }
    }

    // MARK: - Watch 전송

    private func scheduleWatchUpdate() {
        let now = ProcessInfo.processInfo.systemUptime
        let interval = 0.12
        if now - lastWatchSend >= interval {
            sendTranscript()
        } else if !watchSendScheduled {
            watchSendScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
                self?.watchSendScheduled = false
                self?.sendTranscript()
            }
        }
    }

    private func sendTranscript() {
        lastWatchSend = ProcessInfo.processInfo.systemUptime
        let recent = units.suffix(8).map {
            TranscriptPayload.Unit(id: $0.index, text: $0.text, reason: $0.reason.rawValue, continues: $0.continues,
                                   translation: translations[$0.index])
        }
        connectivity.send(.transcript(TranscriptPayload(units: recent, interim: openText, echoCaptureTime: lastEcho)))
    }

    private func sendState() {
        let state = WCMessage.sessionState(SessionStatePayload(
            isRecording: isRecording,
            engine: activeEngine ?? settings.engine,
            inputSource: currentSource,
            preset: settings.segmentPreset.rawValue,
            notice: notice,
            translateMode: autoTranslate,
            autoRecordOnOpen: settings.watchAutoRecord,
            startRequestID: lastStartRequestID,
            // 녹음 중이면 그 세션의 언어, 아니면 다음 녹음에 쓸 설정값
            listeningLanguage: (isRecording || isFinishing) ? sessionLanguage : settings.listeningLanguage
        ))
        connectivity.send(state)
        connectivity.updateContext(state)
    }

    private func handle(_ message: WCMessage) {
        switch message {
        case .sessionStart(let payload):
            // 이 요청을 처리한 뒤의 상태임을 Watch가 알 수 있게 번호를 기억해 상태 메시지에 싣는다 (RecordingSync)
            if let id = payload.requestID { lastStartRequestID = id }
            if isRecording {
                switchSource(to: payload.inputSource)
            } else {
                startSession(source: payload.inputSource)
            }
        case .sessionStop:
            stopSession()
        case .engineSet(let payload):
            switchEngine(payload.engine)
        case .translateRequest(let payload):
            translate(ids: payload.ids)
        case .translateMode(let payload):
            setAutoTranslate(payload.on)
        case .lookupRequest(let payload):
            lookupForWatch(payload)
        case .lookupSave(let payload):
            saveWatchLookup(payload.id)
        case .watchStatus(let payload):
            watchDiagnostics = payload
        default:
            break
        }
    }
}
