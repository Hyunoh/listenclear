import XCTest
@testable import ListenCore

final class ThesaurusTests: XCTestCase {
    func testParseFromHeadingsWithMultipleSenses() throws {
        let html = """
        <html><head><script>var x = "<h2>Synonyms for fake</h2><a href=\\"/browse/fake\\">fake</a>";</script></head><body>
        <nav><a href="/browse/trending">trending</a></nav>
        <h1>Synonyms &amp; Antonyms of happy</h1><a href="/browse/menu">menu</a>
        <section><h2>Synonyms for <strong>happy</strong></h2><p>adjective feeling good</p>
          <ul><li><a href="/browse/cheerful">cheerful</a></li><li><a href="/browse/glad">glad</a></li>
          <li><a href="https://www.thesaurus.com/browse/joyful"><span>joyful</span></a></li><li><a href="/browse/happy">happy</a></li></ul>
          <h3>Antonyms for happy</h3><ul><li><a href="/browse/sad">sad</a></li><li><a href="/browse/miserable">miserable</a></li></ul></section>
        <section><h2>Synonyms for happy</h2><p>adjective fortunate</p><a href="/browse/lucky">lucky</a><a href="/browse/glad">glad</a>
          <h2>Antonyms for happy</h2><a href="/browse/unlucky">unlucky</a></section>
        <section><h2>Words related to happy</h2><a href="/browse/smile">smile</a></section>
        </body></html>
        """
        let r = try XCTUnwrap(ThesaurusParser.parse(html: html, query: "happy"))
        XCTAssertEqual(r.synonyms, ["cheerful", "glad", "joyful", "lucky"], "중복·검색어 자신·관련어 영역 제외")
        XCTAssertEqual(r.antonyms, ["sad", "miserable", "unlucky"])
    }

    func testParseFromEmbeddedJSONFirst() throws {
        let html = """
        <html><body><h2>Synonyms for big</h2><a href="/browse/wrong">wrong</a>
        <script>window.INITIAL_STATE = {"searchData":{"tunaApiData":{"posTabs":[{"definition":"large",
        "synonyms":[{"similarity":"100","term":"large"},{"similarity":"100","term":"huge"},{"similarity":"50","term":"o\\u0027er"}],
        "antonyms":[{"similarity":"-100","term":"small"}]},{"definition":"important","synonyms":[{"term":"major"}],"antonyms":[]}]}}};</script>
        </body></html>
        """
        let r = try XCTUnwrap(ThesaurusParser.parse(html: html, query: "big"))
        XCTAssertEqual(r.synonyms, ["large", "huge", "o'er", "major"])
        XCTAssertEqual(r.antonyms, ["small"])
    }

    func testParseEscapedNextJSData() throws {
        // self.__next_f.push([1,"…{\"synonyms\":[{\"term\":\"function\"},{\"term\":\"use\"}],\"antonyms\":[{\"term\":\"misuse\"}]}…"])
        let html = #"<script>self.__next_f.push([1,"{"synonyms":[{"term":"function"},{"term":"use"}],"antonyms":[{"term":"misuse"}]}"])</script>"#
        let r = try XCTUnwrap(ThesaurusParser.parse(html: html, query: "application"))
        XCTAssertEqual(r.synonyms, ["function", "use"])
        XCTAssertEqual(r.antonyms, ["misuse"])
    }

    func testWebResult() throws {
        let r = try XCTUnwrap(ThesaurusParser.fromWebResult(#"{"synonyms":["function","use","function","application"],"antonyms":["misuse"]}"#,
                                                            query: "application"))
        XCTAssertEqual(r.synonyms, ["function", "use"])
        XCTAssertEqual(r.antonyms, ["misuse"])
        XCTAssertNil(ThesaurusParser.fromWebResult(#"{"synonyms":[],"antonyms":[]}"#, query: "x"))
        XCTAssertNil(ThesaurusParser.fromWebResult("not json", query: "x"))
    }

    func testNoResult() {
        XCTAssertNil(ThesaurusParser.parse(html: "<html><body><h1>No results found</h1></body></html>", query: "xyzzy"))
    }

    func testSearchURL() {
        XCTAssertEqual(ThesaurusParser.searchURL("look forward to").absoluteString, "https://www.thesaurus.com/browse/look%20forward%20to")
    }
}
