import Foundation

/// 최근 N개 측정값의 p50/p95 (지연 계측, TRD 5.5)
public struct LatencyStats: Sendable {
    public let capacity: Int
    public private(set) var values: [Double] = []

    public init(capacity: Int = 50) { self.capacity = capacity }

    public mutating func add(_ value: Double) {
        values.append(value)
        if values.count > capacity { values.removeFirst(values.count - capacity) }
    }

    public mutating func reset() { values.removeAll() }

    public var count: Int { values.count }
    public var p50: Double? { percentile(0.5) }
    public var p95: Double? { percentile(0.95) }

    public func percentile(_ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let rank = Int((p * Double(sorted.count - 1)).rounded())
        return sorted[min(max(rank, 0), sorted.count - 1)]
    }
}

public enum AudioLevel {
    /// Int16 PCM의 RMS를 dBFS로 (무음이면 -120)
    public static func rmsDBFS(_ samples: [Int16]) -> Double {
        guard !samples.isEmpty else { return -120 }
        var sum: Double = 0
        for s in samples {
            let v = Double(s) / 32768.0
            sum += v * v
        }
        let rms = (sum / Double(samples.count)).squareRoot()
        return rms > 0 ? max(-120, 20 * log10(rms)) : -120
    }
}

/// 발화 단위 통계 (개발자 메뉴, PRD F8-5)
public struct SegmentStats: Sendable {
    public var unitCount: Int
    public var averageDuration: Double
    public var averageWords: Double
    /// 말이 끝난 뒤 확정까지의 지연. 쉼·문장 끝·쉼표로 확정된 단위만 대상으로 한다
    /// (강제 분할은 말이 계속되는 중에 나누므로 이 지표에 섞으면 실제보다 크게 보인다).
    public var commitP50Ms: Double?
    public var commitP95Ms: Double?
    public var forcedSplitCount: Int
    public var reasonCounts: [CommitReason: Int]

    public init(units: [CommittedUnit]) {
        unitCount = units.count
        averageDuration = units.isEmpty ? 0 : units.map(\.duration).reduce(0, +) / Double(units.count)
        averageWords = units.isEmpty ? 0 : Double(units.map(\.words.count).reduce(0, +)) / Double(units.count)
        let natural = units.filter { [CommitReason.pause, .punctuation, .clause].contains($0.reason) }
        var stats = LatencyStats(capacity: max(natural.count, 1))
        natural.forEach { stats.add(Double($0.speechEndToCommitMs)) }
        forcedSplitCount = units.filter { $0.reason.isForcedSplit }.count
        commitP50Ms = stats.p50
        commitP95Ms = stats.p95
        reasonCounts = Dictionary(grouping: units, by: \.reason).mapValues(\.count)
    }
}

public enum SegmentLogCSV {
    public static let header = "index,start_sec,end_sec,duration_sec,words,reason,continues,speech_end_to_commit_ms,pause_sec,max_sec,max_words,text"

    public static func make(_ units: [CommittedUnit]) -> String {
        var lines = [header]
        for u in units {
            let text = "\"" + u.text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            lines.append([
                String(u.index),
                String(format: "%.2f", u.start),
                String(format: "%.2f", u.end),
                String(format: "%.2f", u.duration),
                String(u.words.count),
                u.reason.rawValue,
                u.continues ? "1" : "0",
                String(u.speechEndToCommitMs),
                String(u.config.pauseSec),
                String(u.config.maxSec),
                String(u.config.maxWords),
                text
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
