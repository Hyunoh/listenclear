import Foundation

/// 다시 듣기에서 재생할 구간 계산 (PRD F6).
public enum PlaybackRange {
    /// 재생 목록의 한 항목 (발화 단위 하나)
    public struct Item: Equatable, Sendable {
        public var index: Int
        public var start: Double
        public var end: Double
        /// 마지막 단어가 . ? ! 로 끝나는지
        public var endsSentence: Bool

        public init(index: Int, start: Double, end: Double, endsSentence: Bool) {
            self.index = index
            self.start = start
            self.end = end
            self.endsSentence = endsSentence
        }
    }

    /// 이 시간 이상 떨어진 단위는 같은 문장으로 묶지 않는다
    public static let sentenceGapSec = 1.5
    /// 문장 하나로 묶을 최대 단위 수 (문장부호가 없는 긴 말이 통째로 묶이는 것 방지)
    public static let maxUnitsPerSentence = 6

    /// `position`의 단위가 속한 문장(앞뒤로 이어진 단위들)의 위치 범위.
    /// 앞 단위가 문장부호로 끝나지 않았고 시간 간격이 짧으면 같은 문장으로 본다.
    public static func sentence(around position: Int, in items: [Item]) -> ClosedRange<Int> {
        guard items.indices.contains(position) else { return position...position }
        func joined(_ a: Int, _ b: Int) -> Bool {
            !items[a].endsSentence && items[b].start - items[a].end < sentenceGapSec
        }
        var lo = position, hi = position
        while lo > 0, hi - lo + 1 < maxUnitsPerSentence, joined(lo - 1, lo) { lo -= 1 }
        while hi < items.count - 1, hi - lo + 1 < maxUnitsPerSentence, joined(hi, hi + 1) { hi += 1 }
        return lo...hi
    }

    /// 실제 재생 시작·끝. 단어 시각이 첫 소리·끝 소리를 자르는 경우가 있어 앞뒤로 여유를 둔다.
    public static func padded(_ range: ClosedRange<Int>, in items: [Item],
                              leadIn: Double, tail: Double, duration: Double?) -> (start: Double, end: Double) {
        let start = max(0, items[range.lowerBound].start - leadIn)
        var end = items[range.upperBound].end + tail
        if let duration { end = min(end, duration) }
        return (start, max(start, end))
    }
}

/// 다시 듣기 음량 보정. Watch 마이크로 녹음한 소리는 작게 들리므로 구간마다 음량을 맞춘다.
public enum PlaybackGain {
    /// 목표 음량 (RMS, -18 dBFS)
    public static let targetRMS: Float = 0.126
    /// 최대 증폭 (약 +24 dB)
    public static let maxGain: Float = 16
    /// 이 이상은 부드럽게 눌러 찢어지는 소리를 막는다
    public static let knee: Float = 0.7

    /// 구간 전체의 RMS로 증폭 배율을 정한다. 이미 충분히 크면 1(그대로).
    public static func gain(for samples: UnsafeBufferPointer<Float>) -> Float {
        guard !samples.isEmpty else { return 1 }
        var sum: Float = 0
        for x in samples { sum += x * x }
        let rms = (sum / Float(samples.count)).squareRoot()
        guard rms > 1e-5 else { return 1 }
        return min(maxGain, max(1, targetRMS / rms))
    }

    /// 증폭 후 knee를 넘는 부분은 tanh 곡선으로 눌러 1을 넘지 않게 한다
    public static func limit(_ x: Float) -> Float {
        let a = abs(x)
        guard a > knee else { return x }
        let room = 1 - knee
        let y = knee + room * Float(tanh(Double((a - knee) / room)))
        return x < 0 ? -y : y
    }

    /// 버퍼를 제자리에서 보정한다. 적용한 배율을 돌려준다.
    @discardableResult
    public static func normalize(_ samples: UnsafeMutableBufferPointer<Float>) -> Float {
        let g = gain(for: UnsafeBufferPointer(samples))
        guard g > 1 else { return 1 }
        for i in samples.indices { samples[i] = limit(samples[i] * g) }
        return g
    }
}
