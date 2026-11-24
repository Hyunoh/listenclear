import SwiftUI
import UniformTypeIdentifiers
import ListenCore

/// 기록 텍스트 내보내기 (2026-11-24, PRD F6-6).
/// 기록 상세의 공유 메뉴와 기록 목록 길게 누르기에서 연다.
/// - 원문만: 문단 단위 / 원문 + 번역: 한 문장씩 원문 → 번역
/// - 번역이 없는 문장이 있으면 그 문장만 DeepL로 번역해 저장한 뒤 내보낸다 (불완전한 번역은 내보내지 않음)
/// - 글로 공유한다 (공유 화면에서 복사·메모·카카오톡·메일). 파일로 받는 곳에는 .txt 파일 이름을 붙인다
/// - 미리보기는 문단(블록)마다 글 하나로 지연 표시하고, 내보낼 글은 바뀔 때만 한 번 만든다
///   (글 전체를 한 번에 그리면 글꼴 대체 계산으로 메인 스레드가 멈춘 적이 있다)
struct TranscriptExportSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let session: SessionFile

    /// 공유 파일 이름용 (ASCII만 쓰도록 로케일 고정)
    private static let fileNameFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HHmm"
        return f
    }()

    /// 마지막으로 고른 방식을 기억한다
    @AppStorage("export.includeTranslation") private var includeTranslation = false
    @State private var rows: [SegmentLogCSV.Row] = []
    @State private var translations: [Int: String] = [:]
    @State private var language: ListeningLanguage = .english
    @State private var translating = false
    @State private var translationError: String?
    /// 내보낼 글 (번역 포함인데 번역이 덜 됐으면 nil). 바뀔 때만 `refresh()`로 다시 만든다
    @State private var exportText: String?
    /// 미리보기용 블록 (내보낼 글을 빈 줄 기준으로 나눈 것)
    @State private var blocks: [String] = []

    private var mode: TranscriptExport.Mode { includeTranslation ? .withTranslation : .original }

    private var dateLabel: String { SessionDetailView.titleLabel(session.date) }

    private var shareFileName: String {
        "ListenClear \(Self.fileNameFormatter.string(from: session.date)).txt"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("내보낼 내용", selection: $includeTranslation) {
                    Text("원문만").tag(false)
                    Text("원문 + 번역").tag(true)
                }
                .pickerStyle(.segmented)

                Text(includeTranslation ? "한 문장씩 원문과 한국어 번역을 번갈아 넣습니다." : "기록 화면과 같이 문단 단위로 넣습니다.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                preview

                ShareLink(item: TranscriptShareItem(text: exportText ?? "", fileName: shareFileName),
                          subject: Text("ListenClear 기록 \(dateLabel)"),
                          preview: SharePreview("ListenClear 기록 \(dateLabel)")) {
                    Label("공유", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                // 기록이 없거나 번역이 덜 됐으면 공유할 수 없다
                .disabled(exportText == nil || rows.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .navigationTitle("텍스트 내보내기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear(perform: load)
        .onChange(of: includeTranslation) { _, on in
            refresh()
            if on { fillTranslations() }
        }
    }

    // MARK: - 미리보기

    @ViewBuilder
    private var preview: some View {
        ScrollView {
            // 보이는 블록만 배치한다
            LazyVStack(alignment: .leading, spacing: 8) {
                if rows.isEmpty {
                    Text("이 기록에는 문장 기록이 없습니다.")
                        .foregroundStyle(.secondary)
                } else if exportText != nil {
                    ForEach(blocks.indices, id: \.self) { i in
                        Text(blocks[i])
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if let translationError {
                    Text(translationError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Text("‘원문만’은 번역 없이 바로 내보낼 수 있습니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("번역 중…").foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemGroupedBackground)))
    }

    // MARK: - 동작

    private func load() {
        if let csv = session.csvURL, let content = try? String(contentsOf: csv, encoding: .utf8) {
            rows = SegmentLogCSV.parse(content)
        }
        language = SessionArchive.loadLanguage(id: session.id)
        translations = SessionArchive.loadTranslations(id: session.id)
        refresh()
        if includeTranslation { fillTranslations() }
    }

    /// 내보낼 글과 미리보기 블록을 다시 만든다 (기록·번역·언어·방식이 바뀐 뒤에만 부른다)
    private func refresh() {
        let text = TranscriptExport.text(rows: rows, translations: translations, language: language,
                                         dateLabel: dateLabel, mode: mode)
        exportText = text
        blocks = (text ?? "")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 번역이 없는 단위만 번역해 저장한다 (기록 상세의 번역과 같은 방식).
    /// 이어진 빠진 구간마다 요청하고, 앞뒤의 이미 번역된 단위도 문맥으로 함께 보낸다 (F6-5).
    private func fillTranslations() {
        let requests = TranscriptExport.fillRequests(rows: rows, translations: translations, language: language)
        guard !requests.isEmpty, !translating else { return }
        let source = language.deeplSourceCode
        translating = true
        translationError = nil
        Task { @MainActor in
            var filled: [Int: String] = [:]
            var failure: Error?
            for request in requests {
                do {
                    let results = try await model.translator.translate(
                        request.texts, leadingContext: request.leadingContext,
                        trailingContext: request.trailingContext, source: source)
                    for (id, text) in zip(request.ids, results) { filled[id] = text }
                } catch {
                    failure = error
                    break
                }
            }
            // 성공한 구간은 오류가 나도 저장한다. 그사이 다른 화면에서 저장한 번역과 합친다
            if !filled.isEmpty {
                var merged = SessionArchive.loadTranslations(id: session.id).merging(translations) { _, mine in mine }
                for (id, text) in filled { merged[id] = text }
                translations = merged
                SessionArchive.saveTranslations(merged, id: session.id)
            }
            refresh()
            if let failure {
                translationError = "번역하지 못했습니다: \(failure.localizedDescription)"
            } else if !TranscriptExport.missingTranslations(rows: rows, translations: translations).isEmpty {
                // 번역기가 빈 번역을 돌려준 경우 ‘번역 중…’에 멈춰 있지 않게 한다
                translationError = "일부 문장의 번역을 받지 못했습니다."
            }
            translating = false
        }
    }
}

/// 내보낼 글 (공유 화면으로 보낼 때 .txt 파일 이름을 붙인다)
/// 글만 보내면 받는 쪽에서 파일 이름·확장자를 알 수 없어 .data 파일로 저장되는 곳이 있다.
struct TranscriptShareItem: Transferable {
    let text: String
    /// 예: "ListenClear 2026-11-23 1159.txt" (ASCII만)
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { Data($0.text.utf8) }
            .suggestedFileName { $0.fileName }
    }
}
