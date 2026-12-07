import SwiftUI

extension View {
    /// Asks whether to trust a server certificate iOS doesn't trust, showing its SHA-256
    /// fingerprint so it can be compared with the server's. `onTrust` runs after "Trust".
    func certificatePrompt(
        _ certificate: Binding<UntrustedCertificate?>,
        onCancel: @escaping () -> Void = {},
        onTrust: @escaping (UntrustedCertificate) -> Void
    ) -> some View {
        let wasTrusted = certificate.wrappedValue.map { TrustedCertificates.shared.sha256(for: $0.host) != nil } ?? false
        return alert(
            wasTrusted ? String(localized: "Certificate Changed") : String(localized: "Trust This Certificate?"),
            isPresented: Binding(
                get: { certificate.wrappedValue != nil },
                set: { if !$0 { certificate.wrappedValue = nil } }
            ),
            presenting: certificate.wrappedValue
        ) { presented in
            Button("Trust") { onTrust(presented) }
            Button("Cancel", role: .cancel, action: onCancel)
        } message: { presented in
            Text(Self.message(for: presented, wasTrusted: wasTrusted))
        }
    }

    private static func message(for certificate: UntrustedCertificate, wasTrusted: Bool) -> String {
        let explanation = wasTrusted
            ? String(localized: "\(certificate.host) presented a different certificate from the one you trusted. If you didn't replace it, someone may be intercepting the connection.")
            : String(localized: "iOS doesn't trust the certificate of \(certificate.host), for example because it's self-signed. Only trust it if this is your own server and the fingerprint matches its certificate.")
        return explanation + "\n\nSHA-256\n" + certificate.fingerprint
    }
}
