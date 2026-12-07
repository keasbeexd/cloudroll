import Security
import XCTest
@testable import Cloudroll

final class ServerTrustTests: XCTestCase {
    /// `openssl x509 -fingerprint -sha256` of tests/Fixtures/self-signed-cloud.example.com.cer.
    private let fixtureSHA256 = "a6385ee6dcc4f6e106d84e873687e36571c713ad97c0c930ace38b0f7698d157"

    func testKeyLeavesOutTheDefaultPort() throws {
        XCTAssertEqual(ServerTrust.key(host: "Cloud.Example.com", port: 443), "cloud.example.com")
        XCTAssertEqual(ServerTrust.key(host: "cloud.example.com", port: 0), "cloud.example.com")
        XCTAssertEqual(ServerTrust.key(host: "192.168.1.16", port: 8443), "192.168.1.16:8443")
        XCTAssertEqual(ServerTrust.key(for: try XCTUnwrap(URL(string: "https://cloud.example.com/nc"))), "cloud.example.com")
        XCTAssertEqual(ServerTrust.key(for: try XCTUnwrap(URL(string: "https://192.168.1.16:8443"))), "192.168.1.16:8443")
    }

    func testFingerprintMatchesOpenSSL() {
        let certificate = UntrustedCertificate(host: "cloud.example.com", sha256: fixtureSHA256)
        XCTAssertEqual(
            certificate.fingerprint,
            "A6:38:5E:E6:DC:C4:F6:E1:06:D8:4E:87:36:87:E3:65:71:C7:13:AD:97:C0:C9:30:AC:E3:8B:0F:76:98:D1:57"
        )
    }

    func testSelfSignedCertificateIsUntrustedUntilTheUserTrustsIt() throws {
        let trust = try selfSignedTrust()
        XCTAssertEqual(
            ServerTrust.decide(trust, host: "cloud.example.com", port: 443) { _ in nil },
            .untrusted(UntrustedCertificate(host: "cloud.example.com", sha256: fixtureSHA256))
        )
        XCTAssertEqual(
            ServerTrust.decide(trust, host: "cloud.example.com", port: 443) { [fixtureSHA256] in
                $0 == "cloud.example.com" ? fixtureSHA256 : nil
            },
            .trustedByUser
        )
    }

    func testAnotherCertificateOrServerIsNotTrusted() throws {
        let trust = try selfSignedTrust()
        // The user trusted a different certificate for this server.
        XCTAssertEqual(
            ServerTrust.decide(trust, host: "cloud.example.com", port: 443) { _ in String(repeating: "0", count: 64) },
            .untrusted(UntrustedCertificate(host: "cloud.example.com", sha256: fixtureSHA256))
        )
        // The same certificate trusted for another port doesn't carry over.
        XCTAssertEqual(
            ServerTrust.decide(trust, host: "cloud.example.com", port: 8443) { [fixtureSHA256] in
                $0 == "cloud.example.com" ? fixtureSHA256 : nil
            },
            .untrusted(UntrustedCertificate(host: "cloud.example.com:8443", sha256: fixtureSHA256))
        )
    }

    func testOnlyNetworkErrorsReportTheRejectedCertificate() throws {
        let server = try XCTUnwrap(URL(string: "https://untrusted.example.com"))
        let certificate = UntrustedCertificate(host: "untrusted.example.com", sha256: fixtureSHA256)
        TrustedCertificates.shared.noteRejected(certificate)
        defer { TrustedCertificates.shared.clearRejected("untrusted.example.com") }

        XCTAssertEqual(URLError(.serverCertificateUntrusted).untrustedCertificate(at: server), certificate)
        XCTAssertNil(CancellationError().untrustedCertificate(at: server))
        TrustedCertificates.shared.clearRejected("untrusted.example.com")
        XCTAssertNil(URLError(.serverCertificateUntrusted).untrustedCertificate(at: server))
    }

    private func selfSignedTrust() throws -> SecTrust {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "self-signed-cloud.example.com", withExtension: "cer"))
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, try Data(contentsOf: url) as CFData))
        var trust: SecTrust?
        let status = SecTrustCreateWithCertificates(certificate, SecPolicyCreateSSL(true, "cloud.example.com" as CFString), &trust)
        XCTAssertEqual(status, errSecSuccess)
        return try XCTUnwrap(trust)
    }
}
