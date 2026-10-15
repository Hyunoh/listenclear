import AVFoundation
import Speech
import ListenCore

/// Apple 온디바이스 인식 (iOS 26 SpeechAnalyzer + SpeechTranscriber, TRD 5.2).
/// 결과 텍스트의 audioTimeRange 속성으로 단어 시간을 얻는다.
final class AppleSpeechEngine: TranscriptionEngine {
    let kind: EngineKind = .apple
    var onEvent: ((EngineEvent) -> Void)?

    private var analyzer: SpeechAnalyzer?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var converter: AVAudioConverter?
    private var analyzerFormat: AVAudioFormat?
    private var offset: Double = 0

    func start(timelineOffset: Double) async throws {
        offset = timelineOffset

        let status = await withCheckedContinuation { (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard status == .authorized else {
            throw EngineError.failed("음성 인식 권한이 필요합니다. 설정 > 개인정보 보호 > 음성 인식에서 허용해 주세요.")
        }

        let transcriber = SpeechTranscriber(
            locale: Locale(identifier: "en-US"),
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )
        // 영어 인식 모델이 없으면 내려받는다 (최초 1회)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        if let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) {
            analyzerFormat = format
            if format != PCMChunker.targetFormat {
                converter = AVAudioConverter(from: PCMChunker.targetFormat, to: format)
            }
        }

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        inputContinuation = continuation

        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    self?.handle(text: result.text, isFinal: result.isFinal, range: result.range)
                }
            } catch {
                self?.onEvent?(.error("Apple 인식 오류: \(error.localizedDescription)"))
            }
        }
        try await analyzer.start(inputSequence: stream)
    }

    func feed(_ samples: [Int16]) {
        guard let continuation = inputContinuation,
              let buffer = Self.makeBuffer(samples) else { return }
        if let converter, let analyzerFormat {
            guard let converted = Self.convert(buffer, with: converter, to: analyzerFormat) else { return }
            continuation.yield(AnalyzerInput(buffer: converted))
        } else {
            continuation.yield(AnalyzerInput(buffer: buffer))
        }
    }

    func finish() async {
        inputContinuation?.finish()
        inputContinuation = nil
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        resultsTask?.cancel()
        analyzer = nil
    }

    // MARK: - 결과 → 단어

    private func handle(text: AttributedString, isFinal: Bool, range: CMTimeRange) {
        var words: [TimedWord] = []
        for run in text.runs {
            let piece = String(text[run.range].characters)
            if let timeRange = run.audioTimeRange {
                words += splitIntoWords(piece,
                                        start: timeRange.start.seconds + offset,
                                        end: timeRange.end.seconds + offset)
            } else if let last = words.last {
                // 시간 정보가 없는 조각(문장부호 등)은 앞 단어에 붙인다
                let trimmed = piece.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    if trimmed.contains(" ") {
                        words += splitIntoWords(trimmed, start: last.end, end: last.end)
                    } else {
                        words[words.count - 1].text += trimmed
                    }
                }
            }
        }
        let audioEnd = range.end.seconds + offset
        onEvent?(isFinal ? .final(words, audioEnd: audioEnd) : .interim(words, audioEnd: audioEnd))
    }

    // MARK: - 버퍼 변환

    private static func makeBuffer(_ samples: [Int16]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: PCMChunker.targetFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.int16ChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel[0].update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }

    private static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed { status.pointee = .noDataNow; return nil }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil ? output : nil
    }
}
