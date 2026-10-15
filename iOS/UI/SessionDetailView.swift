import SwiftUI
import UIKit
import ListenCore

/// 세션 상세 (화면 설계 P3): 문장을 누르면 그 구간만 다시 듣는다 (PRD F6).
/// - 위: 날짜·길이·문장 수
/// - 가운데: 문장 카드 (구간 시각, 원문, 확정 이유 배지). 재생 중인 문장은 강조한다.
/// - 아래: 재생 범위(구간/문장) · 속도 · 이전/재생/다음 · 반복
struct SessionDetailView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: SegmentPlayer
    @ObservedObject var settings: AppSettings
    let session: SessionFile

    @State private var rows: [SegmentLogCSV.Row] = []
    @State private var translations: [Int: String] = [:]
    @State private var translatingIDs: Set<Int> = []
    @State private var translationError: String?
    /// 범위 선택(사전 조회) 모드
    @State private var selectMode = false
    @State private var lookup: LookupRequest?
    @State private var selectingWords = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    Section {
                        summary
                        if !rows.isEmpty {
                            Button(action: translateButtonTapped) {
                                HStack(spacing: 6) {
                                    if !translatingIDs.isEmpty { ProgressView().controlSize(.small) }
                                    Label(translateButtonTitle, systemImage: "character.book.closed.ko")
                                }
                            }
                            .disabled(!translatingIDs.isEmpty)
                            Button {
                                selectMode.toggle()
                                if selectMode { player.pause() }
                            } label: {
                                Label(selectMode ? "범위 선택 끝" : "범위 선택 (사전 찾기)",
                                      systemImage: selectMode ? "checkmark.circle.fill" : "text.magnifyingglass")
                            }
                        }
                        if let translationError {
                            Text(translationError).font(.footnote).foregroundStyle(.red)
                        }
                    }
                    if let error = player.errorText {
                        Section { Text(error).font(.footnote).foregroundStyle(.red) }
                    }
                    if isBusy {
                        Section {
                            Text("녹음 중에는 다시 듣기를 할 수 없습니다. 녹음을 마친 뒤 이용해 주세요.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        if rows.isEmpty {
                            Text("이 세션에는 문장 기록이 없습니다.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(rows.enumerated()), id: \.offset) { position, row in
                            let active = player.isActive(url: session.audioURL, position: position)
                            let translation = settings.showTranslation ? translations[row.index] : nil
                            Group {
                                if selectMode {
                                    SegmentCard(row: row, showReason: settings.showCommitReason, isCurrent: false, isPlaying: false,
                                                translation: translation, highlighted: highlight(position),
                                                onSelectWords: { range in select(range, row: row, position: position) },
                                                onSelectingChange: { selectingWords = $0 })
                                } else {
                                    SegmentCard(
                                        row: row,
                                        showReason: settings.showCommitReason,
                                        isCurrent: active,
                                        isPlaying: active && player.isPlaying,
                                        translation: translation
                                    )
                                    .contentShape(Rectangle())
                                    .onTapGesture { tap(position) }
                                    .contextMenu {
                                        Button {
                                            settings.showTranslation = true
                                            translate([row])
                                        } label: {
                                            Label("이 문장 번역", systemImage: "character.book.closed.ko")
                                        }
                                        .disabled(translations[row.index] != nil)
                                        Button {
                                            UIPasteboard.general.string = row.text
                                        } label: {
                                            Label("원문 복사", systemImage: "doc.on.doc")
                                        }
                                    }
                                }
                            }
                            .id(position)
                            .listRowBackground(active ? Color.lcAccent.opacity(0.10) : Color(.secondarySystemGroupedBackground))
                        }
                    } footer: {
                        if selectMode {
                            Text("범위 선택 중: 단어를 누르면 사전에서 찾고, 길게 누른 채 끌면 여러 단어를 고릅니다.")
                        } else if !rows.isEmpty {
                            Text("문장을 누르면 한 번 재생합니다. 재생 범위를 ‘문장’으로 바꾸면 이어지는 조각을 문장 끝까지 묶어 재생하고, ‘반복’을 켜면 같은 범위를 되풀이합니다.")
                        }
                    }
                }
                .scrollDisabled(selectingWords)
                .onChange(of: player.playing) { _, playing in
                    guard let playing, playing.url == session.audioURL else { return }
                    withAnimation { proxy.scrollTo(playing.positions.lowerBound, anchor: .center) }
                }
            }
            PlaybackControls(player: player, url: session.audioURL, disabled: rows.isEmpty || isBusy, compact: true)
        }
        .navigationTitle(session.timeLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: session.audioURL) { Label("오디오 내보내기", systemImage: "waveform") }
                    if let csv = session.csvURL {
                        ShareLink(item: csv) { Label("로그 CSV 내보내기", systemImage: "tablecells") }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("내보내기")
            }
        }
        .onAppear(perform: load)
        .onDisappear { player.stop() }
        .sheet(item: $lookup) { request in
            DictionarySheet(request: request, dictionary: model.dictionary, notes: model.notes)
        }
    }

    // MARK: - 위

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.dayLabel + " " + session.timeLabel).font(.headline)
            Text("길이 \(session.durationLabel) · 문장 \(rows.count)개")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 동작

    private var isBusy: Bool { model.isRecording || model.isFinishing }

    private func load() {
        guard let csv = session.csvURL,
              let content = try? String(contentsOf: csv, encoding: .utf8) else { return }
        rows = SegmentLogCSV.parse(content)
        translations = SessionArchive.loadTranslations(id: session.id)
        player.setSource(url: session.audioURL, items: rows.map {
            PlaybackRange.Item(index: $0.index, start: $0.start, end: $0.end, endsSentence: $0.endsSentence)
        })
    }

    // MARK: - 번역 (PRD F6)

    private var hasUntranslated: Bool { rows.contains { translations[$0.index] == nil } }

    private var translateButtonTitle: String {
        if !translatingIDs.isEmpty { return "번역 중…" }
        if hasUntranslated { return translations.isEmpty ? "전체 번역" : "남은 문장 번역" }
        return settings.showTranslation ? "번역 숨기기" : "번역 보기"
    }

    private func translateButtonTapped() {
        if hasUntranslated {
            settings.showTranslation = true
            translate(rows)
        } else {
            settings.showTranslation.toggle()
        }
    }

    private func translate(_ targets: [SegmentLogCSV.Row]) {
        let pending = targets.filter { translations[$0.index] == nil && !translatingIDs.contains($0.index) }
        guard !pending.isEmpty else { return }
        let ids = pending.map(\.index)
        translatingIDs.formUnion(ids)
        translationError = nil
        Task { @MainActor in
            do {
                let results = try await model.translator.translate(pending.map(\.text))
                // 실시간 화면 등에서 그사이 저장한 번역과 합친다
                var merged = SessionArchive.loadTranslations(id: session.id).merging(translations) { _, mine in mine }
                for (id, text) in zip(ids, results) { merged[id] = text }
                translations = merged
                SessionArchive.saveTranslations(merged, id: session.id)
            } catch {
                translationError = error.localizedDescription
            }
            translatingIDs.subtract(ids)
        }
    }

    // MARK: - 사전 조회 (PRD F3)

    private func highlight(_ position: Int) -> ClosedRange<Int>? {
        guard let lookup, lookup.unitKey == "session-\(position)" else { return nil }
        return lookup.range
    }

    private func select(_ range: ClosedRange<Int>, row: SegmentLogCSV.Row, position: Int) {
        let words = SegmentCard.words(of: row)
        guard range.upperBound < words.count else { return }
        lookup = LookupRequest(unitKey: "session-\(position)", range: range,
                               selection: words[range].joined(separator: " "),
                               sentence: row.text, sessionID: session.id)
    }

    private func tap(_ position: Int) {
        guard !isBusy else { return }
        player.tap(position: position)
    }
}

/// 문장 카드: 구간 시각 · 원문 · (설정 시) 확정 이유
private struct SegmentCard: View {
    let row: SegmentLogCSV.Row
    let showReason: Bool
    let isCurrent: Bool
    let isPlaying: Bool
    var translation: String? = nil
    /// 범위 선택 모드: 조회 중인 단어 범위
    var highlighted: ClosedRange<Int>? = nil
    /// 범위 선택 모드일 때만 값이 있다: 단어를 고르면 호출
    var onSelectWords: ((ClosedRange<Int>) -> Void)? = nil
    var onSelectingChange: ((Bool) -> Void)? = nil

    static func words(of row: SegmentLogCSV.Row) -> [String] {
        row.text.split(separator: " ").map(String.init)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.fill")
                    .font(.caption)
                    .foregroundStyle(isCurrent ? Color.lcAccent : Color.secondary)
                Text("\(Self.clock(row.start))–\(Self.clock(row.end))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if showReason, let reason = row.reason {
                    Text(reason.label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(reason.isForcedSplit ? Color.orange.opacity(0.18) : Color(.tertiarySystemFill))
                        )
                        .foregroundStyle(reason.isForcedSplit ? Color.brown : Color.secondary)
                }
            }
            // 범위 선택을 켜고 꺼도 줄바꿈이 같도록 항상 같은 단어 배치로 그린다
            SelectableWords(words: Self.words(of: row),
                            color: isCurrent ? .lcAccent : .primary,
                            highlighted: highlighted,
                            trailing: row.continues ? "…" : nil,
                            onSelect: onSelectWords,
                            onSelectingChange: onSelectingChange)
            if let translation {
                Text(translation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityHint("눌러서 이 문장 구간 재생")
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
