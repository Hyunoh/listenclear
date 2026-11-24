import Foundation

/// 기록 텍스트 내보내기 (2026-11-24, PRD F6-6, TRD 11.7).
/// - 원문만: 기록 화면과 같은 문단 단위(`ParagraphGrouping`). 문단 안의 문장은 이어 쓰고, 문단 사이는 빈 줄.
/// - 원문 + 번역: 한 문장씩 원문 줄 → 번역 줄을 번갈아 넣고, 문장 사이는 빈 줄.
///
/// 번역은 발화 단위(CSV 한 줄)마다 저장되어 있다. 문장부호 없이 잘린 단위는 다음 단위와 한 문장으로 묶고,
/// 그 문장의 번역은 묶인 단위들의 번역을 이어 붙인다. 묶는 규칙은 다시 듣기의 문장 규칙(`PlaybackRange`)과 같고,
/// 문단 경계는 넘지 않는다.
public enum TranscriptExport {
    public enum Mode: String, CaseIterable, Sendable {
        /// 원문만
        case original
        /// 원문 + 번역 (문장마다 번갈아)
        case withTranslation
    }

    /// 문단마다, 그 안의 문장(단위 위치 범위) 목록. 위치는 `rows`의 위치다.
    public static func sentences(in rows: [SegmentLogCSV.Row]) -> [[Range<Int>]] {
        let items = rows.map {
            PlaybackRange.Item(index: $0.index, start: $0.start, end: $0.end, endsSentence: $0.endsSentence)
        }
        return ParagraphGrouping.group(items).map { paragraph in
            var result: [Range<Int>] = []
            var start = paragraph.lowerBound
            for i in paragraph.dropFirst() {
                let prev = items[i - 1]
                let joined = !prev.endsSentence
                    && items[i].start - prev.end < PlaybackRange.sentenceGapSec
                    && i - start < PlaybackRange.maxUnitsPerSentence
                if !joined {
                    result.append(start..<i)
                    start = i
                }
            }
            result.append(start..<paragraph.upperBound)
            return result
        }
    }

    /// 아직 번역이 없는 단위 번호 (글이 빈 단위는 제외). 번역 포함 내보내기 전에 채운다.
    public static func missingTranslations(rows: [SegmentLogCSV.Row], translations: [Int: String]) -> [Int] {
        rows.filter { !trimmed($0.text).isEmpty && translations[$0.index] == nil }.map(\.index)
    }

    /// 맨 위 한 줄. 예: `ListenClear 기록 · 10월 19일 (월) 오후 6:14 · 영어`
    public static func header(dateLabel: String, language: ListeningLanguage) -> String {
        "ListenClear 기록 · \(dateLabel) · \(languageName(language))"
    }

    /// 내보낼 글. `withTranslation`인데 번역이 빠진 단위가 있으면 nil
    /// (불완전한 번역을 내보내지 않는다, PRD F6-3).
    public static func text(rows: [SegmentLogCSV.Row],
                            translations: [Int: String],
                            language: ListeningLanguage,
                            dateLabel: String,
                            mode: Mode) -> String? {
        if mode == .withTranslation, !missingTranslations(rows: rows, translations: translations).isEmpty {
            return nil
        }
        var blocks: [String] = []
        for paragraph in sentences(in: rows) {
            switch mode {
            case .original:
                let all = paragraph.flatMap { Array($0) }
                let text = joinOriginal(all, rows: rows, language: language)
                if !text.isEmpty { blocks.append(text) }
            case .withTranslation:
                for sentence in paragraph {
                    let text = joinOriginal(Array(sentence), rows: rows, language: language)
                    guard !text.isEmpty else { continue }
                    let korean = sentence
                        .filter { !trimmed(rows[$0].text).isEmpty }
                        .compactMap { translations[rows[$0].index].map(trimmed) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    blocks.append(korean.isEmpty ? text : text + "\n" + korean)
                }
            }
        }
        let head = header(dateLabel: dateLabel, language: language)
        return ([head] + blocks).joined(separator: "\n\n") + "\n"
    }

    // MARK: - 내부

    private static func joinOriginal(_ positions: [Int], rows: [SegmentLogCSV.Row], language: ListeningLanguage) -> String {
        positions.map { trimmed(rows[$0].text) }
            .filter { !$0.isEmpty }
            .joined(separator: language.separator)
    }

    private static func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func languageName(_ language: ListeningLanguage) -> String {
        switch language {
        case .english: return "영어"
        case .mandarin: return "중국어"
        }
    }
}
