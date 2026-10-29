import SwiftUI
import ListenCore

/// 문장을 누르면 열리는 화면 (PRD F3-2, F3-5)
/// 1) 문장의 단어를 큼직한 버튼으로 보여 주고 → 2) 단어를 누르면 iPhone이 찾은 품사·뜻 1~2개와 ‘저장’ 버튼
struct WordLookupView: View {
    @EnvironmentObject private var model: WatchModel
    let sentence: String

    var body: some View {
        NavigationStack {
            Group {
                if let lookup = model.lookup {
                    DefinitionCard(lookup: lookup)
                } else {
                    wordPicker
                }
            }
            .toolbar {
                if model.lookup != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { model.closeLookup() } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("단어 다시 고르기")
                    }
                }
            }
        }
        .onDisappear { model.closeLookup() }
    }

    /// 영어는 띄어쓰기, 중국어는 단어 나누기 (중국어는 문장부호를 떼고 보여 준다)
    private var words: [String] {
        let tokens = TextTokens.split(sentence, language: model.language)
        guard model.language == .mandarin else { return tokens }
        return tokens.map(TextTokens.mandarinQuery).filter { !$0.isEmpty }
    }

    private var wordPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("뜻을 볼 단어를 누르세요").font(.system(size: 11)).foregroundStyle(.secondary)
                WordFlowLayout(spacing: 4, lineSpacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                        Button {
                            let query = model.language == .mandarin ? TextTokens.mandarinQuery(word) : LookupText.normalize(word)
                            if !query.isEmpty { model.lookUp(query, in: sentence) }
                        } label: {
                            Text(word)
                                .font(.system(size: 15))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.gray.opacity(0.3)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// 결과 카드: 표제어·품사 · 뜻 1~2개(한국어) · 저장
private struct DefinitionCard: View {
    @EnvironmentObject private var model: WatchModel
    let lookup: WatchLookup

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if let result = lookup.result, result.error == nil {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(result.headword).font(.system(size: 18, weight: .bold))
                        if let pinyin = result.pinyin, !pinyin.isEmpty {
                            // 중국어: 병음 (품사는 뜻마다 앞에 붙어 온다)
                            Text(pinyin).font(.system(size: 13)).foregroundStyle(.cyan)
                        } else if let pos = result.partOfSpeech {
                            Text(pos).font(.system(size: 12).italic()).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(Array(result.senses.enumerated()), id: \.offset) { i, sense in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(i + 1). \(sense.definition)").font(.system(size: 13))
                            if let korean = sense.korean {
                                Text(korean).font(.system(size: 13)).foregroundStyle(.cyan)
                            }
                        }
                    }
                    if let source = result.source {
                        Text(source).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    Button {
                        model.saveLookup()
                    } label: {
                        Label(result.saved ? "노트에 저장됨" : (lookup.saving ? "저장 중…" : "노트에 저장"),
                              systemImage: result.saved ? "checkmark" : "bookmark")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .disabled(result.saved || lookup.saving)
                    .padding(.top, 4)
                } else if let error = lookup.error {
                    Text(lookup.word).font(.system(size: 18, weight: .bold))
                    Text(error).font(.system(size: 13)).foregroundStyle(.yellow)
                } else {
                    Text(lookup.word).font(.system(size: 18, weight: .bold))
                    HStack(spacing: 6) {
                        ProgressView().frame(width: 20)
                        Text("iPhone에서 찾는 중…").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
