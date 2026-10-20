import AVFoundation

/// iPhone 마이크 입력: iPhone의 녹음 버튼으로 녹음할 때 16kHz 청크를 내보낸다.
/// (잠금 상태 유지는 마이크가 아니라 `KeepAliveAudio`의 무음 재생으로 한다)
final class PhoneMicSource {
    private let engine = AVAudioEngine()
    private var chunker: PCMChunker?
    private var tapInstalled = false
    private(set) var isRunning = false
    /// (samples, captureTime) — 오디오 스레드에서 호출된다
    var onChunk: (([Int16], Double) -> Void)?

    static func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try session.setActive(true)
    }

    func start() throws {
        guard !isRunning else { return }
        do {
            try Self.configureSession()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else {
                throw NSError(domain: "ListenClear", code: 1, userInfo: [NSLocalizedDescriptionKey: "마이크를 사용할 수 없습니다."])
            }
            chunker = PCMChunker(inputFormat: format) { [weak self] samples in
                self?.onChunk?(samples, ProcessInfo.processInfo.systemUptime)
            }
            // 이전 시도에서 남은 탭이 있으면 지운다 (탭을 두 번 설치하면 AVAudioEngine이 앱을 종료시킨다)
            removeTap()
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.chunker?.append(buffer)
            }
            tapInstalled = true
            engine.prepare()
            try engine.start()
            isRunning = true
        } catch {
            // 실패하면 반쯤 켜진 상태를 모두 정리한다 (2026-10-19 앱 종료 원인)
            removeTap()
            engine.stop()
            chunker = nil
            isRunning = false
            throw error
        }
    }

    func stop() {
        removeTap()
        engine.stop()
        chunker = nil
        isRunning = false
    }

    private func removeTap() {
        guard tapInstalled else { return }
        engine.inputNode.removeTap(onBus: 0)
        tapInstalled = false
    }
}
