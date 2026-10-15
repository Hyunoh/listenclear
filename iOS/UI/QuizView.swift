import SwiftUI
import ListenCore

/// 퀴즈 탭 (PRD F3-2): 노트를 저장 순서대로 20개씩 묶은 세트 목록
struct QuizView: View {
    @ObservedObject var notes: NoteStore
    let dictionary: DictionaryService
    @State private var generating = false
    @State private var generateMessage: String?

    var body: some View {
        NavigationStack {
            List {
                let sets = QuizBuilder.sets(notes.items)
                if sets.isEmpty {
                    Text("노트에 저장한 단어·표현으로 퀴즈를 만듭니다. 먼저 실시간 화면이나 기록에서 ‘범위 선택’으로 단어를 찾아 노트에 저장해 주세요.")
                        .foregroundStyle(.secondary)
                } else {
                    Section {
                        ForEach(sets) { set in
                            NavigationLink {
                                QuizRunView(set: set, allNotes: notes.items)
                            } label: {
                                SetRow(set: set)
                            }
                        }
                    } footer: {
                        Text("저장한 순서대로 20개씩 한 세트입니다. 4지선다로 뜻·동의어·반의어를 섞어 묻습니다.")
                    }
                }
                materialSection
            }
            .navigationTitle("퀴즈")
        }
    }

    /// 동의어·반의어 문제 안내 (AI 키가 있어야 재료를 만든다)
    @ViewBuilder
    private var materialSection: some View {
        let missing = notes.itemsWithoutQuizMaterial
        if !notes.items.isEmpty && !missing.isEmpty {
            Section {
                if dictionary.hasClaudeKey {
                    Button {
                        Task {
                            generating = true
                            generateMessage = nil
                            let made = await notes.generateQuizMaterial(for: missing.map(\.id), using: dictionary)
                            generating = false
                            generateMessage = made == missing.count
                                ? "\(made)개 표현의 동의어·반의어 문제를 만들었습니다."
                                : "\(made)/\(missing.count)개를 만들었습니다. 나머지는 잠시 뒤 다시 시도해 주세요."
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if generating { ProgressView().controlSize(.small) }
                            Text("동의어·반의어 문제 만들기 (\(missing.count)개)")
                        }
                    }
                    .disabled(generating)
                    if let generateMessage { Text(generateMessage).font(.footnote).foregroundStyle(.secondary) }
                } else {
                    Text("지금은 ‘뜻’ 문제만 나옵니다. 설정 > AI 풀이에 Anthropic API 키를 넣으면 동의어·반의어 문제도 함께 나옵니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct SetRow: View {
    let set: QuizBuilder.QuizSet

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("세트 \(set.number)").font(.headline)
                Text("\(set.range.lowerBound)~\(set.range.upperBound)번 · \(set.items.count)개")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let recent = QuizScores.recent(for: set) {
                Text("최근 \(recent)").font(.subheadline.monospacedDigit()).foregroundStyle(Color.lcAccent)
            }
        }
    }
}

/// 세트별 최근 점수 (PRD F5-7). 세트 구성(첫 항목·개수)이 바뀌면 새 기록으로 본다.
enum QuizScores {
    private static func key(_ set: QuizBuilder.QuizSet) -> String {
        "quiz.recent.\(set.items.first?.id.uuidString ?? "")-\(set.items.count)"
    }

    static func recent(for set: QuizBuilder.QuizSet) -> String? {
        UserDefaults.standard.string(forKey: key(set))
    }

    static func record(correct: Int, total: Int, for set: QuizBuilder.QuizSet) {
        UserDefaults.standard.set("\(correct)/\(total)", forKey: key(set))
    }
}

private struct WrongAnswer: Identifiable {
    let question: QuizQuestion
    let picked: Int
    var id: Int { question.id }
}

/// 문제 풀이 → 결과 (점수, 틀린 문제 다시 보기, 틀린 것만 재도전)
struct QuizRunView: View {
    let set: QuizBuilder.QuizSet
    let allNotes: [NoteItem]

    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int?
    /// 힌트(한국어 뜻)를 펼친 보기 번호
    @State private var revealedHints: Set<Int> = []
    @State private var wrong: [WrongAnswer] = []
    @State private var finished = false
    /// 틀린 것만 다시 푸는 중인지 (점수는 세트 전체를 풀었을 때만 기록)
    @State private var retryingWrong = false

    var body: some View {
        Group {
            if finished {
                resultView
            } else if index < questions.count {
                questionView(questions[index])
            } else {
                ProgressView()
            }
        }
        .navigationTitle(retryingWrong ? "세트 \(set.number) · 틀린 문제" : "세트 \(set.number)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if questions.isEmpty { start(set.items, retry: false) } }
    }

    // MARK: - 문제

    private func questionView(_ q: QuizQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ProgressView(value: Double(index), total: Double(questions.count))
                Text("\(index + 1) / \(questions.count) · \(q.kind.label)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(q.expression).font(.system(.largeTitle, design: .serif).bold())
                Text(q.instruction).font(.headline)
                if q.kind == .meaning, !q.context.isEmpty {
                    Text("“\(q.context)”")
                        .font(.system(.footnote, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(q.choices.enumerated()), id: \.offset) { i, choice in
                    choiceRow(q, index: i, text: choice)
                }
                if picked != nil {
                    Button(index + 1 < questions.count ? "다음 문제" : "결과 보기") { next() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
            }
            .padding(16)
        }
    }

    /// 보기 한 줄: 번호 · 영문 뜻 (누르면 답) · ‘힌트’ 버튼 (누르면 이 보기만 한국어 뜻 표시)
    private func choiceRow(_ q: QuizQuestion, index i: Int, text: String) -> some View {
        let hint = q.hints[i]
        return HStack(alignment: .top, spacing: 8) {
            Button { if picked == nil { answer(i, q) } } label: {
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1)").font(.subheadline.bold()).frame(width: 18)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(text).multilineTextAlignment(.leading)
                        if let hint, revealedHints.contains(i) {
                            Text(hint).font(.callout).foregroundStyle(Color.lcAccent)
                        }
                    }
                    Spacer(minLength: 0)
                    if picked != nil, i == q.answerIndex { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    if picked == i, i != q.answerIndex { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if hint != nil {
                Button {
                    if revealedHints.contains(i) { revealedHints.remove(i) } else { revealedHints.insert(i) }
                } label: {
                    Text(revealedHints.contains(i) ? "숨김" : "힌트")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().strokeBorder(Color.lcAccent))
                        .foregroundStyle(Color.lcAccent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(i + 1)번 보기 한국어 뜻 \(revealedHints.contains(i) ? "숨기기" : "보기")")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(choiceColor(i, q)))
    }

    private func choiceColor(_ i: Int, _ q: QuizQuestion) -> Color {
        guard picked != nil else { return Color(.secondarySystemBackground) }
        if i == q.answerIndex { return Color.green.opacity(0.18) }
        if i == picked { return Color.red.opacity(0.15) }
        return Color(.secondarySystemBackground)
    }

    // MARK: - 결과

    private var resultView: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    Text("\(questions.count - wrong.count) / \(questions.count)")
                        .font(.system(size: 44, weight: .bold).monospacedDigit())
                    Text(wrong.isEmpty ? "모두 맞혔습니다!" : "틀린 문제 \(wrong.count)개")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                if !wrong.isEmpty {
                    Button("틀린 것만 다시 풀기") {
                        let ids = Set(wrong.map { $0.question.noteID })
                        start(set.items.filter { ids.contains($0.id) }, retry: true)
                    }
                }
                Button("세트 처음부터 다시") { start(set.items, retry: false) }
            }
            if !wrong.isEmpty {
                Section("틀린 문제 다시 보기") {
                    ForEach(wrong) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(item.question.expression) · \(item.question.kind.label)").font(.headline)
                            Text("정답: \(item.question.answer)").foregroundStyle(.green)
                            if let hint = item.question.hints[item.question.answerIndex] {
                                Text(hint).font(.footnote).foregroundStyle(.secondary)
                            }
                            Text("내 답: \(item.question.choices[item.picked])").foregroundStyle(.red)
                            if !item.question.context.isEmpty {
                                Text("“\(item.question.context)”")
                                    .font(.system(.footnote, design: .serif)).italic()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 진행

    private func start(_ items: [NoteItem], retry: Bool) {
        var rng = SystemRandomNumberGenerator()
        questions = QuizBuilder.questions(for: items, allNotes: allNotes, using: &rng)
        index = 0
        picked = nil
        revealedHints = []
        wrong = []
        finished = false
        retryingWrong = retry
    }

    private func answer(_ i: Int, _ q: QuizQuestion) {
        picked = i
        if i != q.answerIndex { wrong.append(WrongAnswer(question: q, picked: i)) }
    }

    private func next() {
        picked = nil
        revealedHints = []
        if index + 1 < questions.count {
            index += 1
        } else {
            finished = true
            if !retryingWrong {
                QuizScores.record(correct: questions.count - wrong.count, total: questions.count, for: set)
            }
        }
    }
}
