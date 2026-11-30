import Foundation

enum MemoriesSource: Equatable {
    /// Memories loaded straight from the server (Memories ≤ 8, or a manifest we can't verify).
    case direct(URL)
    /// Memories served by the local shell (Memories 9+), with Nextcloud's web root.
    case shell(URL, webRoot: String)
}

/// Owns the app's single local server and decides how Memories is loaded.
@MainActor
final class ShellHost {
    static let shared = ShellHost()

    let server = LocalServer()
    private var handler: LocalRequestHandler?

    /// The running shell's proxy, for native downloads.
    var proxy: UpstreamProxy? { handler?.proxy }

    /// What native uploads need: the proxy, the Nextcloud user and web root.
    var uploadContext: (proxy: UpstreamProxy, user: String, webRoot: String)? {
        guard let handler, let user = handler.shell.user else { return nil }
        return (handler.proxy, user, handler.shell.webRoot)
    }

    /// HttpOnly, so scripts in the page can't read the secret.
    var authCookie: HTTPCookie? {
        HTTPCookie(properties: [
            .domain: "127.0.0.1",
            .path: "/",
            .name: LocalAuthGuard.cookieName,
            .value: server.authGuard.secret,
            HTTPCookiePropertyKey("HttpOnly"): "TRUE",
        ])
    }

    /// Returns the source and, when the shell couldn't be used, why.
    func prepare(_ credential: Credential) async throws -> (source: MemoriesSource, notice: String?) {
        var timer = StepTimer()
        // One connection for describe, the request token and everything the shell proxies.
        let proxy = try UpstreamProxy(credential: credential)
        let info = try await NextcloudAPI.describeMemories(credential, session: proxy.session)
        timer.mark("describe")
        let direct = try info.entry(for: credential.server)
        guard let envelope = info.jsManifest else {
            await stop()
            return (.direct(direct), nil)
        }

        do {
            let assets = try SignedManifest.verify(envelope)
            // Fetching the token now starts Nextcloud's session while the assets are
            // checked, instead of when the page asks for it.
            let token = PrefetchedToken(proxy: proxy, webRoot: info.webRoot)
            let directory = try await AssetStore.appDefault().snapshot(for: assets) {
                try await NextcloudAPI.memoriesScriptBase(credential, page: direct, session: proxy.session)
            }
            timer.mark("assets")
            let entry = try await start(proxy: proxy, token: token, info: info, assets: directory)
            timer.mark("local server")
            DiagnosticsLog.record("timing", "Shell ready in \(timer.summary)")
            return (.shell(entry, webRoot: info.webRoot), nil)
        } catch let error as ManifestError {
            await stop()
            return (.direct(direct), String(localized: "Using Memories' web interface: \(error.localizedDescription)"))
        } catch let error as AssetIntegrityError {
            await stop()
            return (.direct(direct), String(localized: "Using Memories' web interface: \(error.localizedDescription)"))
        } catch MemoriesError.scriptsNotFound {
            await stop()
            return (.direct(direct), String(localized: "Using Memories' web interface: \(MemoriesError.scriptsNotFound.localizedDescription)"))
        }
    }

    /// iOS closes the listening socket while the app is in the background.
    func resume() async throws {
        guard let handler, !(await server.isRunning) else { return }
        try await server.start(handler: handler)
    }

    func stop() async {
        handler = nil
        await server.stop()
    }

    private func start(proxy: UpstreamProxy, token: PrefetchedToken, info: MemoriesInfo, assets: URL) async throws -> URL {
        let handler = LocalRequestHandler(
            authGuard: server.authGuard,
            assetDirectory: assets,
            proxy: proxy,
            shell: ShellConfig(info: info),
            localOrigin: server.origin,
            prefetchedToken: token
        )
        // Restart so a different account or Memories version takes effect.
        await server.stop()
        try await server.start(handler: handler)
        self.handler = handler

        let entryPath = LocalRouter(webRoot: info.webRoot).entryPath
        guard let entry = URL(string: server.origin.absoluteString + entryPath) else {
            throw ProxyError(reason: "invalid local entry path \(entryPath)")
        }
        return entry
    }
}

/// Durations of the steps of opening an account, for Diagnostics.
struct StepTimer {
    private let start = Date()
    private var last = Date()
    private var steps: [String] = []

    mutating func mark(_ step: String) {
        let now = Date()
        steps.append("\(step) \(Self.milliseconds(now.timeIntervalSince(last)))")
        last = now
    }

    /// e.g. "512 ms (describe 480 ms, assets 2 ms, local server 30 ms)".
    var summary: String {
        "\(Self.milliseconds(last.timeIntervalSince(start))) (\(steps.joined(separator: ", ")))"
    }

    static func milliseconds(_ interval: TimeInterval) -> String {
        "\(Int((interval * 1000).rounded())) ms"
    }
}

/// The request token for the first shell page, fetched while the app is still preparing.
actor PrefetchedToken {
    private var task: Task<String, Error>?

    init(proxy: UpstreamProxy, webRoot: String) {
        task = Task { try await proxy.requestToken(webRoot: webRoot) }
    }

    /// Hands the prefetch out once; later page loads fetch a fresh token.
    func take() -> Task<String, Error>? {
        defer { task = nil }
        return task
    }
}
