import Foundation

/// 기록 상세 화면의 문단 묶기 (2026-10-20).
/// 잘게 확정된 발화 단위를 대화 흐름이 보이도록 문단으로 묶는다.
/// - 앞 단위 끝과 다음 단위 시작 사이가 `gapSec` 이상 쉬었으면 새 문단
/// - 한 문단이 `softMaxUnits`개 이상이면 문장부호(. ? !)로 끝난 곳에서 나눈다
/// - 문장부호가 없어도 `hardMaxUnits`개가 되면 나눈다 (끝없이 긴 문단 방지)
public enum ParagraphGrouping {
    public static let gapSec = 2.0
    public static let softMaxUnits = 8
    public static let hardMaxUnits = 12

    /// 문단마다 단위 위치 범위 (`items`의 위치 기준, 빈 목록이면 빈 배열)
    public static func group(_ items: [PlaybackRange.Item],
                             gapSec: Double = gapSec,
                             softMaxUnits: Int = softMaxUnits,
                             hardMaxUnits: Int = hardMaxUnits) -> [Range<Int>] {
        guard !items.isEmpty else { return [] }
        var result: [Range<Int>] = []
        var start = 0
        for i in 1..<items.count {
            let count = i - start
            let prev = items[i - 1]
            let paused = items[i].start - prev.end >= gapSec
            let long = count >= softMaxUnits && prev.endsSentence
            if paused || long || count >= hardMaxUnits {
                result.append(start..<i)
                start = i
            }
        }
        result.append(start..<items.count)
        return result
    }
}
