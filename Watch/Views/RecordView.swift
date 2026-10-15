import SwiftUI
import ListenCore

/// Phase 0 Watch 화면: 녹음 시작/정지, 실시간 원문, 엔진 전환, 지연 표시
struct RecordView: View {
    @EnvironmentObject private var model: WatchModel

    var body: some View {
        VStack(spacing: 4) {
            header
            transcript
            Button(action: model.toggleRecording) {
                Text(model.isRecording ? "정지" : "녹음")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .tint(model.isRecording ? .red : .blue)
            .accessibilityLabel(model.isRecording ? "녹음 정지" : "녹음 시작")
        }
        .padding(.horizontal, 4)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(model.isRecording ? Color.red : Color.gray)
                .frame(width: 8, height: 8)
            if let startedAt = model.startedAt {
                Text(startedAt, style: .timer).font(.caption2.monospacedDigit())
            } else {
                Text(model.phoneReachable ? "대기" : "iPhone 연결 안 됨").font(.caption2)
            }
            Spacer()
            if let p50 = model.endToEnd.p50 {
                Text("\(Int(p50))ms").font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
            }
            Button(action: model.cycleEngine) {
                Text(model.engine.shortLabel).font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .accessibilityLabel("인식 엔진 전환")
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let notice = model.notice {
                        Text(notice).font(.caption2).foregroundStyle(.yellow)
                    }
                    if model.units.isEmpty && model.interim.isEmpty && model.notice == nil {
                        Text("녹음을 누르면 들린 영어가 여기에 표시됩니다.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !model.isRecording && !model.linkStatus.isEmpty {
                        Text(model.linkStatus)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.units) { unit in
                        Text(unit.text + (unit.continues ? " …" : ""))
                            .font(.system(size: 15))
                    }
                    if !model.interim.isEmpty {
                        Text(model.interim)
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: model.interim) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.units) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }
}
