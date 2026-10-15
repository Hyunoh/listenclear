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
