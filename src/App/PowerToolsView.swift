import SwiftUI
import WebKit

/// Memories Power Tools' own web page, for servers that have that optional app. The page
/// is another developer's and runs at the server's real address, not in Cloudroll's local
/// shell, so it gets a separate web view that keeps nothing between visits.
struct PowerToolsView: View {
    let credential: Credential

    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            PowerToolsWebView(credential: credential, isLoading: $isLoading, failed: $failed)
                .overlay {
                    if failed {
                        Text("Couldn't open Memories Power Tools.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    } else if isLoading {
                        ProgressView()
                    }
                }
                .navigationTitle("Memories Power Tools")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

private struct PowerToolsWebView: UIViewRepresentable {
    let credential: Credential
    @Binding var isLoading: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(root: credential.server, isLoading: $isLoading, failed: $failed)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // The page's session cookie lives only as long as this screen.
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator

        // Nextcloud signs in from the app password on this one request and answers with
        // a session cookie, which the page's own requests then use. Later pages don't
        // carry the password.
        var request = URLRequest(url: ServerURL.powerTools(root: credential.server))
        request.setValue(credential.authorizationHeader, forHTTPHeaderField: "Authorization")
        webView.load(request)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let root: URL
        let isLoading: Binding<Bool>
        let failed: Binding<Bool>

        init(root: URL, isLoading: Binding<Bool>, failed: Binding<Bool>) {
            self.root = root
            self.isLoading = isLoading
            self.failed = failed
        }

        /// Stays on Power Tools' pages; any other link opens in the browser.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.absoluteString == "about:blank" || ServerURL.isPowerToolsPage(url, root: root) {
                return .allow
            }
            if navigationAction.navigationType == .linkActivated, url.scheme?.lowercased() == "https" {
                await UIApplication.shared.open(url)
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        /// Certificates the user trusted for this server work here as in the rest of the app.
        func webView(
            _ webView: WKWebView,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            // Evaluating a certificate can block, so it's done off the main thread.
            Task.detached {
                let (disposition, credential) = ServerTrust.handle(challenge)
                await MainActor.run { completionHandler(disposition, credential) }
            }
        }

        private func fail(_ error: Error) {
            // A link that was cancelled and sent to the browser isn't a failure.
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            DiagnosticsLog.record("power-tools", "Page failed: \(error.localizedDescription)")
            isLoading.wrappedValue = false
            failed.wrappedValue = true
        }
    }
}
