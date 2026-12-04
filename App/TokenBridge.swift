import WebKit
import WidgetKit
import BonflowerKit

/// Copies the web app's sign-in (localStorage `bf.tokens`, `bf.current`, `bf.acct`) to the Keychain the widget reads.
/// No change to bonflower.com is needed: a script injected into the page reports those keys whenever the web app
/// writes them, on load, and whenever the page is shown again.
enum TokenBridge {
    static let name = "bfTokens"

    static let script = """
    (function () {
      var KEYS = { 'bf.tokens': 1, 'bf.current': 1, 'bf.acct': 1 };
      function send() {
        try {
          window.webkit.messageHandlers.\(name).postMessage({
            tokens: localStorage.getItem('bf.tokens'),
            current: localStorage.getItem('bf.current'),
            acct: localStorage.getItem('bf.acct')
          });
        } catch (e) {}
      }
      try {
        var set = Storage.prototype.setItem, remove = Storage.prototype.removeItem, clear = Storage.prototype.clear;
        Storage.prototype.setItem = function (k, v) { set.apply(this, arguments); if (this === window.localStorage && KEYS[k]) send(); };
        Storage.prototype.removeItem = function (k) { remove.apply(this, arguments); if (this === window.localStorage && KEYS[k]) send(); };
        Storage.prototype.clear = function () { clear.apply(this, arguments); if (this === window.localStorage) send(); };
      } catch (e) {}
      window.addEventListener('load', send);
      document.addEventListener('visibilitychange', function () { if (!document.hidden) send(); });
    })();
    """

    static func install(on uc: WKUserContentController, handler: WKScriptMessageHandler) {
        uc.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        uc.add(handler, name: name)
    }

    static func received(_ body: Any) {
        guard let d = body as? [String: Any] else { return }
        let creds = Credentials(rawTokens: d["tokens"] as? String, rawCurrent: d["current"] as? String, rawAccount: d["acct"] as? String)
        if CredentialStore.save(creds.isSignedIn ? creds : nil) {
            if !creds.isSignedIn { SummaryCache.save(nil) }   // signed out: the widget forgets your board too
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
