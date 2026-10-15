import AVFoundation

/// 세션 오디오를 m4a(AAC, 16kHz mono)로 저장한다.
/// 파일의 시간축이 세션 타임라인(누적 샘플 수 / 16000)과 같아서 문장별 구간 재생에 그대로 쓸 수 있다.
final class AudioFileWriter {
    private let file: AVAudioFile
    let url: URL

    init(url: URL) throws {
        self.url = url
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000
        ]
        file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
    }

    func write(_ samples: [Int16]) {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: PCMChunker.targetFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.int16ChannelData else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            channel[0].update(from: src.baseAddress!, count: samples.count)
        }
        try? file.write(from: buffer)
    }
}
