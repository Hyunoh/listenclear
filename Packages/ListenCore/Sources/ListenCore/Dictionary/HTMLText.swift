import Foundation

/// 아주 작은 HTML 도우미 (사전 페이지 해석용). 외부 라이브러리 없이 필요한 만큼만 다룬다.
enum HTMLText {
    /// `<tag ... class="… name …">`로 시작하는 첫 요소의 안쪽 HTML (같은 태그의 중첩을 세어 짝을 맞춘다)
    static func inner(tag: String, className: String, in html: Substring) -> Substring? {
        guard let open = openTag(tag: tag, className: className, in: html) else { return nil }
        return balancedInner(tag: tag, from: open.upperBound, in: html)
    }

    /// 조건에 맞는 모든 요소의 안쪽 HTML
    static func allInner(tag: String, className: String, in html: Substring) -> [Substring] {
        var results: [Substring] = []
        var rest = html
        while let open = openTag(tag: tag, className: className, in: rest) {
            guard let inner = balancedInner(tag: tag, from: open.upperBound, in: rest) else { break }
            results.append(inner)
            rest = rest[inner.endIndex...]
        }
        return results
    }

    /// 여는 태그의 위치
    static func openTag(tag: String, className: String, in html: Substring) -> Range<Substring.Index>? {
        let escaped = NSRegularExpression.escapedPattern(for: className)
        let pattern = "<\(tag)\\b[^>]*\\bclass=\"(?:[^\"]*\\s)?\(escaped)(?:\\s[^\"]*)?\"[^>]*>"
        return html.range(of: pattern, options: [.regularExpression, .caseInsensitive])
    }

    private static func balancedInner(tag: String, from start: Substring.Index, in html: Substring) -> Substring? {
        var depth = 1
        var cursor = start
        let openPattern = "<\(tag)\\b"
        let closeToken = "</\(tag)>"
        while cursor < html.endIndex {
            let rest = html[cursor...]
            let nextOpen = rest.range(of: openPattern, options: [.regularExpression, .caseInsensitive])
            guard let nextClose = rest.range(of: closeToken, options: .caseInsensitive) else { return nil }
            if let nextOpen, nextOpen.lowerBound < nextClose.lowerBound {
                depth += 1
                cursor = nextOpen.upperBound
            } else {
                depth -= 1
                if depth == 0 { return html[start..<nextClose.lowerBound] }
                cursor = nextClose.upperBound
            }
        }
        return nil
    }

    /// 태그를 지우고 HTML 엔티티를 풀어 보기 좋은 글로 만든다
    static func plain(_ html: Substring) -> String {
        var s = String(html).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " "]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
        // 숫자 엔티티 (&#8217; &#x2019;)
        while let r = s.range(of: "&#(x?)([0-9a-fA-F]+);", options: .regularExpression) {
            let token = s[r].dropFirst(2).dropLast()
            let value = token.hasPrefix("x") ? UInt32(token.dropFirst(), radix: 16) : UInt32(token, radix: 10)
            s.replaceSubrange(r, with: value.flatMap { Unicode.Scalar($0) }.map { String(Character($0)) } ?? "")
        }
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
