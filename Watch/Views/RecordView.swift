import SwiftUI
import ListenCore

/// Watch 화면: 받아쓴 영어(written English)를 최대한 많이 보여 준다.
/// - 상단 행(시계와 같은 줄): 왼쪽 = 녹음 시간·지연, 오른쪽 = 인식 엔진 전환 버튼
/// - 하단: 작은 녹음/정지 버튼
struct RecordView: View {
    @EnvironmentObject private var model: WatchModel

    var body: some View {
        NavigationStack {
            transcript
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { statusBadge }
                    ToolbarItem(placement: .topBarTrailing) { engineButton }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Spacer()
                        recordButton
                        Spacer()
                    }
                }
        }
    }

    // MARK: - 상단 행

    private var statusBadge: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Circle()
                    .fill(model.isRecording ? Color.red : Color.gray)
                    .frame(width: 6, height: 6)
                if let startedAt = model.startedAt {
                    Text(startedAt, style: .timer)
                } else {
                    Text(model.phoneReachable ? "대기" : "연결 안 됨")
                }
            }
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            if let p50 = model.endToEnd.p50 {
                Text("\(Int(p50))ms")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var engineButton: some View {
        Button(action: model.cycleEngine) {
            Text(model.engine == .deepgram ? "DG" : model.engine == .apple ? "AP" : "OA")
                .font(.system(size: 11, weight: .bold))
        }
        .accessibilityLabel("인식 엔진 전환, 현재 \(model.engine.label)")
    }

    // MARK: - 하단 버튼

    private var recordButton: some View {
        Button(action: model.toggleRecording) {
            Image(systemName: model.isRecording ? "stop.fill" : "mic.fill")
                .font(.system(size: 14, weight: .bold))
        }
        .tint(model.isRecording ? .red : .blue)
        .accessibilityLabel(model.isRecording ? "녹음 정지" : "녹음 시작")
    }

    // MARK: - 받아쓴 글

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    if let notice = model.notice {
                        Text(notice).font(.system(size: 11)).foregroundStyle(.yellow)
                    }
                    if model.units.isEmpty && model.interim.isEmpty && model.notice == nil {
                        Text("아래 마이크 버튼을 누르면 들린 영어가 여기에 표시됩니다.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    if !model.isRecording && !model.linkStatus.isEmpty {
                        Text(model.linkStatus)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.units) { unit in
                        Text(unit.text + (unit.continues ? " …" : ""))
                            .font(.system(size: 16))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !model.interim.isEmpty {
                        Text(model.interim)
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
            }
            .onChange(of: model.interim) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.units) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }
}
