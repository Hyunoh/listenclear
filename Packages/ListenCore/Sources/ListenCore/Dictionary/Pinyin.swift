import Foundation

/// 중국어 병음 (기기 안에서 계산, 인터넷 불필요). 네이버 사전에 없을 때와 Watch 표시에 쓴다.
public enum Pinyin {
    /// 한자 → 성조 표시 병음 ("我们" → "wǒ men"). 한자가 없으면 빈 문자열.
    public static func of(_ text: String) -> String {
        let query = TextTokens.mandarinQuery(text)
        guard query.unicodeScalars.contains(where: \.properties.isIdeographic) else { return "" }
        let mutable = NSMutableString(string: query)
        _ = CFStringTransform(mutable as CFMutableString, nil, kCFStringTransformMandarinLatin, false)
        return (mutable as String).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
