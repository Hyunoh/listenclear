import SwiftUI
import UIKit
import ListenCore

/// 실시간 화면 (화면 설계 P1): 제목·엔진 칩·녹음 버튼 · 상태 줄 · 받아쓴 글 · 다시 듣기 · 범위 선택/전체 번역
/// 설치 만료·진단·CSV 내보내기는 설정 탭으로 옮겼다 (받아쓴 글을 넓게 보기 위해).
struct LiveTranscriptView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var player: SegmentPlayer

    var body: some View {
        VStack(spacing: 0) {
            // 설치 만료 안내는 설정 탭에 있다. 만료 24시간 이내일 때만 여기에도 짧게 표시한다.
            if Self.expiryIsUrgent {
                ExpiryBanner()
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            header
            if let notice = model.notice {
                NoticeBanner(text: notice) { model.notice = nil }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            transcript
            if canReplay {
                PlaybackControls(player: player, url: model.lastAudioURL)
            }
            actionBar
        }
        .background(Color(.systemGroupedBackground))
        .onAppear(perform: syncPlayer)
        .onChange(of: model.lastAudioURL) { _, _ in syncPlayer() }
        .onDisappear { player.stop() }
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

    /// 하단 버튼 (화면 설계 P1). 사전 조회(Phase 3)가 붙기 전까지 ‘범위 선택’은 안내만 한다.
    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                model.notice = "‘범위 선택’으로 단어·숙어를 골라 Oxford 사전을 조회하는 기능은 Phase 3에서 제공됩니다."
            } label: {
                Text("범위 선택").frame(maxWidth: .infinity)
            }
            Button(action: translateButtonTapped) {
                HStack(spacing: 6) {
                    if model.isTranslating { ProgressView().controlSize(.small) }
                    Text(translateButtonTitle)
                }
                .frame(maxWidth: .infinity)
            }
            .disabled(model.units.isEmpty || model.isTranslating)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemGroupedBackground))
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
            return "● 녹음 중 \(Self.format(model.timeline)) · \(source) 마이크 · \((model.activeEngine ?? settings.engine).label)\(translate)"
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
                    ForEach(Array(model.units.enumerated()), id: \.element.id) { position, unit in
                        UnitRow(unit: unit, showReason: settings.showCommitReason, playState: playState(position),
                                translation: settings.showTranslation ? model.translations[unit.index] : nil)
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
                    if canReplay {
                        Text("문장을 누르면 그 구간을 한 번 다시 듣습니다. 같은 범위를 되풀이하려면 아래 ‘반복’을 켜 주세요.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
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
