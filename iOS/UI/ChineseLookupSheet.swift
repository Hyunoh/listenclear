import SafariServices
import SwiftUI
import ListenCore

/// 중국어 단어 뜻 시트 (2026-10-29, 시뮬레이터 승인안)
/// - 위: 출처 칩(네이버 중국어사전 / 사전에 없음 · DeepL 번역), 닫기
/// - 단어·병음, 뜻 카드(번호·품사·한국어) 1~3개, 들었던 문장과 번역
/// - [노트에 저장] [네이버 중국어사전에서 보기] (앱 안 브라우저)
struct ChineseLookupSheet: View {
    let request: LookupRequest
    let dictionary: DictionaryService
    @ObservedObject var notes: NoteStore

    @Environment(\.dismiss) private var dismiss
    @State private var result: DictionaryService.ChineseResult?
    @State private var sentenceKorean: String?
    @State private var browser: BrowserPage?

    private var query: String { TextTokens.mandarinQuery(request.selection) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    sourceChip
                    if let result {
                        entryView(result)
                    } else {
                        loadingView
                    }
                    sentenceBox
                    buttons
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            sentenceKorean = request.sentenceKorean
            async let found = dictionary.lookupChinese(request.selection)
            if sentenceKorean == nil { sentenceKorean = await dictionary.translateChinese(request.sentence) }
            result = await found
        }
        .sheet(item: $browser) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
    }

    // MARK: - 부분

    private var sourceChip: some View {
        let source = result?.entry.source
        let naver = source == .naver
        let text = result == nil ? "찾는 중" : (naver ? DictionarySource.naver.label : "사전에 없음 · DeepL 번역")
        return Text(text)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(naver ? Color.naverGreen.opacity(0.14) : Color(.tertiarySystemFill)))
            .foregroundStyle(naver ? Color.naverGreen : Color.secondary)
    }

    private var loadingView: some View {
        VStack(spacing: 8) {
            Text(query).font(.system(size: 34, weight: .bold))
            Text(Pinyin.of(query)).font(.title3).foregroundStyle(Color.lcAccent)
            HStack(spacing: 6) {
                ProgressView()
                Text("네이버 중국어사전에서 찾는 중…").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func entryView(_ result: DictionaryService.ChineseResult) -> some View {
        let entry = result.entry
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.headword).font(.system(size: 34, weight: .bold))
                if let pinyin = entry.pinyin, !pinyin.isEmpty {
                    Text(pinyin).font(.title3).foregroundStyle(Color.lcAccent)
                }
            }
            if entry.senses.isEmpty {
                Text("뜻을 찾지 못했습니다. ‘네이버 중국어사전에서 보기’로 확인해 주세요.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(entry.senses.enumerated()), id: \.offset) { i, sense in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)").font(.subheadline).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sense.partOfSpeech ?? (entry.source == .deepl ? "DeepL 번역" : ""))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(sense.definition).font(.body)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(.separator)))
            }
            if let failure = result.naverFailure {
                // 실기기에서 네이버 화면 구조가 바뀌었는지 확인하기 위한 진단 문구
                Text("네이버 사전을 읽지 못해 DeepL 뜻으로 대신했습니다. (\(failure))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var sentenceBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(request.sentence).font(.body)
            if let sentenceKorean {
                Text(sentenceKorean).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
    }

    private var buttons: some View {
        let entry = result?.entry
        let definition = entry?.senses.map(\.definition).joined(separator: " / ") ?? ""
        let saved = entry.map { notes.contains(expression: $0.headword, definition: definition) } ?? false
        return HStack(spacing: 8) {
            Button {
                guard let entry, !entry.senses.isEmpty else { return }
                notes.add(NoteItem.mandarin(entry, heardSentence: request.sentence, sessionID: request.sessionID))
            } label: {
                Label(saved ? "노트에 저장됨" : "노트에 저장", systemImage: saved ? "checkmark" : "bookmark")
            }
            .buttonStyle(.borderedProminent)
            .disabled(entry?.senses.isEmpty ?? true || saved)

            Button {
                browser = BrowserPage(url: NaverZhParser.searchURL(entry?.headword ?? query))
            } label: {
                Text("네이버 중국어사전에서 보기").foregroundStyle(Color.naverGreen)
            }
            .buttonStyle(.bordered)
        }
        .font(.subheadline.weight(.semibold))
    }
}

/// 앱 안 브라우저로 열 주소
struct BrowserPage: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// 앱 안 브라우저 (네이버 중국어사전 보기)
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

extension Color {
    /// 네이버 초록 (네이버 사전 출처·버튼)
    static let naverGreen = Color(red: 0x03 / 255, green: 0xA9 / 255, blue: 0x4D / 255)
    /// 중국어 듣기 모드 표시 (언어 칩 ‘中’)
    static let mandarinRed = Color(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255)
}
