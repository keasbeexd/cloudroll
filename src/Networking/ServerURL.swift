import Foundation

enum ServerURL {
    /// Normalizes a user-entered address to an https server root without a trailing slash.
    static func root(from input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty
        else { return nil }

        while components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    /// `/index.php/` works with and without pretty URLs enabled on the server. The web UI
    /// itself must be opened at the `baseUrl` this returns, because the Memories router
    /// only matches the form the server generates.
    static func memoriesDescribe(root: URL) -> URL {
        root.appending(path: "index.php/apps/memories/api/describe")
    }
}

/// Memories Power Tools, an optional Nextcloud app by another developer that adds camera
/// and lens statistics next to Memories. Cloudroll only links to its web page when the
/// server has it. See docs/decisions/0014-power-tools.md.
extension ServerURL {
    static let powerToolsApp = "memories_power_tools"

    /// Its page. `/index.php/` works with and without pretty URLs, as for Memories.
    static func powerTools(root: URL) -> URL {
        root.appending(path: "index.php/apps/\(powerToolsApp)/")
    }

    /// Whether `url` is a Power Tools page on `root`'s own server. The web view stays inside
    /// these; any other link leaves Cloudroll for the browser, so the app password that
    /// opened the first page is never sent anywhere else.
    static func isPowerToolsPage(_ url: URL, root: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let key = ServerTrust.key(for: url), key == ServerTrust.key(for: root)
        else { return false }
        var base = root.path
        while base.hasSuffix("/") {
            base.removeLast()
        }
        return ["/index.php/apps/\(powerToolsApp)", "/apps/\(powerToolsApp)"].contains { suffix in
            let prefix = base + suffix
            return url.path == prefix || url.path.hasPrefix(prefix + "/")
        }
    }
}

extension ServerURL {
    /// Where Power Tools is explained and downloaded, for servers that don't have it.
    static let powerToolsHomepage = URL(string: "https://github.com/km-coded/memories_power_tools")!
}
