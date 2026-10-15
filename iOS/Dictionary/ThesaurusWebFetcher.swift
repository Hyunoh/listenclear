import Foundation
import WebKit
import ListenCore

/// Thesaurus.com 페이지를 앱 안의 보이지 않는 웹 화면(Safari와 같은 엔진)으로 열고,
/// 화면에 그려진 "Synonyms"·"Antonyms" 카드의 단어를 읽어 온다.
/// (원본 HTML만 받아서는 단어가 없었다 — 페이지가 열린 뒤 자바스크립트로 채워지는 것으로 보임, 2026-10-16 실측)
@MainActor
final class ThesaurusWebFetcher: NSObject, WKNavigationDelegate {
    static let shared = ThesaurusWebFetcher()

    private var webView: WKWebView?
    private var continuation: CheckedContinuation<ThesaurusResult?, Never>?
    private var pollTask: Task<Void, Never>?
    private var currentQuery = ""
    private var currentURL: URL?

    /// 카드 제목(Synonyms/Antonyms)마다 가장 가까운 카드 안의 단어 링크를 모은다
    private static let script = """
    (() => {
      const out = { synonyms: [], antonyms: [] };
      const skip = el => el.closest('nav, header, footer, button, a, [role="tab"], [role="tablist"]');
      const isHeading = el => /^(synonyms|antonyms)\\b/i.test((el.textContent || '').trim())
        && (el.textContent || '').trim().length < 40;
      const heads = Array.from(document.querySelectorAll('h1,h2,h3,h4,h5,h6,p,div,span,strong'))
        .filter(el => isHeading(el) && !skip(el) && !Array.from(el.children).some(isHeading));
      for (const h of heads) {
        const kind = /^antonym/i.test(h.textContent.trim()) ? 'antonyms' : 'synonyms';
        let card = h.parentElement;
        for (let i = 0; card && i < 6; i++) {
          if (card.querySelector('a[href*="/browse/"]')) break;
          card = card.parentElement;
        }
        if (!card) continue;
        // 동의어 카드와 반의어 카드를 한꺼번에 감싼 상자까지 올라갔으면 쓰지 않는다
        const kinds = new Set(Array.from(card.querySelectorAll('h1,h2,h3,h4,h5,h6,p,div,span,strong'))
          .filter(el => isHeading(el) && !skip(el)).map(el => /^antonym/i.test(el.textContent.trim())));
        if (kinds.size > 1) continue;
        card.querySelectorAll('a[href*="/browse/"]').forEach(a => {
          const t = (a.textContent || '').trim();
          if (t) out[kind].push(t);
        });
      }
      return JSON.stringify(out);
    })();
    """

    func fetch(_ query: String) async -> ThesaurusResult? {
        // 한 번에 하나씩 (앞의 요청이 끝나기를 기다린다)
        while continuation != nil { try? await Task.sleep(nanoseconds: 200_000_000) }
        let url = ThesaurusParser.searchURL(query)
        currentQuery = query
        currentURL = url
        let webView = self.webView ?? makeWebView()
        self.webView = webView
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            webView.load(URLRequest(url: url, timeoutInterval: 15))
            // 페이지가 다 그려질 때까지 0.5초마다 읽어 보고, 12초가 지나면 포기한다
            pollTask?.cancel()
            pollTask = Task { [weak self] in
                for _ in 0..<24 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    guard let self, !Task.isCancelled else { return }
                    if let result = await self.readPage() {
                        self.finish(result)
                        return
                    }
                }
                self?.finish(nil)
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

    private func readPage() async -> ThesaurusResult? {
        guard let webView,
              let json = try? await webView.evaluateJavaScript(Self.script) as? String else { return nil }
        return ThesaurusParser.fromWebResult(json, query: currentQuery, pageURL: currentURL)
    }

    private func finish(_ result: ThesaurusResult?) {
        pollTask?.cancel()
        pollTask = nil
        webView?.stopLoading()
        continuation?.resume(returning: result)
        continuation = nil
    }

    // 페이지를 아예 열지 못하면 바로 끝낸다
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {}
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
