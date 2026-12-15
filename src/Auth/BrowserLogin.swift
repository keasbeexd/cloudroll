import AuthenticationServices
import UIKit
import WebKit

/// Runs Login Flow v2 in a system browser sheet. The flow never redirects back to the
/// app, so the sheet is closed by us once polling returns a credential.
@MainActor
struct BrowserLogin {
    private let flow = LoginFlow()
    private let anchorProvider = KeyWindowAnchor()

    /// Throws `CancellationError` when the user closes the sheet. `privately` keeps Safari's
    /// cookies out, so adding a second account on the same server doesn't reuse the first.
    func signIn(server: URL, privately: Bool = false) async throws -> Credential {
        let start = try await flow.start(server: server)
        let polling = Task { try await flow.waitForCredential(start.poll) }

        // Safari doesn't know a certificate the user trusted or added in Cloudroll, so that
        // server's sign-in page opens in the app instead.
        if let host = ServerTrust.key(for: start.login),
           TrustedCertificates.shared.sha256(for: host) != nil || ClientIdentities.shared.has(host) {
            let page = InAppLoginPage(url: start.login, privately: privately) { polling.cancel() }
            guard let presenter = Self.topViewController() else {
                polling.cancel()
                throw LoginError.browserUnavailable
            }
            let sheet = UINavigationController(rootViewController: page)
            sheet.presentationController?.delegate = page
            presenter.present(sheet, animated: true)
            defer { sheet.dismiss(animated: true) }
            return try await polling.value
        }

        // Only called when the user dismisses the sheet before approving.
        let session = ASWebAuthenticationSession(url: start.login, callbackURLScheme: nil) { _, _ in
            polling.cancel()
        }
        session.presentationContextProvider = anchorProvider
        session.prefersEphemeralWebBrowserSession = privately
        guard session.start() else {
            polling.cancel()
            throw LoginError.browserUnavailable
        }
        defer { session.cancel() }
        return try await polling.value
    }

    private static func topViewController() -> UIViewController? {
        var top = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// Nextcloud's sign-in page in a web view that accepts the certificate the user trusted.
/// Closing it (Cancel or swiping down) stops the sign-in.
private final class InAppLoginPage: UIViewController, WKNavigationDelegate, UIAdaptivePresentationControllerDelegate {
    private let url: URL
    private let privately: Bool
    private let onCancel: () -> Void

    init(url: URL, privately: Bool, onCancel: @escaping () -> Void) {
        self.url = url
        self.privately = privately
        self.onCancel = onCancel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let configuration = WKWebViewConfiguration()
        // Like Safari's private session, so a second account on the same server signs in fresh.
        configuration.websiteDataStore = privately ? .nonPersistent() : .default()
        let webView = WKWebView(frame: view.bounds, configuration: configuration)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        view.addSubview(webView)
        title = url.host()
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?.onCancel()
            self?.dismiss(animated: true)
        })
        webView.load(URLRequest(url: url))
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onCancel()
    }

    func webView(
        _ webView: WKWebView,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        Task.detached {
            let (disposition, credential) = ServerTrust.handle(challenge)
            await MainActor.run { completionHandler(disposition, credential) }
        }
    }
}

private final class KeyWindowAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
