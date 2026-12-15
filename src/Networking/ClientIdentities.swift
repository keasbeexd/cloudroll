import Foundation
import Security

/// Client certificates (identities) for servers that require mTLS, one per server key as
/// `ServerTrust.key` names it. The identity lives in the Keychain; a generic password item per
/// server holds its persistent reference. See docs/decisions/0015-client-certificates.md.
final class ClientIdentities: @unchecked Sendable {
    static let shared = ClientIdentities()

    enum ImportError: LocalizedError {
        case wrongPassword
        case unreadable
        case noIdentity
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .wrongPassword: String(localized: "The password doesn't open this certificate file.")
            case .unreadable: String(localized: "This isn't a certificate file Cloudroll can read.")
            case .noIdentity: String(localized: "The file has no private key. Use a .p12 or .pfx file that includes it.")
            case .keychain(let status): String(localized: "The Keychain refused it (\(status)).")
            }
        }
    }

    private static let service = "app.cloudroll.client-identity"
    private let lock = NSLock()
    private var cache: [String: SecIdentity] = [:]

    /// The identity for a server key, if one was added.
    func identity(for host: String) -> SecIdentity? {
        lock.withLock {
            if let cached = cache[host] { return cached }
            guard let reference = Self.reference(for: host), let identity = Self.load(reference) else { return nil }
            cache[host] = identity
            return identity
        }
    }

    func has(_ host: String) -> Bool { identity(for: host) != nil }

    /// Opens a PKCS#12 file and keeps its identity for `host`, replacing any earlier one.
    func add(p12 data: Data, password: String, for host: String) throws {
        var items: CFArray?
        let status = SecPKCS12Import(data as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items)
        switch status {
        case errSecSuccess: break
        case errSecAuthFailed: throw ImportError.wrongPassword
        case errSecDecode, errSecUnknownFormat: throw ImportError.unreadable
        default: throw ImportError.keychain(status)
        }
        guard let first = (items as? [[String: Any]])?.first else { throw ImportError.noIdentity }
        guard let any = first[kSecImportItemIdentity as String] else { throw ImportError.noIdentity }
        let identity = any as! SecIdentity // CFTypeRef bridged as Any: the key's contract

        let reference = try Self.store(identity)
        try Self.writeReference(reference, for: host)
        lock.withLock { cache[host] = identity }
    }

    /// Forgets the server's identity, and deletes it from the Keychain unless another server uses it.
    func forget(_ host: String) {
        let reference = Self.reference(for: host)
        SecItemDelete(Self.itemQuery(host) as CFDictionary)
        lock.withLock { cache[host] = nil }
        guard let reference else { return }
        // Two persistent references to one item needn't be equal bytes, so compare the certificates.
        let gone = Self.load(reference).flatMap(Self.certificateData)
        let stillUsed = gone != nil && Self.allReferences().contains { other in
            Self.load(other).flatMap(Self.certificateData) == gone
        }
        if !stillUsed {
            SecItemDelete([
                kSecClass as String: kSecClassIdentity,
                kSecValuePersistentRef as String: reference,
            ] as CFDictionary)
        }
    }

    /// The URLCredential to answer a client certificate challenge with.
    func credential(for host: String) -> URLCredential? {
        // No persistence: URLCredentialStorage would keep using it after the user removed it.
        identity(for: host).map { URLCredential(identity: $0, certificates: nil, persistence: .none) }
    }

    // MARK: Keychain

    /// Adds the identity (or finds it, if the same one is already there) and returns its persistent reference.
    private static func store(_ identity: SecIdentity) throws -> Data {
        var query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecValueRef as String: identity,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecReturnPersistentRef as String: true,
        ]
        var result: CFTypeRef?
        var status = SecItemAdd(query as CFDictionary, &result)
        if status == errSecDuplicateItem {
            query[kSecAttrAccessible as String] = nil
            status = SecItemCopyMatching(query as CFDictionary, &result)
        }
        guard status == errSecSuccess, let reference = result as? Data else { throw ImportError.keychain(status) }
        return reference
    }

    private static func certificateData(_ identity: SecIdentity) -> Data? {
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { return nil }
        return SecCertificateCopyData(certificate) as Data
    }

    private static func load(_ reference: Data) -> SecIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecValuePersistentRef as String: reference,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let result else { return nil }
        return (result as! SecIdentity)
    }

    private static func reference(for host: String) -> Data? {
        var query = itemQuery(host)
        query[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func allReferences() -> [Data] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return [] }
        return result as? [Data] ?? []
    }

    private static func writeReference(_ reference: Data, for host: String) throws {
        SecItemDelete(itemQuery(host) as CFDictionary)
        var query = itemQuery(host)
        query[kSecValueData as String] = reference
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
