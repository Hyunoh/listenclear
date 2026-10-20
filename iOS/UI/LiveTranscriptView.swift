import SwiftUI
import ListenCore

/// 실시간 화면: 받아쓴 영어(written English)와 한국어 번역을 최대한 넓게 보여 준다.
/// - 위 한 줄: 번역 켜짐/꺼짐 (작은 버튼) | 인식 엔진 · 녹음 버튼, 그 아래 상태 한 줄
/// - 가운데: 받아쓴 글. 단어를 **길게 누르면** 바로 사전(누른 채 끌면 여러 단어), 짧게 누르면 녹음 후 다시 듣기.
///   위로 스크롤해 지난 대화를 보거나 사전을 보는 동안에는 자동으로 내려가지 않고 ‘최신 대화로 ↓’를 보여 준다.
/// - 맨 아래: 녹음을 마친 뒤에만 다시 듣기 조작 한 줄
/// 설치 만료·진단·CSV 내보내기는 설정 탭에 있다.
struct LiveTranscriptView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var player: SegmentPlayer
    @State private var lookup: LookupRequest?
    /// 길게 눌러 여러 단어를 고르는 중에는 스크롤을 잠시 멈춘다
    @State private var selectingWords = false
    /// 최신 대화를 따라 자동으로 내려갈지 (사용자가 위로 스크롤하면 꺼진다)
    @State private var followLatest = true
    /// 사용자가 손으로 스크롤하는 중인지 (글이 늘어나서 생기는 위치 변화와 구분)
    @State private var userScrolling = false
    /// 지난 대화를 보는 동안 새로 확정된 문장 수
    @State private var newWhileAway = 0

    var body: some View {
        VStack(spacing: 0) {
            // 설치 만료 24시간 이내일 때만 여기에도 표시한다 (평소에는 설정 탭)
            if Self.expiryIsUrgent {
                ExpiryBanner()
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
            }
            header
            if let notice = model.notice {
                NoticeBanner(text: notice) { model.notice = nil }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
            }
            transcript
            if canReplay {
                PlaybackControls(player: player, url: model.lastAudioURL, compact: true)
            }
        }
        .background(Color(.systemGroupedBackground))
        .onAppear(perform: syncPlayer)
        .onChange(of: model.lastAudioURL) { _, _ in syncPlayer() }
        .onDisappear { player.stop() }
        .sheet(item: $lookup) { request in
            DictionarySheet(request: request, dictionary: model.dictionary, notes: model.notes)
        }
    }

    /// 위 한 줄 + 상태 한 줄
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                TranslateToggleButton(isOn: model.autoTranslate) { model.setAutoTranslate(!model.autoTranslate) }

                Spacer(minLength: 4)

                Button {
                    model.cycleEngine()
                } label: {
                    Text("\((model.activeEngine ?? settings.engine).shortLabel) ⇄")
                        .foregroundStyle(Color.lcAccent)
                }
                .accessibilityLabel("인식 엔진 전환")

                Button {
                    model.toggleRecording()
                } label: {
                    ZStack {
                        Circle().strokeBorder(model.isRecording ? Color.red : Color.primary, lineWidth: 2)
                        if model.isRecording {
                            RoundedRectangle(cornerRadius: 2).fill(Color.red).frame(width: 11, height: 11)
                        } else {
                            Circle().fill(Color.red).frame(width: 19, height: 19)
                        }
                    }
                    .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .disabled(model.isFinishing)
                .accessibilityLabel(model.isRecording ? "녹음 정지" : "녹음 시작")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption.weight(.semibold))

            Text(statusLine)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private var statusLine: String {
        let source = model.currentSource.label
        if model.isRecording {
            let translate = model.autoTranslate ? " · 번역 켜짐" : ""
            return "● 녹음 중 \(Self.format(model.timeline)) · \(source) 마이크\(translate)"
        }
        if model.isFinishing { return "마무리 중…" }
        let watch = model.watchReachable ? "Watch 연결됨" : "Watch 연결 안 됨"
        return "대기 중 · 녹음 버튼을 누른 기기의 마이크로 녹음 · \(watch)"
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if model.units.isEmpty && model.openText.isEmpty {
                        Text("녹음을 시작하면 들린 영어가 여기에 실시간으로 표시됩니다.\n단어를 길게 누르면 바로 사전을 찾고, 녹음을 마친 뒤 문장을 누르면 그 구간을 다시 듣습니다.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    }
                    ForEach(Array(model.units.enumerated()), id: \.element.id) { position, unit in
                        UnitRow(unit: unit,
                                playState: playState(position),
                                translation: model.autoTranslate ? (model.translations[unit.index] ?? "번역 중…") : nil,
                                translationPending: model.translations[unit.index] == nil,
                                highlighted: highlight(for: unit),
                                onSelectWords: { range in select(range, in: unit) },
                                onSelectingChange: { selectingWords = $0 })
                            .contentShape(Rectangle())
                            .onTapGesture { tap(position) }
                    }
                    if !model.openText.isEmpty {
                        Text(model.openText)
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(.secondary)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .scrollDisabled(selectingWords)
            // 사용자가 손으로 스크롤해 맨 아래에서 벗어나면 자동 내려가기를 멈춘다
            .onScrollPhaseChange { _, phase in
                userScrolling = phase == .interacting || phase == .decelerating || phase == .tracking
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 40
            } action: { _, atBottom in
                guard userScrolling else { return }
                followLatest = atBottom
                if atBottom { newWhileAway = 0 }
            }
            .onChange(of: model.openText) { _, _ in autoScroll(proxy) }
            .onChange(of: model.units.count) { old, new in
                if !followLatest || lookup != nil { newWhileAway += max(0, new - old) }
                autoScroll(proxy)
            }
            .onChange(of: lookup == nil) { _, closed in if closed { autoScroll(proxy) } }
            .overlay(alignment: .bottom) {
                if !followLatest && !model.units.isEmpty {
                    Button {
                        followLatest = true
                        newWhileAway = 0
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    } label: {
                        Text(newWhileAway > 0 ? "최신 대화로 ↓ (새 문장 \(newWhileAway))" : "최신 대화로 ↓")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.lcAccent))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    /// 최신 대화를 따라가는 중이고 사전·단어 고르기 중이 아닐 때만 맨 아래로 내린다
    private func autoScroll(_ proxy: ScrollViewProxy) {
        guard followLatest, lookup == nil, !selectingWords else { return }
        proxy.scrollTo("bottom", anchor: .bottom)
    }

    // MARK: - 구간 재생 (녹음을 마친 뒤)

    /// 녹음을 마치고 오디오가 저장된 상태에서만 다시 듣기를 할 수 있다
    private var canReplay: Bool {
        !model.isRecording && !model.isFinishing && model.lastAudioURL != nil && !model.units.isEmpty
    }

    private func playState(_ position: Int) -> UnitRow.PlayState {
        guard canReplay, player.isActive(url: model.lastAudioURL, position: position) else { return .none }
        return player.isPlaying ? .playing : .paused
    }

    private func tap(_ position: Int) {
        guard canReplay else { return }
        syncPlayer()
        player.tap(position: position)
    }

    /// 방금 마친 세션의 오디오와 문장 목록을 재생기에 넘긴다
    private func syncPlayer() {
        guard canReplay, let url = model.lastAudioURL else { return }
        player.setSource(url: url, items: model.units.map {
            PlaybackRange.Item(index: $0.index, start: $0.start, end: $0.end, endsSentence: $0.endsSentence)
        })
    }

    // MARK: - 사전 조회 (PRD F3)

    private func unitKey(_ unit: CommittedUnit) -> String { "live-\(unit.index)" }

    private func highlight(for unit: CommittedUnit) -> ClosedRange<Int>? {
        guard let lookup, lookup.unitKey == unitKey(unit) else { return nil }
        return lookup.range
    }

    private func select(_ range: ClosedRange<Int>, in unit: CommittedUnit) {
        let words = UnitRow.words(of: unit)
        guard range.upperBound < words.count else { return }
        lookup = LookupRequest(unitKey: unitKey(unit), range: range,
                               selection: words[range].joined(separator: " "),
                               sentence: unit.text, sessionID: model.currentSessionID)
    }

    /// 무료 계정 설치가 24시간 안에 만료되는지
    static var expiryIsUrgent: Bool {
        guard let info = ProvisioningProfileReader.current(), info.isFreeAccount else { return false }
        return info.remaining() < 24 * 3600
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

private struct UnitRow: View {
    enum PlayState { case none, playing, paused }

    let unit: CommittedUnit
    var playState: PlayState = .none
    /// 표시할 한국어 번역 (번역 꺼짐이면 nil)
    var translation: String? = nil
    /// 번역이 아직 오지 않아 "번역 중…"을 보여 주는 중
    var translationPending = false
    /// 사전을 보고 있는 단어 범위 (강조)
    var highlighted: ClosedRange<Int>? = nil
    /// 단어를 길게 눌러 고르면 호출 (사전 찾기)
    var onSelectWords: ((ClosedRange<Int>) -> Void)? = nil
    var onSelectingChange: ((Bool) -> Void)? = nil

    static func words(of unit: CommittedUnit) -> [String] {
        unit.text.split(separator: " ").map(String.init)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SelectableWords(words: Self.words(of: unit),
                            color: playState == .none ? .primary : .lcAccent,
                            highlighted: highlighted,
                            trailing: unit.continues ? "…" : nil,
                            onSelect: onSelectWords,
                            onSelectingChange: onSelectingChange)
            if let translation {
                Text(translation)
                    .font(translationPending ? .footnote : .callout)
                    .foregroundStyle(translationPending ? Color(.tertiaryLabel) : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
