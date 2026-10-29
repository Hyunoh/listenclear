import Foundation
import ListenCore

/// 현재 엔진을 관리하고, 세션 도중 전환·자동 폴백을 처리한다 (PRD F2).
@MainActor
final class EngineRouter {
    private(set) var current: TranscriptionEngine?
    /// 엔진 시작·전환 중에 들어온 오디오. 시작이 끝나면 순서대로 넣어 타임라인이 어긋나지 않게 한다.
    private var backlog: [[Int16]] = []
    private var isStarting = false
    private let maxBacklogChunks = 600   // 100ms × 600 = 60초
    var onEvent: ((EngineEvent) -> Void)?
    /// 엔진이 바뀌거나 폴백했을 때 사용자에게 보여줄 안내
    var onNotice: ((String) -> Void)?
    var onEngineChanged: ((EngineKind) -> Void)?
    /// 듣기 언어 (세션을 시작할 때 AppModel이 정한다)
    var language: ListeningLanguage = .english

    func makeEngine(_ kind: EngineKind) throws -> TranscriptionEngine {
        switch kind {
        case .apple:
            return AppleSpeechEngine(language: language)
        case .deepgram:
            guard let key = KeychainStore.get(.deepgram) else { throw EngineError.missingAPIKey("Deepgram") }
            return DeepgramEngine(apiKey: key, language: language)
        case .openai:
            throw EngineError.unsupported("OpenAI 실시간 전사는 Phase 1에서 지원합니다.")
        }
    }

    /// 요청한 엔진으로 시작하고, 실패하면 다른 엔진으로 자동 전환한다.
    /// Deepgram 실패 → Apple 온디바이스, Apple 실패 → Deepgram(키가 있을 때). 녹음은 되는데 글이 안 나오는 상황을 막는다.
    func start(_ kind: EngineKind, timelineOffset: Double, allowFallback: Bool) async {
        isStarting = true
        defer {
            isStarting = false
            backlog.removeAll()
        }
        do {
            try await startEngine(kind, timelineOffset: timelineOffset)
        } catch {
            let reason = error.localizedDescription
            guard allowFallback, let other = fallback(for: kind) else {
                onNotice?(reason)
                return
            }
            do {
                try await startEngine(other, timelineOffset: timelineOffset)
                // 원인이 다음 안내에 덮여 보이지 않던 문제(2026-10-20) → 원인과 전환을 한 문장으로 알린다
                onNotice?("\(kind.label) 엔진을 시작하지 못해 \(other.label) 엔진으로 전환했습니다. (원인: \(reason))")
            } catch {
                onNotice?("인식 엔진을 시작하지 못했습니다: \(error.localizedDescription)")
            }
        }
    }

    private func fallback(for kind: EngineKind) -> EngineKind? {
        switch kind {
        case .apple: return KeychainStore.get(.deepgram) == nil ? nil : .deepgram
        case .deepgram, .openai: return .apple
        }
    }

    func switchTo(_ kind: EngineKind, timelineOffset: Double, allowFallback: Bool) async {
        isStarting = true   // 이전 엔진을 닫는 동안 들어오는 오디오도 새 엔진용으로 모아 둔다
        await stop()
        await start(kind, timelineOffset: timelineOffset, allowFallback: allowFallback)
    }

    func feed(_ samples: [Int16]) {
        if let current {
            current.feed(samples)
        } else if isStarting, backlog.count < maxBacklogChunks {
            backlog.append(samples)
        }
    }

    func stop() async {
        guard let engine = current else { return }
        current = nil
        await engine.finish()
    }

    private func startEngine(_ kind: EngineKind, timelineOffset: Double) async throws {
        let engine = try makeEngine(kind)
        engine.onEvent = { [weak self] event in
            Task { @MainActor in self?.onEvent?(event) }
        }
        if let apple = engine as? AppleSpeechEngine {
            apple.onStatus = { [weak self] text in
                Task { @MainActor in self?.onNotice?(text) }
            }
        }
        try await engine.start(timelineOffset: timelineOffset)
        backlog.forEach { engine.feed($0) }
        backlog.removeAll()
        current = engine
        onEngineChanged?(kind)
    }
}
