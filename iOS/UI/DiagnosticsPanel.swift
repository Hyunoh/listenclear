import SwiftUI
import ListenCore

/// 개발자 진단: 지연, 발화 단위 통계, CSV 내보내기 (PRD F8-5). 설정 탭에 표시한다.
struct DiagnosticsPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let stats = model.segmentStats
        VStack(alignment: .leading, spacing: 4) {
            Text("엔진 응답 지연(iPhone) p50 \(ms(model.engineLatency.p50)) · p95 \(ms(model.engineLatency.p95))")
            Text("확정 지연(쉼·문장 끝·쉼표) p50 \(ms(stats.commitP50Ms)) · p95 \(ms(stats.commitP95Ms))")
            Text("단위 \(stats.unitCount)개 · 강제 분할 \(stats.forcedSplitCount)개")
            Text("평균 \(String(format: "%.1f", stats.averageWords))단어 / \(String(format: "%.1f", stats.averageDuration))초 · 유실 청크 \(model.droppedChunks)")
            Text(reasonSummary(stats))
        }
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
        if let csv = model.lastCSV {
            ShareLink(item: csv) { Label("발화 단위 로그 CSV 내보내기 (마지막 세션)", systemImage: "square.and.arrow.up") }
        } else {
            Text("녹음을 마치면 여기서 발화 단위 로그(CSV)를 내보낼 수 있습니다. 지난 세션은 기록 탭 → 세션 → 공유 버튼에서 내보냅니다.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func ms(_ value: Double?) -> String {
        value.map { "\(Int($0))ms" } ?? "—"
    }

    private func reasonSummary(_ stats: SegmentStats) -> String {
        let order: [CommitReason] = [.punctuation, .clause, .pause, .maxWords, .maxDuration, .sessionEnd]
        let parts = order.compactMap { r in stats.reasonCounts[r].map { "\(r.label) \($0)" } }
        return parts.isEmpty ? "확정 이유 분포: —" : "확정 이유: " + parts.joined(separator: " · ")
    }
}
