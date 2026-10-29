import SwiftUI
import ListenCore

/// 사전 조회 요청 (고른 단어·구 + 들었던 문장)
struct LookupRequest: Identifiable, Equatable {
    let id = UUID()
    /// 고른 범위가 속한 문장 (강조 표시용)
    let unitKey: String
    let range: ClosedRange<Int>
    let selection: String
    let sentence: String
    let sessionID: String?
    /// 듣기 언어 (중국어면 `ChineseLookupSheet`를 연다)
    var language: ListeningLanguage = .english
    /// 들었던 문장의 한국어 번역 (이미 있으면 뜻 시트에 함께 보여 준다)
    var sentenceKorean: String? = nil
}

/// 사전 결과 카드 (PRD F3, F3-1)
/// - 첫 페이지: 표제어·품사·발음 · 뜻(한국어)·예문 · 출처 · Oxford에서 보기 · 노트에 저장
/// - 왼쪽으로 밀면 두 번째 페이지: Thesaurus.com 동의어·반의어 (노트 저장 시 퀴즈 재료로 함께 저장)
struct DictionarySheet: View {
    let request: LookupRequest
    let dictionary: DictionaryService
    @ObservedObject var notes: NoteStore

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var result: DictionaryService.Result?
    @State private var selectedSense = 0
    @State private var aiLoading = false
    @State private var aiError: String?
    @State private var page = 0
    @State private var thesaurus: ThesaurusResult?
    @State private var thesaurusLoaded = false

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        heard
                        if let result {
                            if let entry = result.entry {
                                entryView(entry, usedAI: result.usedAI)
                            } else {
                                notFound(result)
                            }
                        } else {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("‘\(request.selection)’ 찾는 중…").foregroundStyle(.secondary)
                            }
                            .padding(.top, 20)
                        }
                        Text("왼쪽으로 밀면 동의어·반의어(Thesaurus.com)가 나옵니다 →")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
                .tag(0)

                ScrollView {
                    thesaurusPage
                        .padding(16)
                        .padding(.bottom, 24)
                }
                .tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .navigationTitle(page == 0 ? LookupText.normalize(request.selection) : "동의어·반의어")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            result = await dictionary.lookup(request.selection, sentence: request.sentence)
            // 사전 표제어(기본형)로 동의어·반의어를 찾는다 (went → go)
            thesaurus = await dictionary.thesaurus(result?.entry?.headword ?? request.selection)
            thesaurusLoaded = true
        }
    }

    // MARK: - 동의어·반의어 페이지

    @ViewBuilder
    private var thesaurusPage: some View {
        let word = result?.entry?.headword ?? LookupText.normalize(request.selection)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(word).font(.title2.bold())
                Spacer()
                Text("Thesaurus.com")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green.opacity(0.15)))
                    .foregroundStyle(Color.green)
            }
            if !thesaurusLoaded {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("동의어·반의어 찾는 중…").foregroundStyle(.secondary)
                }
            } else if let thesaurus {
                wordGroup(title: "동의어 (Synonyms)", words: thesaurus.synonyms, color: .lcAccent)
                wordGroup(title: "반의어 (Antonyms)", words: thesaurus.antonyms, color: .orange)
                Text("노트에 저장하면 이 동의어·반의어가 퀴즈 문제로도 쓰입니다.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Thesaurus.com에서 동의어·반의어를 찾지 못했습니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Button { openURL(ThesaurusParser.searchURL(word)) } label: {
                Label("Thesaurus.com에서 보기", systemImage: "safari")
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private func wordGroup(title: String, words: [String], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            if words.isEmpty {
                Text("없음").font(.callout).foregroundStyle(.secondary)
            } else {
                WordFlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(words, id: \.self) { word in
                        Text(word)
                            .font(.callout)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(color.opacity(0.12)))
                            .foregroundStyle(color)
                    }
                }
            }
        }
    }

    // MARK: - 구성 요소

    private var heard: some View {
        Text(request.sentence)
            .font(.system(.footnote, design: .serif))
            .italic()
            .foregroundStyle(.secondary)
            .lineLimit(3)
    }

    @ViewBuilder
    private func entryView(_ entry: DictionaryEntry, usedAI: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(entry.headword).font(.title2.bold())
                if let pos = entry.partOfSpeech { Text(pos).font(.subheadline.italic()).foregroundStyle(.secondary) }
                Spacer()
                SourceBadge(source: entry.source)
            }
            let phonetics = [entry.phoneticBritish.map { "BrE \($0)" }, entry.phoneticAmerican.map { "NAmE \($0)" }].compactMap { $0 }
            if !phonetics.isEmpty {
                Text(phonetics.joined(separator: "   ")).font(.footnote).foregroundStyle(.secondary)
            }
            if usedAI {
                Text("Oxford Learner's 사전에 없어 AI 풀이로 보완했습니다.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }

        if let context = entry.meaningInContext, !context.isEmpty {
            Text(context)
                .font(.callout)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.lcAccent.opacity(0.08)))
        }

        if entry.senses.count > 1 {
            Text("들은 문장에 맞는 뜻을 눌러 고른 뒤 저장하세요.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(entry.senses) { sense in
            senseRow(sense, number: entry.senses.count > 1 ? sense.id + 1 : nil)
                .contentShape(Rectangle())
                .onTapGesture { selectedSense = sense.id }
        }

        HStack(spacing: 10) {
            saveButton(entry)
            if let url = entry.pageURL {
                Button { openURL(url) } label: { Label("Oxford에서 보기", systemImage: "safari") }
                    .buttonStyle(.bordered)
            }
        }
        .padding(.top, 4)

        if entry.source == .oxford {
            aiExplainButton
        }
    }

    private func senseRow(_ sense: DictionarySense, number: Int?) -> some View {
        let selected = sense.id == selectedSense
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let number { Text("\(number)").font(.caption.bold()).foregroundStyle(selected ? Color.lcAccent : .secondary) }
                Text(sense.definition).font(.body)
            }
            if let korean = sense.korean, !korean.isEmpty {
                Text(korean).font(.callout).foregroundStyle(Color.lcAccent)
            }
            ForEach(sense.examples, id: \.self) { example in
                Text("• \(example)").font(.system(.subheadline, design: .serif)).italic().foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected ? Color.lcAccent : Color(.separator), lineWidth: selected ? 1.5 : 0.5)
        )
    }

    private func saveButton(_ entry: DictionaryEntry) -> some View {
        let sense = entry.senses.first { $0.id == selectedSense } ?? entry.senses.first
        let saved = sense.map { notes.contains(expression: entry.headword, definition: $0.definition) } ?? true
        return Button {
            guard let sense else { return }
            let item = NoteItem(
                expression: entry.headword,
                partOfSpeech: entry.partOfSpeech,
                definition: sense.definition,
                korean: sense.korean,
                example: sense.examples.first,
                heardSentence: request.sentence,
                source: entry.source,
                sessionID: request.sessionID,
                // 동의어·반의어(Thesaurus.com)를 퀴즈 재료로 함께 저장한다 (퀴즈 중에는 네트워크 불필요)
                quiz: thesaurus?.quizMaterial
            )
            notes.add(item)
            if item.quiz == nil {
                // 아직 못 가져왔으면 저장 뒤에 가져와 붙인다
                Task { _ = await notes.generateQuizMaterial(for: [item.id], using: dictionary) }
            }
        } label: {
            Label(saved ? "노트에 저장됨" : "노트에 저장", systemImage: saved ? "checkmark" : "bookmark")
        }
        .buttonStyle(.borderedProminent)
        .disabled(saved)
    }

    /// Oxford 결과가 있어도, 들은 문장 속 뜻을 AI에게 따로 물을 수 있다
    @ViewBuilder
    private var aiExplainButton: some View {
        if dictionary.hasClaudeKey {
            Button {
                Task { await askAI() }
            } label: {
                HStack(spacing: 6) {
                    if aiLoading { ProgressView().controlSize(.small) }
                    Text("이 문장에서의 뜻 AI에게 묻기")
                }
            }
            .font(.footnote)
            .disabled(aiLoading)
            if let aiError { Text(aiError).font(.caption).foregroundStyle(.red) }
        }
    }

    private func askAI() async {
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        do {
            let explanation = try await dictionary.explain(LookupText.normalize(request.selection), sentence: request.sentence)
            guard var entry = result?.entry else { return }
            entry.meaningInContext = "🤖 " + explanation.meaningInContext + " (\(explanation.koreanMeaning))"
            result?.entry = entry
        } catch {
            aiError = error.localizedDescription
        }
    }

    @ViewBuilder
    private func notFound(_ result: DictionaryService.Result) -> some View {
        Text("사전 결과 없음").font(.headline)
        Text("Oxford Learner's 사전에서 ‘\(result.query)’을(를) 찾지 못했습니다.")
            .font(.callout).foregroundStyle(.secondary)
        if let error = result.aiError {
            Text(error).font(.footnote).foregroundStyle(.orange)
        }
        Button { openURL(LookupText.oxfordSearchURL(result.query)) } label: {
            Label("Oxford에서 직접 찾아보기", systemImage: "safari")
        }
        .buttonStyle(.bordered)
    }
}

private struct SourceBadge: View {
    let source: DictionarySource
    var body: some View {
        Text(source.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(source == .oxford ? Color.lcAccent.opacity(0.15) : Color.orange.opacity(0.18)))
            .foregroundStyle(source == .oxford ? Color.lcAccent : Color.brown)
    }
}
