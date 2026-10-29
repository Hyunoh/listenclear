import Foundation
import ListenCore

/// 노트(단어장) 저장소 (PRD F3-1). Documents/notes.json에 저장해 재설치해도 유지된다.
@MainActor
final class NoteStore: ObservableObject {
    @Published private(set) var items: [NoteItem] = []

    private let url: URL = {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("notes.json")
    }()

    init() {
        if let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            items = (try? decoder.decode([NoteItem].self, from: data)) ?? []
        }
    }

    var days: [NoteBook.Day] { NoteBook.groupedByDay(items) }

    /// 같은 날 같은 표현·같은 뜻은 한 번만 저장한다
    func contains(expression: String, definition: String) -> Bool {
        let today = Calendar.current.startOfDay(for: Date())
        return items.contains {
            $0.expression.caseInsensitiveCompare(expression) == .orderedSame && $0.definition == definition
                && Calendar.current.startOfDay(for: $0.savedAt) == today
        }
    }

    func add(_ item: NoteItem) {
        guard !contains(expression: item.expression, definition: item.definition) else { return }
        items.append(item)
        save()
    }

    func setQuizMaterial(_ material: QuizMaterial, for id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].quiz = material
        save()
    }

    /// 동의어·반의어 문제 재료가 아직 없는 노트
    /// 퀴즈는 영어 노트만 출제한다 (중국어 퀴즈는 사용자가 원할 때 추가, 2026-10-29)
    var englishItems: [NoteItem] { items.filter { !$0.isMandarin } }

    var itemsWithoutQuizMaterial: [NoteItem] { englishItems.filter { $0.quiz == nil } }

    /// Thesaurus.com에서 동의어·반의어를 가져와 퀴즈 재료로 붙인다 (실패하면 그대로 두고 뜻 문제만 낸다)
    func generateQuizMaterial(for ids: [UUID], using dictionary: DictionaryService) async -> Int {
        var made = 0
        for id in ids {
            guard let note = items.first(where: { $0.id == id }), note.quiz == nil,
                  let material = await dictionary.quizMaterial(for: note) else { continue }
            setQuizMaterial(material, for: id)
            made += 1
        }
        return made
    }

    func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
