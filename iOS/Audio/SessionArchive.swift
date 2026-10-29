import Foundation
import ListenCore

/// Phase 0: 세션 오디오와 발화 단위 로그(CSV)를 Documents/Sessions 아래에 저장한다.
/// (정식 기록 저장(SwiftData)은 Phase 1에서 구현)
enum SessionArchive {
    static var root: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Sessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func newSessionID(date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: date)
    }

    static func audioURL(for id: String) -> URL { root.appendingPathComponent("\(id).m4a") }
    static func csvURL(for id: String) -> URL { root.appendingPathComponent("\(id)-segments.csv") }
    /// 한국어 번역 (발화 단위 번호 → 번역문)
    static func translationURL(for id: String) -> URL { root.appendingPathComponent("\(id)-ko.json") }

    /// 기록 정보 (듣기 언어). 2026-10-29 이전 기록에는 없다 → 영어.
    static func metaURL(for id: String) -> URL { root.appendingPathComponent("\(id)-meta.json") }

    private struct Meta: Codable { var language: ListeningLanguage }

    static func saveLanguage(_ language: ListeningLanguage, id: String) {
        guard let data = try? JSONEncoder().encode(Meta(language: language)) else { return }
        try? data.write(to: metaURL(for: id), options: .atomic)
    }

    static func loadLanguage(id: String) -> ListeningLanguage {
        guard let data = try? Data(contentsOf: metaURL(for: id)),
              let meta = try? JSONDecoder().decode(Meta.self, from: data) else { return .english }
        return meta.language
    }

    static func loadTranslations(id: String) -> [Int: String] {
        guard let data = try? Data(contentsOf: translationURL(for: id)),
              let stored = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: stored.compactMap { k, v in Int(k).map { ($0, v) } })
    }

    static func saveTranslations(_ translations: [Int: String], id: String) {
        let stored = Dictionary(uniqueKeysWithValues: translations.map { (String($0.key), $0.value) })
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? data.write(to: translationURL(for: id), options: .atomic)
    }

    @discardableResult
    static func saveCSV(_ units: [CommittedUnit], id: String) -> URL? {
        let url = csvURL(for: id)
        do {
            try SegmentLogCSV.make(units).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
