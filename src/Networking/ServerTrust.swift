import CryptoKit
import Foundation
import Security

/// A server certificate iOS doesn't trust, for example a self-signed one, as shown to the
/// user before they choose to trust it.
struct UntrustedCertificate: Equatable, Identifiable, Sendable {
    /// The server it was presented by, as `ServerTrust.key` names it.
    let host: String
    /// SHA-256 of the certificate (its DER bytes), lowercase hex.
    let sha256: String

    var id: String { "\(host) \(sha256)" }

    /// "A6:38:5E:…", the form `openssl x509 -fingerprint -sha256` and browsers show.
    var fingerprint: String {
        stride(from: 0, to: sha256.count, by: 2).map { offset in
            let start = sha256.index(sha256.startIndex, offsetBy: offset)
            return sha256[start..<sha256.index(start, offsetBy: 2)].uppercased()
        }.joined(separator: ":")
    }
}

/// TLS server trust for connections to Nextcloud. Certificates iOS trusts are handled by
/// the system as before. A certificate it doesn't trust is accepted only if it is exactly
/// the one the user chose to trust for that server; anything else fails as usual, and is
/// remembered so the app can offer to trust it. See docs/decisions/0012-self-signed-certificates.md.
enum ServerTrust {
    enum Decision: Equatable {
        /// iOS trusts it: leave it to the system.
        case system
        /// iOS doesn't, but it's the certificate the user trusted for this server.
        case trustedByUser
        /// Neither: the connection fails.
        case untrusted(UntrustedCertificate)
    }

    /// "cloud.example.com", or "cloud.example.com:8443" for another port. Each server
    /// (host and port) has at most one trusted certificate.
    static func key(host: String, port: Int) -> String {
        let host = host.lowercased()
        return port <= 0 || port == 443 ? host : "\(host):\(port)"
    }

    static func key(for url: URL) -> String? {
        guard let host = url.host(), !host.isEmpty else { return nil }
        return key(host: host, port: url.port ?? 443)
    }

    /// `trusted` returns the SHA-256 the user trusted for a server, if any.
    static func decide(_ trust: SecTrust, host: String, port: Int, trusted: (String) -> String?) -> Decision {
        // Blocks while iOS checks, so never call this on the main thread.
        if SecTrustEvaluateWithError(trust, nil) { return .system }
        guard let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else {
            return .untrusted(UntrustedCertificate(host: key(host: host, port: port), sha256: ""))
        }
        let certificate = UntrustedCertificate(host: key(host: host, port: port), sha256: sha256(of: leaf))
        return trusted(certificate.host) == certificate.sha256 ? .trustedByUser : .untrusted(certificate)
    }

    /// Answers a URLSession or WKWebView authentication challenge.
    static func handle(_ challenge: URLAuthenticationChallenge) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        if space.authenticationMethod == NSURLAuthenticationMethodClientCertificate {
            // The server asks for a client certificate (mTLS): present the one added for it, if any.
            if let credential = ClientIdentities.shared.credential(for: key(host: space.host, port: space.port)) {
                return (.useCredential, credential)
            }
            return (.performDefaultHandling, nil)
        }
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust, let trust = space.serverTrust else {
            return (.performDefaultHandling, nil)
        }
        switch decide(trust, host: space.host, port: space.port, trusted: TrustedCertificates.shared.sha256) {
        case .system:
            return (.performDefaultHandling, nil)
        case .trustedByUser:
            return (.useCredential, URLCredential(trust: trust))
        case .untrusted(let certificate):
            TrustedCertificates.shared.noteRejected(certificate)
            // The system's own handling fails it with its usual certificate error.
            return (.performDefaultHandling, nil)
        }
    }

    static func sha256(of certificate: SecCertificate) -> String {
        let der = SecCertificateCopyData(certificate) as Data
        return SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    }

    /// URLSession configuration for Nextcloud connections. With App Transport Security
    /// off (it would refuse any certificate iOS doesn't trust), this keeps its TLS 1.2 floor.
    static func configure(_ configuration: URLSessionConfiguration) -> URLSessionConfiguration {
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        return configuration
    }

    /// For requests to Nextcloud outside the shell's proxy, in place of `URLSession.shared`.
    static let session = URLSession(
        configuration: configure(.default),
        delegate: ServerTrustDelegate.shared,
        delegateQueue: nil
    )
}

/// Session and task delegate that applies `ServerTrust` to every challenge.
final class ServerTrustDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let shared = ServerTrustDelegate()

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        ServerTrust.handle(challenge)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        ServerTrust.handle(challenge)
    }
}

/// The certificates the user trusted, one per server, in the Keychain (so they last as long
/// as the accounts, which are there too), and the last untrusted one each server presented.
final class TrustedCertificates: @unchecked Sendable {
    static let shared = TrustedCertificates()

    private static let service = "app.cloudroll.trusted-certificate"
    private let lock = NSLock()
    private var cache: [String: String]?
    private var rejected: [String: UntrustedCertificate] = [:]

    /// The SHA-256 trusted for a server key, if any.
    func sha256(for host: String) -> String? {
        lock.withLock {
            if cache == nil { cache = Self.loadAll() }
            return cache?[host]
        }
    }

    func trust(_ certificate: UntrustedCertificate) throws {
        try Self.write(certificate.sha256, for: certificate.host)
        lock.withLock {
            if cache == nil { cache = Self.loadAll() }
            cache?[certificate.host] = certificate.sha256
            rejected[certificate.host] = nil
        }
    }

    func forget(_ host: String) {
        SecItemDelete(Self.itemQuery(host) as CFDictionary)
        lock.withLock {
            cache?[host] = nil
            rejected[host] = nil
        }
    }

    func noteRejected(_ certificate: UntrustedCertificate) {
        guard !certificate.sha256.isEmpty else { return }
        lock.withLock { rejected[certificate.host] = certificate }
    }

    /// Clears what a server presented before, so a failed attempt can tell whether its own
    /// connection met an untrusted certificate.
    func clearRejected(_ host: String) {
        lock.withLock { rejected[host] = nil }
    }

    func rejected(_ host: String) -> UntrustedCertificate? {
        lock.withLock { rejected[host] }
    }

    private static func loadAll() -> [String: String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [:] }
        var all: [String: String] = [:]
        for item in items {
            guard let host = item[kSecAttrAccount as String] as? String,
                  let data = item[kSecValueData as String] as? Data else { continue }
            all[host] = String(decoding: data, as: UTF8.self)
        }
        return all
    }

    private static func write(_ sha256: String, for host: String) throws {
        SecItemDelete(itemQuery(host) as CFDictionary)
        var query = itemQuery(host)
        query[kSecValueData as String] = Data(sha256.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(operation: "save", status: status) }
    }

    private static func itemQuery(_ host: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: host,
        ]
    }
}

extension Error {
    /// The untrusted certificate behind this failure to reach `server`, if that's what it was.
    func untrustedCertificate(at server: URL) -> UntrustedCertificate? {
        guard self is URLError, let host = ServerTrust.key(for: server) else { return nil }
        return TrustedCertificates.shared.rejected(host)
    }
}
