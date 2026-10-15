import SwiftUI
import UIKit
import ListenCore

/// 실시간 화면: 받아쓴 영어(written English)와 한국어 번역을 최대한 넓게 보여 준다.
/// - 위 한 줄: 범위 선택 · 번역 (작은 버튼) | 인식 엔진 · 녹음 버튼, 그 아래 상태 한 줄
/// - 가운데: 받아쓴 글 (확정 이유 배지는 표시하지 않음, 기록 탭 상세에서만 표시)
/// - 맨 아래: 녹음을 마친 뒤에만 다시 듣기 조작 한 줄
/// 설치 만료·진단·CSV 내보내기는 설정 탭에 있다.
struct LiveTranscriptView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var player: SegmentPlayer
    /// 범위 선택(사전 조회) 모드: 켜져 있으면 단어를 눌러 사전을 찾는다 (문장 탭 재생은 잠시 멈춤)
    @State private var selectMode = false
    @State private var lookup: LookupRequest?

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
                Button {
                    selectMode.toggle()
                    if selectMode { player.pause() }
                } label: {
                    Text(selectMode ? "선택 끝" : "범위 선택")
                        .foregroundStyle(selectMode ? Color.white : Color.lcAccent)
                }
                .tint(selectMode ? Color.lcAccent : nil)
                .background(Capsule().fill(selectMode ? Color.lcAccent : Color.clear))
                .accessibilityLabel(selectMode ? "범위 선택 끝내기" : "범위 선택: 단어를 눌러 사전 찾기")
                Button(action: translateButtonTapped) {
                    HStack(spacing: 4) {
                        if model.isTranslating { ProgressView().controlSize(.mini) }
                        Text(translateButtonTitle)
                    }
                }
                .disabled(model.units.isEmpty || model.isTranslating)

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

    // MARK: - 번역 (PRD F6)

    /// 번역 안 된 문장이 있으면 ‘전체 번역’, 모두 번역됐으면 보이기/숨기기 전환
    private var translateButtonTitle: String {
        if model.isTranslating { return "번역 중…" }
        if model.hasUntranslatedUnits { return "전체 번역" }
        return settings.showTranslation ? "번역 숨기기" : "번역 보기"
    }

    private func translateButtonTapped() {
        if model.hasUntranslatedUnits {
            settings.showTranslation = true
            model.translate()
        } else {
            settings.showTranslation.toggle()
        }
    }

    private var statusLine: String {
        let source = model.currentSource.label
        if model.isRecording {
            let translate = model.autoTranslate ? " · 연속 번역" : ""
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
                        Text("녹음을 시작하면 들린 영어가 여기에 실시간으로 표시됩니다.\n녹음을 마친 뒤 문장을 누르면 그 구간을 다시 듣고, 길게 누르면 그 문장만 번역합니다.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    }
                    if selectMode {
                        Text("단어를 누르면 사전에서 찾습니다. 여러 단어는 길게 누른 채 끌어서 고르세요.")
                            .font(.caption)
                            .foregroundStyle(Color.lcAccent)
                    }
                    ForEach(Array(model.units.enumerated()), id: \.element.id) { position, unit in
                        let translation = settings.showTranslation ? model.translations[unit.index] : nil
                        if selectMode {
                            UnitRow(unit: unit, showReason: false, translation: translation,
                                    highlighted: highlight(for: unit)) { range in
                                select(range, in: unit)
                            }
                        } else {
                            UnitRow(unit: unit, showReason: false, playState: playState(position), translation: translation)
                                .contentShape(Rectangle())
                                .onTapGesture { tap(position) }
                                .contextMenu {
                                    Button {
                                        settings.showTranslation = true
                                        model.translate(ids: [unit.index])
                                    } label: {
                                        Label("이 문장 번역", systemImage: "character.book.closed.ko")
                                    }
                                    .disabled(model.translations[unit.index] != nil)
                                    Button {
                                        UIPasteboard.general.string = unit.text
                                    } label: {
                                        Label("원문 복사", systemImage: "doc.on.doc")
                                    }
                                }
                        }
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
            .onChange(of: model.openText) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.units.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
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
    let showReason: Bool
    var playState: PlayState = .none
    /// 표시할 한국어 번역 (없으면 표시하지 않음)
    var translation: String? = nil
    /// 범위 선택 모드: 조회 중인 단어 범위
    var highlighted: ClosedRange<Int>? = nil
    /// 범위 선택 모드일 때만 값이 있다: 단어를 고르면 호출
    var onSelectWords: ((ClosedRange<Int>) -> Void)? = nil

    static func words(of unit: CommittedUnit) -> [String] {
        unit.text.split(separator: " ").map(String.init)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let onSelectWords {
                SelectableWords(words: Self.words(of: unit), highlighted: highlighted,
                                trailing: unit.continues ? "…" : nil, onSelect: onSelectWords)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if playState != .none {
                        Image(systemName: playState == .playing ? "speaker.wave.2.fill" : "pause.fill")
                            .font(.footnote)
                            .foregroundStyle(Color.lcAccent)
                    }
                    (Text(unit.text) + Text(unit.continues ? " …" : "").foregroundColor(.orange))
                        .font(.system(.title3, design: .serif))
                        .foregroundStyle(playState == .none ? Color.primary : Color.lcAccent)
                }
            }
            if let translation {
                Text(translation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
