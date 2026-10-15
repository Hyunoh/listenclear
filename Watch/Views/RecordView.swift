import SwiftUI
import ListenCore

/// Watch 화면: 받아쓴 영어(written English)를 최대한 많이 보여 준다.
/// - 상단 행(시계와 같은 줄): 왼쪽 = 연속 번역 켜기/끄기(켜지면 하늘색), 오른쪽 = 인식 엔진 전환 버튼
/// - 하단: 녹음 시간 + 작은 녹음/정지 버튼
struct RecordView: View {
    @EnvironmentObject private var model: WatchModel

    var body: some View {
        NavigationStack {
            transcript
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { translateButton }
                    ToolbarItem(placement: .topBarTrailing) { engineButton }
                    ToolbarItemGroup(placement: .bottomBar) {
                        elapsed
                        recordButton
                        Spacer()
                    }
                }
        }
    }

    // MARK: - 상단 행

    private var translateButton: some View {
        Button(action: model.translateTapped) {
            Text("번역")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(model.showTranslation ? Color.black : Color.primary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(model.showTranslation ? Color.cyan : Color.clear))
        }
        .accessibilityLabel(model.showTranslation ? "연속 번역 끄기" : "연속 번역 켜기")
    }

    private var engineButton: some View {
        Button(action: model.cycleEngine) {
            Text(model.engine == .deepgram ? "DG" : model.engine == .apple ? "AP" : "OA")
                .font(.system(size: 11, weight: .bold))
        }
        .accessibilityLabel("인식 엔진 전환, 현재 \(model.engine.label)")
    }

    // MARK: - 하단

    /// 녹음 중일 때만 녹음 시간을 표시한다
    private var elapsed: some View {
        Group {
            if let startedAt = model.startedAt {
                HStack(spacing: 3) {
                    Circle().fill(Color.red).frame(width: 6, height: 6)
                    Text(startedAt, style: .timer)
                }
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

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
                    ForEach(model.units) { unit in
                        Text(unit.text + (unit.continues ? " …" : ""))
                            .font(.system(size: 16))
                            .fixedSize(horizontal: false, vertical: true)
                        if model.showTranslation {
                            // 원문 바로 아래 줄에 한국어 번역 (도착 전에는 "번역 중…")
                            Text(unit.translation ?? "번역 중…")
                                .font(.system(size: 14))
                                .foregroundStyle(unit.translation == nil ? Color.secondary : Color.cyan)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 3)
                        }
                    }
                    if !model.interim.isEmpty {
                        Text(model.interim)
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !model.isRecording && !model.eventLog.isEmpty {
                        // 진단 기록: 녹음이 끊긴 원인을 확인하기 위한 최근 사건
                        VStack(alignment: .leading, spacing: 1) {
                            Text("최근 기록").font(.system(size: 10, weight: .semibold))
                            ForEach(Array(model.eventLog.suffix(6).enumerated()), id: \.offset) { _, line in
                                Text(line).font(.system(size: 9).monospacedDigit())
                            }
                        }
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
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
