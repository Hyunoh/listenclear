import Foundation
import WebKit
import ListenCore

/// 네이버 중국어사전 검색 결과를 앱 안의 보이지 않는 웹 화면으로 열고, 화면에 그려진 첫 결과의
/// 표제어·병음·뜻(품사)을 읽어 온다 (2026-10-29, 사용자 결정 ‘네이버 자동 읽기’).
/// 네이버 중국어사전은 주소에 `#/search?query=`가 붙는 JavaScript 화면이라 원본 HTML에는 내용이 없다
/// → `ThesaurusWebFetcher`와 같은 방식으로 읽는다. 해석은 ListenCore `NaverZhParser`.
///
/// 페이지 구조가 바뀌면 읽기가 실패할 수 있다. 그때는 DeepL 뜻으로 대신하고, 원인(`lastFailure`)을
/// 뜻 시트에 작게 보여 주어 실기기 화면만으로 고칠 위치를 알 수 있게 한다.
@MainActor
final class NaverZhWebFetcher: NSObject, WKNavigationDelegate {
    static let shared = NaverZhWebFetcher()

    struct Outcome {
        var entry: DictionaryEntry?
        /// 읽지 못한 이유 (진단용, 한국어 + 페이지 일부)
        var failure: String?
    }

    private var webView: WKWebView?
    private var continuation: CheckedContinuation<Outcome, Never>?
    private var pollTask: Task<Void, Never>?
    private var currentQuery = ""
    private var lastProbe = ""

    /// 검색 결과 목록(.component_keyword 안의 각 항목)에서 표제어·병음·뜻을 모은다.
    /// 클래스 이름은 네이버 사전 공통 화면 구조 기준이며, 바뀌면 여러 후보 중 맞는 것을 쓴다.
    private static let script = """
    (() => {
      const txt = el => ((el && (el.innerText || el.textContent)) || '').replace(/\\s+/g, ' ').trim();
      const rows = Array.from(document.querySelectorAll(
        '.component_keyword .row, [class*="component_keyword"] .row, .search_result .row, .entry_list .row'));
      const items = [];
      for (const row of rows.slice(0, 6)) {
        const wordEl = row.querySelector('.origin .link, .origin a, .origin strong, .entry a, a.link');
        const pyEl = row.querySelector('.pinyin, [class*="pinyin"], .pronounce, .listen_list .item');
        const means = [];
        row.querySelectorAll('.mean_list .mean_item, ul.mean_list > li, .mean_list li').forEach(li => {
          const pos = txt(li.querySelector('.word_class, .part_speech, [class*="word_class"]'));
          let t = txt(li.querySelector('.mean') || li);
          if (pos && t.startsWith(pos)) t = t.slice(pos.length).trim();
          t = t.replace(/^\\d+\\.\\s*/, '');
          if (t.length > 90) t = t.slice(0, 89) + '…';
          if (t) means.push({ pos, text: t });
        });
        const word = txt(wordEl).replace(/\\[.*?\\]/g, '').replace(/\\d+$/, '').trim();
        if (word || means.length) items.push({ word, pinyin: txt(pyEl).replace(/[\\[\\]]/g, ''), means });
      }
      const noResult = !!document.querySelector('.no_result, .component_no_result, [class*="no_result"], [class*="noresult"]');
      const probe = rows.length ? '' : (document.title + ' | ' + (document.body ? document.body.innerText : '').replace(/\\s+/g, ' ').slice(0, 160));
      return JSON.stringify({ items, noResult, probe });
    })();
    """

    private struct Probe: Decodable {
        let noResult: Bool?
        let probe: String?
    }

    func fetch(_ query: String) async -> Outcome {
        // 한 번에 하나씩 (앞의 요청이 끝나기를 기다린다)
        while continuation != nil { try? await Task.sleep(nanoseconds: 200_000_000) }
        currentQuery = query
        lastProbe = ""
        // 네이버 주소는 `#/search?query=` 뒷부분만 달라서, 같은 웹 화면을 다시 쓰면 앞 단어의 결과가
        // 잠깐 남아 그것을 읽을 수 있다 → 요청마다 새 웹 화면을 만든다.
        let webView = makeWebView()
        self.webView = webView
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            webView.load(URLRequest(url: NaverZhParser.searchURL(query), timeoutInterval: 15))
            // 페이지가 다 그려질 때까지 0.5초마다 읽어 보고, 15초가 지나면 포기한다
            pollTask?.cancel()
            pollTask = Task { [weak self] in
                for _ in 0..<30 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    guard let self, !Task.isCancelled else { return }
                    if let outcome = await self.readPage() {
                        self.finish(outcome)
                        return
                    }
                }
                guard let self else { return }
                let detail = self.lastProbe.isEmpty ? "결과 목록을 찾지 못함" : self.lastProbe
                self.finish(Outcome(entry: nil, failure: "네이버 사전을 15초 안에 읽지 못했습니다 (\(detail))"))
            }
        }
    }

    private func makeWebView() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        view.navigationDelegate = self
        return view
    }

    /// 결과를 읽었으면 Outcome, 아직 그려지는 중이면 nil
    private func readPage() async -> Outcome? {
        guard let webView,
              let json = try? await webView.evaluateJavaScript(Self.script) as? String else { return nil }
        if let entry = NaverZhParser.parse(json: json, query: currentQuery) {
            return Outcome(entry: entry, failure: nil)
        }
        if let data = json.data(using: .utf8), let probe = try? JSONDecoder().decode(Probe.self, from: data) {
            if probe.noResult == true { return Outcome(entry: nil, failure: "네이버 사전에 ‘\(currentQuery)’ 결과가 없습니다") }
            if let text = probe.probe, !text.isEmpty { lastProbe = text }
        }
        return nil
    }

    private func finish(_ outcome: Outcome) {
        pollTask?.cancel()
        pollTask = nil
        webView?.stopLoading()
        continuation?.resume(returning: outcome)
        continuation = nil
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {}
    // 페이지를 아예 열지 못하면 바로 끝낸다
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in self.finish(Outcome(entry: nil, failure: "네이버 사전을 열지 못했습니다: \(message)")) }
    }
}
