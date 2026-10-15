import Foundation
import ListenCore

/// 엔진이 보내는 결과. 시간은 모두 세션 타임라인(초)으로 변환해서 보낸다.
enum EngineEvent {
    /// 엔진이 확정한 단어 (이후 바뀌지 않음). audioEnd: 이 결과가 반영한 오디오의 끝 시각
    case final([TimedWord], audioEnd: Double)
    /// 아직 바뀔 수 있는 현재 가설 (이전 interim을 대체)
    case interim([TimedWord], audioEnd: Double)
    case error(String)
}

/// TRD 5.1 공통 인터페이스
protocol TranscriptionEngine: AnyObject {
    var kind: EngineKind { get }
    /// 임의 스레드에서 호출될 수 있다
    var onEvent: ((EngineEvent) -> Void)? { get set }
    /// timelineOffset: 이 엔진에 처음 넣는 오디오가 세션 타임라인에서 시작하는 시각
    func start(timelineOffset: Double) async throws
    /// 16kHz mono Int16
    func feed(_ samples: [Int16])
    func finish() async
}

enum EngineError: LocalizedError {
    case missingAPIKey(String)
    case unsupported(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let name): return "\(name) API 키가 없습니다. 설정에서 입력해 주세요."
        case .unsupported(let msg): return msg
        case .failed(let msg): return msg
        }
    }
}

extension Array where Element == Int16 {
    var littleEndianData: Data {
        var data = Data(capacity: count * 2)
        for s in self {
            var le = s.littleEndian
            Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }
}

/// 시간 범위가 있는 텍스트 조각을 단어로 나누고, 시간은 글자 수 비율로 나눈다.
func splitIntoWords(_ text: String, start: Double, end: Double) -> [TimedWord] {
    let parts = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    guard !parts.isEmpty else { return [] }
    let totalChars = Double(parts.reduce(0) { $0 + $1.count })
    var cursor = start
    return parts.map { part in
        let length = (end - start) * Double(part.count) / max(totalChars, 1)
        defer { cursor += length }
        return TimedWord(text: part, start: cursor, end: cursor + length)
    }
}
