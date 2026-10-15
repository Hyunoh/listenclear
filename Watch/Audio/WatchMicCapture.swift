import AVFoundation
import ListenCore

/// Watch 마이크 캡처 → 16kHz Int16 100ms 청크 (TRD 4.1).
/// 백그라운드 오디오 모드 + 활성 녹음 세션으로 화면이 어두워져도 녹음을 유지한다.
/// 시스템이 오디오를 끊으면(전화·Siri 등) 알리고, 끝나면 다시 시작할 수 있게 한다.
final class WatchMicCapture {
    private let engine = AVAudioEngine()
    private var chunker: PCMChunker?
    private var seq: UInt32 = 0
    private(set) var isRunning = false
    /// 오디오 스레드에서 호출된다
    var onChunk: ((AudioChunk) -> Void)?
    /// 오디오 중단·재개 같은 사건 (메인 스레드에서 호출)
    var onEvent: ((String) -> Void)?
    /// 시스템 중단이 끝나 다시 시작해도 될 때 (메인 스레드에서 호출)
    var onInterruptionEnded: (() -> Void)?

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                self.onEvent?("시스템이 오디오를 중단함")
                self.teardown(deactivate: false)
            case .ended:
                self.onEvent?("오디오 중단 끝남")
                self.onInterruptionEnded?()
            @unknown default:
                break
            }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.isRunning else { return }
            self.onEvent?("오디오 장치 구성 변경 → 마이크 재시작")
            self.teardown(deactivate: false)
            try? self.start(resetSequence: false)
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// resetSequence: 새 녹음이면 true. 중단 후 재개할 때는 번호를 이어서 iPhone이 공백을 메우게 한다.
    func start(resetSequence: Bool = true) throws {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default, options: [])
        try session.setActive(true)

        if resetSequence { seq = 0 }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        chunker = PCMChunker(inputFormat: format) { [weak self] samples in
            guard let self else { return }
            let chunk = AudioChunk(seq: self.seq, captureTime: ProcessInfo.processInfo.systemUptime, samples: samples)
            self.seq &+= 1
            self.onChunk?(chunk)
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.chunker?.append(buffer)
        }
        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        teardown(deactivate: true)
    }

    private func teardown(deactivate: Bool) {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        chunker = nil
        isRunning = false
        if deactivate { try? AVAudioSession.sharedInstance().setActive(false) }
    }
}
