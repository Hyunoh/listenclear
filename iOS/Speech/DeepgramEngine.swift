import Foundation
import ListenCore

/// Deepgram 실시간 스트리밍 (TRD 5.3). 단어별 타임스탬프를 사용하고,
/// 발화 단위 확정은 엔진이 아니라 앱의 SegmentPolicy가 한다(엔진 endpointing은 짧게 둔다).
final class DeepgramEngine: NSObject, TranscriptionEngine {
    let kind: EngineKind = .deepgram
    var onEvent: ((EngineEvent) -> Void)?

    private let apiKey: String
    private let language: ListeningLanguage
    private var task: URLSessionWebSocketTask?
    private lazy var session = URLSession(configuration: .default)
    private var offset: Double = 0
    private var keepAliveTimer: Timer?
    private var finished = false
    private var closedContinuation: CheckedContinuation<Void, Never>?

    init(apiKey: String, language: ListeningLanguage = .english) {
        self.apiKey = apiKey
        self.language = language
    }

    /// 듣기 언어만 다르고 나머지 설정은 같다 (중국어: `language=zh`, Nova-3 보통화 간체)
    static func query(language: ListeningLanguage) -> [URLQueryItem] { [
        .init(name: "model", value: "nova-3"),
        .init(name: "language", value: language.deepgramCode),
        .init(name: "encoding", value: "linear16"),
        .init(name: "sample_rate", value: "16000"),
        .init(name: "channels", value: "1"),
        .init(name: "interim_results", value: "true"),
        .init(name: "smart_format", value: "true"),
        .init(name: "punctuate", value: "true"),
        .init(name: "endpointing", value: "300"),
        .init(name: "vad_events", value: "true")
    ] }

    func start(timelineOffset: Double) async throws {
        offset = timelineOffset
        var components = URLComponents(string: "wss://api.deepgram.com/v1/listen")!
        components.queryItems = Self.query(language: language)
        var request = URLRequest(url: components.url!)
        request.setValue("Token \(apiKey)", forHTTPHeaderField: "Authorization")
        let task = session.webSocketTask(with: request)
        self.task = task
        task.resume()
        receiveLoop()
        await MainActor.run {
            self.keepAliveTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                self?.sendText("{\"type\":\"KeepAlive\"}")
            }
        }
    }

    func feed(_ samples: [Int16]) {
        guard !finished, let task else { return }
        task.send(.data(samples.littleEndianData)) { [weak self] error in
            if let error, self?.finished == false {
                self?.onEvent?(.error("Deepgram 전송 오류: \(error.localizedDescription)"))
            }
        }
    }

    func finish() async {
        guard !finished else { return }
        finished = true
        await MainActor.run { keepAliveTimer?.invalidate() }
        sendText("{\"type\":\"CloseStream\"}")
        // 마지막 결과를 최대 1.5초 기다린 뒤 닫는다
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            closeLock.lock()
            closedContinuation = cont
            closeLock.unlock()
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.resumeClosed()
            }
        }
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }

    private let closeLock = NSLock()

    private func resumeClosed() {
        closeLock.lock()
        let cont = closedContinuation
        closedContinuation = nil
        closeLock.unlock()
        cont?.resume()
    }

    private func sendText(_ text: String) {
        task?.send(.string(text)) { _ in }
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(.string(let text)):
                self.handle(Data(text.utf8))
                self.receiveLoop()
            case .success(.data(let data)):
                self.handle(data)
                self.receiveLoop()
            case .success:
                self.receiveLoop()
            case .failure(let error):
                if self.finished {
                    self.resumeClosed()
                } else {
                    self.onEvent?(.error("Deepgram 연결 끊김: \(error.localizedDescription)"))
                }
            }
        }
    }

    // MARK: - 응답 파싱

    struct Response: Decodable {
        struct Channel: Decodable { let alternatives: [Alternative] }
        struct Alternative: Decodable {
            let transcript: String
            let words: [Word]?
        }
        struct Word: Decodable {
            let word: String
            let start: Double
            let end: Double
            let punctuated_word: String?
        }
        let type: String?
        let is_final: Bool?
        let start: Double?
        let duration: Double?
        let channel: Channel?
    }

    private func handle(_ data: Data) {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return }
        if response.type == "Metadata", finished { resumeClosed(); return }
        guard response.type == nil || response.type == "Results",
              let alternative = response.channel?.alternatives.first else { return }
        let words = (alternative.words ?? []).map {
            TimedWord(text: $0.punctuated_word ?? $0.word, start: $0.start + offset, end: $0.end + offset)
        }
        let audioEnd = offset + (response.start ?? 0) + (response.duration ?? 0)
        if response.is_final == true {
            onEvent?(.final(words, audioEnd: audioEnd))
        } else {
            onEvent?(.interim(words, audioEnd: audioEnd))
        }
    }
}
