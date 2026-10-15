import AVFoundation

/// 마이크 입력 버퍼(기기 기본 포맷)를 16kHz mono Int16으로 변환하고,
/// 정해진 길이(기본 100ms)의 청크로 잘라 내보낸다. iPhone·Watch 공용.
final class PCMChunker {
    static let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!

    private let converter: AVAudioConverter
    private let chunkSamples: Int
    private var pending: [Int16] = []
    private let onChunk: ([Int16]) -> Void

    init?(inputFormat: AVAudioFormat, chunkDuration: Double = 0.1, onChunk: @escaping ([Int16]) -> Void) {
        guard let converter = AVAudioConverter(from: inputFormat, to: Self.targetFormat) else { return nil }
        self.converter = converter
        self.chunkSamples = Int(16_000 * chunkDuration)
        self.onChunk = onChunk
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        let ratio = Self.targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = output.int16ChannelData else { return }
        pending.append(contentsOf: UnsafeBufferPointer(start: channel[0], count: Int(output.frameLength)))

        while pending.count >= chunkSamples {
            onChunk(Array(pending.prefix(chunkSamples)))
            pending.removeFirst(chunkSamples)
        }
    }

    func reset() {
        pending.removeAll()
        converter.reset()
    }
}
