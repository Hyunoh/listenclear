import AVFoundation
import ListenCore

/// Watch 마이크 캡처 → 16kHz Int16 100ms 청크 (TRD 4.1).
/// WKBackgroundModes(audio) + 활성 녹음 세션으로 손목을 내려도 녹음을 유지하는지 Phase 0에서 검증한다.
final class WatchMicCapture {
    private let engine = AVAudioEngine()
    private var chunker: PCMChunker?
    private var seq: UInt32 = 0
    private(set) var isRunning = false
    /// 오디오 스레드에서 호출된다
    var onChunk: ((AudioChunk) -> Void)?

    func start() throws {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default, options: [])
        try session.setActive(true)

        seq = 0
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
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        chunker = nil
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}
