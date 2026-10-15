import SwiftUI
import ListenCore

/// 실시간 화면 (화면 설계 P1): 만료 배너 · 제목·엔진 칩·녹음 버튼 · 상태 줄 · 받아쓴 글 · 범위 선택/전체 번역
struct LiveTranscriptView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(spacing: 0) {
            ExpiryBanner()
                .padding(.horizontal, 16)
                .padding(.top, 8)
            header
            if let notice = model.notice {
                NoticeBanner(text: notice) { model.notice = nil }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            transcript
            if settings.showDiagnostics {
                DiagnosticsPanel()
            }
            actionBar
        }
        .background(Color(.systemGroupedBackground))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("실시간").font(.largeTitle.bold())
                Spacer()
                Button {
                    model.cycleEngine()
                } label: {
                    Text("\((model.activeEngine ?? settings.engine).label) ⇄")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lcAccent)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Capsule().fill(Color(.systemBackground)))
                        .overlay(Capsule().strokeBorder(Color(.separator)))
                }
                .accessibilityLabel("인식 엔진 전환")
                Button {
                    model.toggleRecording()
                } label: {
                    ZStack {
                        Circle().strokeBorder(model.isRecording ? Color.red : Color.primary, lineWidth: 2)
                        if model.isRecording {
                            RoundedRectangle(cornerRadius: 3).fill(Color.red).frame(width: 14, height: 14)
                        } else {
                            Circle().fill(Color.red).frame(width: 24, height: 24)
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .disabled(model.isFinishing)
                .accessibilityLabel(model.isRecording ? "녹음 정지" : "녹음 시작")
            }
            Text(statusLine).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    /// 하단 버튼 (화면 설계 P1). 사전 조회·번역 기능이 붙기 전까지는 안내만 한다.
    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                model.notice = "‘범위 선택’으로 단어·숙어를 골라 Oxford 사전을 조회하는 기능은 Phase 3에서 제공됩니다."
            } label: {
                Text("범위 선택").frame(maxWidth: .infinity)
            }
            Button {
                model.notice = "원문을 요약·생략 없이 한국어로 옮기는 ‘전체 번역’은 Phase 4에서 제공됩니다."
            } label: {
                Text("전체 번역").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemGroupedBackground))
    }

    private var statusLine: String {
        let source = model.currentSource.label
        if model.isRecording {
            return "● 녹음 중 \(Self.format(model.timeline)) · \(source) 마이크 · \((model.activeEngine ?? settings.engine).label)"
        }
        if model.isFinishing { return "마무리 중…" }
        let watch = model.watchReachable ? "Watch 연결됨" : "Watch 연결 안 됨"
        return "대기 중 · 입력: \(settings.inputSource.label) · \(watch)"
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if model.units.isEmpty && model.openText.isEmpty {
                        Text("녹음을 시작하면 들린 영어가 여기에 실시간으로 표시됩니다.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    }
                    ForEach(model.units) { unit in
                        UnitRow(unit: unit, showReason: settings.showCommitReason)
                    }
                    if !model.openText.isEmpty {
                        Text(model.openText)
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(.secondary)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .onChange(of: model.openText) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.units.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

private struct UnitRow: View {
    let unit: CommittedUnit
    let showReason: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(unit.text) + Text(unit.continues ? " …" : "").foregroundColor(.orange))
                .font(.system(.title3, design: .serif))
                .textSelection(.enabled)
            if showReason {
                Text("확정 이유: \(unit.reason.label) · \(unit.words.count)단어 · \(String(format: "%.1f", unit.duration))초")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(unit.reason.isForcedSplit ? Color.orange.opacity(0.18) : Color(.tertiarySystemFill))
                    )
                    .foregroundStyle(unit.reason.isForcedSplit ? Color.brown : Color.secondary)
            }
        }
    }
}

private struct NoticeBanner: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Text(text).font(.footnote)
            Spacer()
            Button(action: onClose) { Image(systemName: "xmark") }
                .accessibilityLabel("안내 닫기")
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.yellow.opacity(0.2)))
    }
}

/// 개발자 진단: 지연, 발화 단위 통계, CSV 내보내기 (PRD F8-5)
private struct DiagnosticsPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let stats = model.segmentStats
        VStack(alignment: .leading, spacing: 4) {
            Text("진단").font(.caption.bold())
            Text("엔진 응답 지연(iPhone) p50 \(ms(model.engineLatency.p50)) · p95 \(ms(model.engineLatency.p95))")
            Text("확정 지연(쉼·문장 끝·쉼표) p50 \(ms(stats.commitP50Ms)) · p95 \(ms(stats.commitP95Ms))")
            Text("단위 \(stats.unitCount)개 · 강제 분할 \(stats.forcedSplitCount)개")
            Text("평균 \(String(format: "%.1f", stats.averageWords))단어 / \(String(format: "%.1f", stats.averageDuration))초 · 유실 청크 \(model.droppedChunks)")
            Text(reasonSummary(stats))
            if let csv = model.lastCSV {
                ShareLink(item: csv) { Label("발화 단위 로그 CSV 내보내기", systemImage: "square.and.arrow.up") }
            }
        }
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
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
