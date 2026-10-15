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
}

/// 사전 결과 카드 (PRD F3, F3-1)
/// 표제어·품사·발음 · 뜻(한국어)·예문 · 출처 · Oxford에서 보기 · 노트에 저장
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

    var body: some View {
        NavigationStack {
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
                }
                .padding(16)
            }
            .navigationTitle(LookupText.normalize(request.selection))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            result = await dictionary.lookup(request.selection, sentence: request.sentence)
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
                sessionID: request.sessionID
            )
            notes.add(item)
            // AI 키가 있으면 동의어·반의어 문제 재료를 미리 만들어 둔다 (퀴즈 중에는 네트워크 불필요)
            if dictionary.hasClaudeKey {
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
