import XCTest
@testable import ListenCore

final class TranslationTests: XCTestCase {
    func testEndpointByKeyType() {
        XCTAssertEqual(DeepLAPI.endpoint(forKey: "abc-123:fx").host, "api-free.deepl.com")
        XCTAssertEqual(DeepLAPI.endpoint(forKey: "abc-123").host, "api.deepl.com")
    }

    func testRequestBody() throws {
        let request = try DeepLAPI.makeRequest(key: "k:fx", texts: ["Hi.", "How are you?"], context: "Hi. How are you?")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "DeepL-Auth-Key k:fx")
        let body = try JSONDecoder().decode(DeepLAPI.RequestBody.self, from: request.httpBody!)
        XCTAssertEqual(body.text, ["Hi.", "How are you?"])
        XCTAssertEqual(body.target_lang, "KO")
        XCTAssertEqual(body.source_lang, "EN")
        XCTAssertEqual(body.context, "Hi. How are you?")
    }

    func testParseSuccess() throws {
        let data = Data(#"{"translations":[{"detected_source_language":"EN","text":"안녕."},{"text":"잘 지내?"}]}"#.utf8)
        XCTAssertEqual(try DeepLAPI.parse(status: 200, data: data, sources: ["Hi.", "How are you?"]), ["안녕.", "잘 지내?"])
    }

    func testParseCountMismatchIsRejected() {
        let data = Data(#"{"translations":[{"text":"안녕. 잘 지내?"}]}"#.utf8)
        XCTAssertThrowsError(try DeepLAPI.parse(status: 200, data: data, sources: ["Hi.", "How are you?"])) {
            XCTAssertEqual($0 as? TranslationError, .countMismatch(expected: 2, got: 1))
        }
    }

    func testParseEmptyTranslationIsRejected() {
        let data = Data(#"{"translations":[{"text":"안녕."},{"text":" "}]}"#.utf8)
        XCTAssertThrowsError(try DeepLAPI.parse(status: 200, data: data, sources: ["Hi.", "How are you?"])) {
            XCTAssertEqual($0 as? TranslationError, .incomplete)
        }
    }

    func testParseHTTPErrors() {
        let data = Data(#"{"message":"Quota exceeded"}"#.utf8)
        XCTAssertThrowsError(try DeepLAPI.parse(status: 456, data: data, sources: ["Hi."])) {
            XCTAssertEqual($0 as? TranslationError, .http(status: 456, message: "Quota exceeded"))
            XCTAssertFalse(($0 as! TranslationError).isRetryable)
        }
        XCTAssertTrue(TranslationError.http(status: 503, message: nil).isRetryable)
    }

    func testBatchesCoverAllWithContext() {
        let texts = (0..<23).map { "s\($0)" }
        let batches = TranslationBatcher.batches(texts, size: 10, contextRadius: 2)
        XCTAssertEqual(batches.map(\.range), [0..<10, 10..<20, 20..<23])
        XCTAssertEqual(batches[1].context, (8..<22).map { "s\($0)" }.joined(separator: " "))
        XCTAssertEqual(batches[0].context?.hasPrefix("s0 "), true)
        XCTAssertTrue(TranslationBatcher.batches([], size: 10).isEmpty)
    }

    func testLeadingContextIsPrependedToFirstBatchOnly() {
        let batches = TranslationBatcher.batches(["c", "d"], size: 1, contextRadius: 1, leadingContext: "a b")
        XCTAssertEqual(batches.map(\.context), ["a b c d", "c d"])
    }

    func testTrailingContextIsAppendedToLastBatchOnly() {
        let batches = TranslationBatcher.batches(["c", "d"], size: 1, contextRadius: 1, trailingContext: "e f")
        XCTAssertEqual(batches.map(\.context), ["c d", "c d e f"])
    }

    func testSingleBatchGetsLeadingAndTrailingContext() {
        let batches = TranslationBatcher.batches(["c", "d"], size: 10, contextRadius: 1,
                                                 leadingContext: "a", trailingContext: "e")
        XCTAssertEqual(batches.map(\.context), ["a c d e"])
        // 문맥이 비어 있으면 붙이지 않는다
        XCTAssertEqual(TranslationBatcher.batches(["c"], size: 10, leadingContext: "", trailingContext: "").map(\.context), ["c"])
    }
}
