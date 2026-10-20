import AVFoundation

/// iPhone이 잠겨 있거나 앱이 백그라운드에 있어도 실행을 유지하기 위한 **무음 재생**.
///
/// 이전에는 iPhone 마이크를 켜 두는 방식이었는데, iOS는 백그라운드에서 마이크 녹음을 새로 시작하는 것을
/// 허용하지 않는다(2026-10-19 실측: Watch 요청으로 앱이 백그라운드에서 깨어났을 때 avfaudio 오류 2003329396).
/// 그 결과 앱이 곧 일시정지되어 Watch와 연결이 끊겼다.
/// 다른 앱 소리와 섞이는(mixWithOthers) 재생 세션은 백그라운드에서도 시작할 수 있으므로,
/// Watch 대기 모드·Watch 녹음 중에는 소리 없는 오디오를 계속 재생해 앱이 살아 있게 한다.
/// (다른 앱의 음악·통화를 끊지 않으며, 실제 스피커로 나가는 소리는 없다)
final class KeepAliveAudio {
    private var engine: AVAudioEngine?
    private(set) var isRunning = false
    /// 켜져 있어야 하는 상태인지 (오디오가 중단됐다가 끝나면 이 값을 보고 다시 켠다)
    private var wanted = false
    private var observers: [NSObjectProtocol] = []
    /// 진단·안내용 사건 (메인 스레드)
    var onEvent: ((String) -> Void)?

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                self.teardown()
            } else if self.wanted {
                // 전화·Siri 등이 끝나면 다시 켠다
                try? self.start()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.teardown()
            if self.wanted { try? self.start() }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func start() throws {
        wanted = true
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)

        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        // 0만 내보내는 소리 원천
        let silence = AVAudioSourceNode(format: format) { _, _, _, bufferList in
            for buffer in UnsafeMutableAudioBufferListPointer(bufferList) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
        engine.attach(silence)
        engine.connect(silence, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            engine.stop()
            throw error
        }
        self.engine = engine
        isRunning = true
        onEvent?("무음 유지 시작")
    }

    func stop() {
        wanted = false
        teardown()
    }

    private func teardown() {
        guard let engine else { isRunning = false; return }
        engine.stop()
        self.engine = nil
        isRunning = false
    }
}
