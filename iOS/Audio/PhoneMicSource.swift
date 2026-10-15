import AVFoundation

/// iPhone 마이크 입력.
/// - `.stream`: 입력 소스가 iPhone일 때 16kHz 청크를 내보낸다.
/// - `.keepAlive`: 입력 소스가 Watch일 때 오디오 세션을 활성 상태로 유지해
///   iPhone이 잠겨도 앱이 백그라운드에서 계속 실행되게 한다(TRD 4.3). 청크는 버린다.
final class PhoneMicSource {
    enum Mode { case stream, keepAlive }

    private let engine = AVAudioEngine()
    private var chunker: PCMChunker?
    private(set) var isRunning = false
    var mode: Mode = .keepAlive
    /// (samples, captureTime) — 오디오 스레드에서 호출된다
    var onChunk: (([Int16], Double) -> Void)?

    static func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try session.setActive(true)
    }

    func start() throws {
        guard !isRunning else { return }
        try Self.configureSession()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        chunker = PCMChunker(inputFormat: format) { [weak self] samples in
            guard let self, self.mode == .stream else { return }
            self.onChunk?(samples, ProcessInfo.processInfo.systemUptime)
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.chunker?.append(buffer)
        }
        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        chunker = nil
        isRunning = false
    }
}
