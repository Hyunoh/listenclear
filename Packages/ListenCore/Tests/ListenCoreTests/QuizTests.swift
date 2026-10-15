import XCTest
@testable import ListenCore

final class QuizTests: XCTestCase {
    private func notes(_ count: Int, korean: Bool = true, material: QuizMaterial? = nil) -> [NoteItem] {
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        return (0..<count).map { i in
            NoteItem(savedAt: base.addingTimeInterval(Double(i) * 60), expression: "word\(i)", partOfSpeech: "noun",
                     definition: "definition \(i)", korean: korean ? "뜻\(i)" : nil, example: nil,
                     heardSentence: "sentence \(i)", source: .oxford, sessionID: nil, quiz: material)
        }
    }

    func testSetsOfTwentyInSavedOrder() {
        XCTAssertTrue(QuizBuilder.sets([]).isEmpty)
        XCTAssertEqual(QuizBuilder.sets(notes(3)).map(\.items.count), [3])
        XCTAssertEqual(QuizBuilder.sets(notes(20)).map(\.items.count), [20])
        let sets = QuizBuilder.sets(Array(notes(41).reversed()))
        XCTAssertEqual(sets.map(\.items.count), [20, 20, 1])
        XCTAssertEqual(sets.map(\.range), [1...20, 21...40, 41...41])
        XCTAssertEqual(sets[0].items.first?.expression, "word0", "저장 순서대로")
        XCTAssertEqual(sets[2].items.first?.expression, "word40")
    }

    func testMeaningQuestionsUseEnglishDefinitionsWithKoreanHints() {
        var rng = SeededGenerator(seed: 1)
        let all = notes(25)
        let questions = QuizBuilder.questions(for: Array(all.prefix(20)), allNotes: all, using: &rng)
        XCTAssertEqual(questions.count, 20)
        for q in questions {
            XCTAssertEqual(q.kind, .meaning, "재료가 없으면 뜻 문제만")
            XCTAssertEqual(q.choices.count, 4)
            XCTAssertEqual(q.hints.count, 4)
            XCTAssertEqual(Set(q.choices).count, 4, "보기 중복 없음")
            let note = all.first { $0.id == q.noteID }!
            XCTAssertEqual(q.answer, note.definition, "정답은 영영 뜻")
            XCTAssertTrue(q.choices.allSatisfy { $0.hasPrefix("definition") }, "노트가 충분하면 다른 노트의 영영 뜻으로 보기를 만든다")
            for (choice, hint) in zip(q.choices, q.hints) {
                // "definition N" ↔ "뜻N"
                XCTAssertEqual(hint, "뜻" + choice.dropFirst("definition ".count))
            }
        }
    }

    func testFewNotesUseFallbackChoices() {
        var rng = SeededGenerator(seed: 2)
        let one = notes(1)
        let q = QuizBuilder.questions(for: one, allNotes: one, using: &rng)[0]
        XCTAssertEqual(q.choices.count, 4)
        XCTAssertEqual(Set(q.choices).count, 4)
        XCTAssertEqual(q.answer, "definition 0")
        XCTAssertEqual(q.hints[q.answerIndex], "뜻0")
        XCTAssertTrue(q.hints.allSatisfy { $0 != nil }, "기본 보기에도 한국어 힌트가 있다")

        let noKorean = notes(2, korean: false)
        let e = QuizBuilder.questions(for: noKorean, allNotes: noKorean, using: &rng)[0]
        XCTAssertEqual(e.choices.count, 4)
        XCTAssertNil(e.hints[e.answerIndex], "한국어 뜻이 없는 노트는 힌트가 없다")
    }

    func testSynonymAndAntonymUsedWhenMaterialExists() {
        let material = QuizMaterial(synonyms: ["big"], antonyms: ["small"],
                                    synonymDistractors: ["quick", "late", "soft", "dry"],
                                    antonymDistractors: ["huge", "red", "loud", "cold"])
        let all = notes(20, material: material)
        var kinds = Set<QuizKind>()
        var rng = SeededGenerator(seed: 3)
        for q in QuizBuilder.questions(for: all, allNotes: all, using: &rng) {
            kinds.insert(q.kind)
            XCTAssertEqual(Set(q.choices).count, 4)
            switch q.kind {
            case .synonym: XCTAssertEqual(q.answer, "big")
            case .antonym: XCTAssertEqual(q.answer, "small")
            case .meaning: break
            }
        }
        XCTAssertEqual(kinds, [.meaning, .synonym, .antonym], "세 유형을 섞어 낸다")
    }

    func testThesaurusMaterialWithoutDistractorsUsesOppositeAndFallbackWords() {
        // Thesaurus.com 재료: 동의어·반의어만 있고 오답 보기는 없다
        let material = ThesaurusResult(word: "happy", synonyms: ["glad", "cheerful", "joyful"], antonyms: ["sad", "miserable"]).quizMaterial
        let note = notes(1, material: material)
        var rng = SeededGenerator(seed: 5)
        var sawSynonym = false, sawAntonym = false
        for _ in 0..<30 {
            let q = QuizBuilder.questions(for: note, allNotes: note, using: &rng)[0]
            XCTAssertEqual(Set(q.choices).count, 4)
            switch q.kind {
            case .synonym:
                sawSynonym = true
                XCTAssertTrue(material.synonyms.contains(q.answer))
                XCTAssertEqual(q.choices.filter { material.synonyms.contains($0) }.count, 1, "다른 동의어는 오답으로 쓰지 않는다")
                XCTAssertTrue(q.choices.contains { material.antonyms.contains($0) }, "반의어를 오답으로 먼저 쓴다")
            case .antonym:
                sawAntonym = true
                XCTAssertTrue(material.antonyms.contains(q.answer))
                XCTAssertEqual(q.choices.filter { material.antonyms.contains($0) }.count, 1)
            case .meaning:
                break
            }
        }
        XCTAssertTrue(sawSynonym && sawAntonym)
    }

    func testNoAntonymsMeansNoAntonymQuestion() {
        let material = QuizMaterial(synonyms: ["big"], antonyms: [], synonymDistractors: [], antonymDistractors: [])
        var rng = SeededGenerator(seed: 4)
        let all = notes(5, material: material)
        XCTAssertFalse(QuizBuilder.questions(for: all, allNotes: all, using: &rng).contains { $0.kind == .antonym })
    }

    func testOldNotesWithoutQuizFieldStillDecode() throws {
        let json = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","savedAt":0,"expression":"go","definition":"to move","heardSentence":"","source":"oxford"}]"#
        let items = try JSONDecoder().decode([NoteItem].self, from: Data(json.utf8))
        XCTAssertNil(items[0].quiz)
    }
}
