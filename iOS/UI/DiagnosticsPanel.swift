import SwiftUI
import ListenCore

/// 개발자 진단: 지연, 발화 단위 통계, CSV 내보내기 (PRD F8-5). 설정 탭에 표시한다.
struct DiagnosticsPanel: View {
    @EnvironmentObject private var model: AppModel
    @State private var showWatchLog = false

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
        watchSection
        if let csv = model.lastCSV {
            ShareLink(item: csv) { Label("발화 단위 로그 CSV 내보내기 (마지막 세션)", systemImage: "square.and.arrow.up") }
        } else {
            Text("녹음을 마치면 여기서 발화 단위 로그(CSV)를 내보낼 수 있습니다. 지난 세션은 기록 탭 → 세션 → 공유 버튼에서 내보냅니다.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Watch 상태 (2026-10-30)

    /// Watch가 화면이 어두워져도 iPhone으로 바로 보내고 있는지(운동 세션) 확인하는 곳
    private var watchSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Watch 상태").font(.subheadline.weight(.bold))
            if let status = model.watchDiagnostics {
                HStack {
                    Text("화면 유지")
                    Spacer()
                    keeperChip(status)
                }
                Text("늦게 보낸 오디오 **\(sec(status.lateAudioSec))** · 버린 오디오 \(sec(status.droppedAudioSec))")
                if status.keeper == .fallback {
                    Text("손목을 내리면 Watch가 소리를 iPhone으로 바로 보내지 못하고 보관했다가, 손목을 들 때 한꺼번에 보냅니다.\niPhone **건강** 앱 → 오른쪽 위 프로필 → **앱** → **ListenClear**에서 ‘운동하기’를 켠 뒤, Watch 녹음을 다시 시작해 주세요.")
                        .font(.caption)
                        .foregroundStyle(Color(red: 0.54, green: 0.29, blue: 0))
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(red: 1, green: 0.95, blue: 0.88)))
                }
                Button(showWatchLog ? "Watch 최근 기록 ▾" : "Watch 최근 기록 ▸") { showWatchLog.toggle() }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
                if showWatchLog {
                    VStack(alignment: .leading, spacing: 2) {
                        if status.recentLog.isEmpty {
                            Text("기록 없음")
                        }
                        ForEach(Array(status.recentLog.enumerated()), id: \.offset) { _, line in
                            Text(line)
                        }
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
                }
            } else {
                Text("아직 받은 정보가 없습니다. Watch에서 녹음하면 5초마다 갱신됩니다.")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func keeperChip(_ status: WatchStatusPayload) -> some View {
        switch status.keeper {
        case .workout:
            chip("운동 세션 ✓", fg: Color(red: 0.11, green: 0.5, blue: 0.23), bg: Color(red: 0.87, green: 0.95, blue: 0.89))
        case .fallback:
            chip("대안 방식 ⚠" + (status.keeperDetail.map { " (\($0))" } ?? ""),
                 fg: Color(red: 0.7, green: 0.36, blue: 0), bg: Color(red: 1, green: 0.91, blue: 0.84))
        case .none:
            chip("확인 중", fg: .secondary, bg: Color(.secondarySystemBackground))
        }
    }

    private func chip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(fg)
            .lineLimit(2)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func sec(_ value: Double) -> String { String(format: "%.1f초", value) }

    private func ms(_ value: Double?) -> String {
        value.map { "\(Int($0))ms" } ?? "—"
    }

    private func reasonSummary(_ stats: SegmentStats) -> String {
        let order: [CommitReason] = [.punctuation, .clause, .pause, .maxWords, .maxDuration, .sessionEnd]
        let parts = order.compactMap { r in stats.reasonCounts[r].map { "\(r.label) \($0)" } }
        return parts.isEmpty ? "확정 이유 분포: —" : "확정 이유: " + parts.joined(separator: " · ")
    }
}
