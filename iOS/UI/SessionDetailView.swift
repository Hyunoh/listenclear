import SwiftUI
import ListenCore

/// 세션 상세 (2026-10-20 개편): 대화 흐름이 보이도록 문단으로 묶어 보여 준다 (PRD F6).
/// - 위: `‹  10월 19일 (월) 오후 6:14  공유` 한 줄 (공유: 텍스트 내보내기·오디오·로그 CSV), 그 아래 번역 켜짐/꺼짐 작은 버튼과 사용법
/// - 가운데: 문단 카드. 2초 이상 쉰 곳에서 문단을 나눈다(`ParagraphGrouping`). 번역이 켜져 있으면 문단 아래 한국어.
///   문장(단어)을 짧게 누르면 그 문장을 다시 듣고(재생 중인 문장은 파란색), 단어를 길게 누르면 사전을 연다.
/// - 아래: 재생 범위(구간/문장) · 속도 · 이전/재생/다음 · 반복 (한 줄)
struct SessionDetailView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: SegmentPlayer
    let session: SessionFile

    @State private var rows: [SegmentLogCSV.Row] = []
    @State private var paragraphs: [Paragraph] = []
    @State private var translations: [Int: String] = [:]
    @State private var translatingIDs: Set<Int> = []
    @State private var translationError: String?
    @State private var lookup: LookupRequest?
    @State private var selectingWords = false
    /// 이 기록의 듣기 언어 (`<id>-meta.json`, 예전 기록은 영어)
    @State private var language: ListeningLanguage = .english
    /// 텍스트 내보내기 시트 (PRD F6-6)
    @State private var exporting = false

    var body: some View {
        VStack(spacing: 0) {
            toolRow
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        notices
                        if rows.isEmpty {
                            Text("이 세션에는 문장 기록이 없습니다.")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 60)
                        }
                        ForEach(paragraphs) { paragraph in
                            ParagraphCard(paragraph: paragraph,
                                          accented: accented(in: paragraph),
                                          highlighted: highlight(paragraph),
                                          language: language,
                                          translation: model.autoTranslate ? translation(of: paragraph) : nil,
                                          onTapWord: { word in tap(paragraph.positions[word]) },
                                          onSelectWords: { range in select(range, in: paragraph) },
                                          onSelectingChange: { selectingWords = $0 })
                                .id(paragraph.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .scrollDisabled(selectingWords)
                .onChange(of: player.playing) { _, playing in
                    guard let playing, playing.url == session.audioURL,
                          let paragraph = paragraphs.first(where: { $0.units.contains(playing.positions.lowerBound) })
                    else { return }
                    withAnimation { proxy.scrollTo(paragraph.id, anchor: .center) }
                }
            }
            PlaybackControls(player: player, url: session.audioURL, disabled: rows.isEmpty || isBusy, compact: true)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(Self.titleLabel(session.date) + (language == .mandarin ? " · 中" : ""))
                    .font(.footnote.weight(.semibold))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if session.csvURL != nil {
                        Button { exporting = true } label: { Label("텍스트 내보내기", systemImage: "doc.text") }
                    }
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
        .onChange(of: model.autoTranslate) { _, on in if on { translate(rows) } }
        .sheet(isPresented: $exporting, onDismiss: {
            // 내보내기에서 새로 번역한 문장을 화면에도 반영한다
            translations = SessionArchive.loadTranslations(id: session.id).merging(translations) { stored, _ in stored }
        }) {
            TranscriptExportSheet(session: session)
        }
        .sheet(item: $lookup) { request in
            if request.language == .mandarin {
                ChineseLookupSheet(request: request, dictionary: model.dictionary, notes: model.notes)
            } else {
                DictionarySheet(request: request, dictionary: model.dictionary, notes: model.notes)
            }
        }
    }

    // MARK: - 위

    /// 번역 켜짐/꺼짐 (재생 막대 버튼 크기) + 사용법 한 줄
    private var toolRow: some View {
        HStack(spacing: 8) {
            TranslateToggleButton(isOn: model.autoTranslate) { model.setAutoTranslate(!model.autoTranslate) }
            Text(language == .mandarin ? "문장 누르기 = 다시 듣기 · 단어 길게 누르기 = 뜻" : "문장 누르기 = 다시 듣기 · 단어 길게 누르기 = 사전")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var notices: some View {
        if let translationError {
            Text(translationError).font(.footnote).foregroundStyle(.red)
        }
        if let error = player.errorText {
            Text(error).font(.footnote).foregroundStyle(.red)
        }
        if isBusy {
            Text("녹음 중에는 다시 듣기를 할 수 없습니다. 녹음을 마친 뒤 이용해 주세요.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// 예: 10월 19일 (월) 오후 6:14
    static func titleLabel(_ date: Date) -> String {
        titleFormatter.string(from: date)
    }

    private static let titleFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 (E) a h:mm"
        return f
    }()

    // MARK: - 동작

    private var isBusy: Bool { model.isRecording || model.isFinishing }

    private func load() {
        guard let csv = session.csvURL,
              let content = try? String(contentsOf: csv, encoding: .utf8) else { return }
        rows = SegmentLogCSV.parse(content)
        language = SessionArchive.loadLanguage(id: session.id)
        translations = SessionArchive.loadTranslations(id: session.id)
        let items = rows.map {
            PlaybackRange.Item(index: $0.index, start: $0.start, end: $0.end, endsSentence: $0.endsSentence)
        }
        let lang = self.language
        paragraphs = ParagraphGrouping.group(items).map { Paragraph(units: $0, rows: rows, language: lang) }
        player.setSource(url: session.audioURL, items: items)
        if model.autoTranslate { translate(rows) }
    }

    /// 짧게 누른 문장을 다시 듣는다
    private func tap(_ position: Int) {
        guard !isBusy else { return }
        player.tap(position: position)
    }

    /// 문단 안에서 지금 재생 중인 문장의 단어 범위
    private func accented(in paragraph: Paragraph) -> Range<Int>? {
        guard let playing = player.playing, playing.url == session.audioURL else { return nil }
        let words = paragraph.positions.indices.filter { playing.positions.contains(paragraph.positions[$0]) }
        guard let first = words.first, let last = words.last else { return nil }
        return first..<(last + 1)
    }

    // MARK: - 번역 (PRD F6) — 실시간 화면과 같은 번역 켜짐/꺼짐을 따른다

    /// 문단의 번역 (아직 오지 않은 문장이 있으면 "번역 중…")
    private func translation(of paragraph: Paragraph) -> String {
        let parts = paragraph.units.map { translations[rows[$0].index] }
        if parts.contains(where: { $0 == nil }) {
            return translationError == nil ? "번역 중…" : "번역하지 못했습니다."
        }
        return parts.compactMap { $0 }.joined(separator: " ")
    }

    private func translate(_ targets: [SegmentLogCSV.Row]) {
        let pending = targets.filter { translations[$0.index] == nil && !translatingIDs.contains($0.index) }
        guard !pending.isEmpty else { return }
        let ids = pending.map(\.index)
        translatingIDs.formUnion(ids)
        translationError = nil
        Task { @MainActor in
            do {
                let results = try await model.translator.translate(pending.map(\.text), source: language.deeplSourceCode)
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

    private func unitKey(_ paragraph: Paragraph) -> String { "session-p\(paragraph.id)" }

    private func highlight(_ paragraph: Paragraph) -> ClosedRange<Int>? {
        guard let lookup, lookup.unitKey == unitKey(paragraph) else { return nil }
        return lookup.range
    }

    /// 고른 단어와, 그 단어가 들어 있는 문장(들)을 사전에 넘긴다
    private func select(_ range: ClosedRange<Int>, in paragraph: Paragraph) {
        guard range.upperBound < paragraph.words.count else { return }
        let units = paragraph.positions[range.lowerBound]...paragraph.positions[range.upperBound]
        let korean = units.compactMap { translations[rows[$0].index] }
        lookup = LookupRequest(unitKey: unitKey(paragraph), range: range,
                               selection: TextTokens.join(paragraph.words[range], language: language),
                               sentence: units.map { rows[$0].text }.joined(separator: language.separator),
                               sessionID: session.id, language: language,
                               sentenceKorean: korean.count == units.count ? korean.joined(separator: " ") : nil)
    }
}

/// 문단 하나: 묶인 문장 위치와, 단어마다 어느 문장(위치)에 속하는지
private struct Paragraph: Identifiable {
    /// 첫 문장 위치
    var id: Int { units.lowerBound }
    let units: Range<Int>
    let words: [String]
    /// `words`와 같은 길이: 각 단어가 속한 문장 위치
    let positions: [Int]
    /// 마지막 문장이 다음 기록으로 이어지는지 (… 표시)
    let continues: Bool

    init(units: Range<Int>, rows: [SegmentLogCSV.Row], language: ListeningLanguage) {
        self.units = units
        var words: [String] = []
        var positions: [Int] = []
        for position in units {
            // 영어는 띄어쓰기, 중국어는 단어 나누기 (CSV에는 글만 저장되어 있어 여기서 나눈다)
            for word in TextTokens.split(rows[position].text, language: language) {
                words.append(word)
                positions.append(position)
            }
        }
        self.words = words
        self.positions = positions
        continues = rows[units.upperBound - 1].continues
    }
}

/// 문단 카드: 원문(단어 배치) + 번역
private struct ParagraphCard: View {
    let paragraph: Paragraph
    let accented: Range<Int>?
    let highlighted: ClosedRange<Int>?
    let language: ListeningLanguage
    let translation: String?
    let onTapWord: (Int) -> Void
    let onSelectWords: (ClosedRange<Int>) -> Void
    let onSelectingChange: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SelectableWords(words: paragraph.words,
                            font: language == .mandarin ? .title3 : .system(.title3, design: .serif),
                            wordSpacing: language == .mandarin ? 0 : 5,
                            accented: accented,
                            highlighted: highlighted,
                            trailing: paragraph.continues ? "…" : nil,
                            onSelect: onSelectWords,
                            onSelectingChange: onSelectingChange,
                            onTapWord: onTapWord)
            if let translation {
                Text(translation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
        .accessibilityHint("문장을 누르면 다시 듣고, 단어를 길게 누르면 사전에서 찾습니다.")
    }
}
