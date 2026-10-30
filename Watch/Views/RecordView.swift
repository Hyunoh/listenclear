import SwiftUI
import ListenCore

/// Watch 화면: 받아쓴 영어(written English) 또는 중국어를 최대한 많이 보여 준다.
/// - 상단 행(시계와 같은 줄): 왼쪽 = 연속 번역 켜기/끄기(켜지면 하늘색), 오른쪽 = 인식 엔진 전환 버튼
/// - 하단: 녹음 시간 + 작은 녹음/정지 버튼
/// - 문장을 누르면 단어를 골라 뜻(품사·뜻 1~2개)을 보고 노트에 저장할 수 있다
struct RecordView: View {
    @EnvironmentObject private var model: WatchModel
    /// 단어 뜻 찾기를 열 문장 (문장을 누르면 열린다)
    @State private var lookupSentence: SentenceToLookUp?
    /// 위쪽 ⚠를 눌러 연 화면 유지 안내
    @State private var showKeeperWarning = false

    var body: some View {
        NavigationStack {
            transcript
                .sheet(item: $lookupSentence) { item in
                    WordLookupView(sentence: item.text).environmentObject(model)
                }
                .sheet(isPresented: $showKeeperWarning) { keeperWarning }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { translateButton }
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 4) {
                            if model.isRecording && model.keeper == .fallback { keeperWarningButton }
                            if model.language == .mandarin { languageBadge }
                            engineButton
                        }
                    }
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

    /// 운동 세션 대신 대안 방식으로 화면을 유지하고 있을 때만 나타나는 ⚠ (글이 쌓여도 같은 자리에 고정)
    private var keeperWarningButton: some View {
        Button { showKeeperWarning = true } label: {
            Text("⚠")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.yellow)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color(red: 0.29, green: 0.2, blue: 0)))
        }
        .accessibilityLabel("화면 유지 경고 보기")
    }

    private var keeperWarning: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("⚠ 화면 유지: 대안 방식")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.yellow)
                Text("손목을 내리면 iPhone 전송이 멈출 수 있어요. 소리는 보관했다가 손목을 들면 한꺼번에 보냅니다.")
                    .font(.system(size: 13))
                if let detail = model.keeperDetail {
                    Text("이유: \(detail)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Text("iPhone 건강 앱 → 프로필 → 앱 → ListenClear에서 ‘운동하기’를 켠 뒤 녹음을 다시 시작해 주세요.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button("닫기") { showKeeperWarning = false }
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 듣기 언어가 중국어일 때 ‘中’ 표시 (iPhone 설정을 따른다)
    private var languageBadge: some View {
        Text("中")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color(red: 1, green: 0.54, blue: 0.5))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color(red: 0.35, green: 0.11, blue: 0.10)))
            .accessibilityLabel("듣기 언어 중국어")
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
        .modifier(DoubleTapShortcut())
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
                        Text(model.language == .mandarin
                             ? "아래 마이크 버튼을 누르면 들린 중국어가 여기에 표시됩니다."
                             : "아래 마이크 버튼을 누르면 들린 영어가 여기에 표시됩니다.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.units) { unit in
                        Text(unit.text + (unit.continues ? " …" : ""))
                            .font(.system(size: 16))
                            .fixedSize(horizontal: false, vertical: true)
                            .contentShape(Rectangle())
                            // 문장을 누르면 단어를 골라 뜻을 볼 수 있다 (PRD F3-2)
                            .onTapGesture { lookupSentence = SentenceToLookUp(text: unit.text) }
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

struct SentenceToLookUp: Identifiable {
    let id = UUID()
    let text: String
}

/// 두 번 탭(엄지와 검지를 두 번 맞대기)으로 녹음 버튼 누르기. watchOS 11 이상에서만 동작한다.
private struct DoubleTapShortcut: ViewModifier {
    func body(content: Content) -> some View {
        if #available(watchOS 11.0, *) {
            content.handGestureShortcut(.primaryAction)
        } else {
            content
        }
    }
}
