import SwiftUI
import UniformTypeIdentifiers

/// Adds, shows and removes the client certificate (mTLS) for one server. Used while signing
/// in, because the sign-in page itself may need it, and in Settings.
/// See docs/decisions/0015-client-certificates.md.
struct ClientCertificateSection: View {
    /// The server as `ServerTrust.key` names it; nil until the address is a valid https one.
    let serverKey: String?

    @State private var isChoosing = false
    @State private var pendingFile: Data?
    @State private var password = ""
    @State private var asksForPassword = false
    @State private var errorMessage: String?
    /// Bumped after every change so the row re-reads the Keychain.
    @State private var revision = 0

    private static let types: [UTType] = [.pkcs12, UTType(filenameExtension: "pfx")].compactMap { $0 }

    private var hasCertificate: Bool {
        _ = revision
        return serverKey.map(ClientIdentities.shared.has) ?? false
    }

    var body: some View {
        Section {
            if hasCertificate, let serverKey {
                Label("Certificate added", systemImage: "checkmark.seal")
                Button("Remove Certificate", role: .destructive) {
                    ClientIdentities.shared.forget(serverKey)
                    revision += 1
                }
            } else {
                Button {
                    isChoosing = true
                } label: {
                    Label("Add Client Certificate", systemImage: "key")
                }
                .disabled(serverKey == nil)
            }
        } header: {
            Text("Client certificate")
        } footer: {
            Text(serverKey == nil
                ? "Enter your server's address first. Only needed if your server asks every device for a certificate (mTLS)."
                : "Only needed if your server asks every device for a certificate (mTLS). Choose a .p12 or .pfx file. It stays in this device's Keychain.")
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: Self.types) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingFile = try Data(contentsOf: url)
                    password = ""
                    asksForPassword = true
                } catch {
                    errorMessage = error.localizedDescription
                }
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .alert("Certificate Password", isPresented: $asksForPassword) {
            SecureField("Password", text: $password)
            Button("Add") { add() }
            Button("Cancel", role: .cancel) { discard() }
        } message: {
            Text("The password that opens the certificate file. Cloudroll uses it once and doesn't keep it.")
        }
        .alert(
            "Couldn't Add Certificate",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func add() {
        defer { discard() }
        guard let serverKey, let pendingFile else { return }
        do {
            try ClientIdentities.shared.add(p12: pendingFile, password: password, for: serverKey)
            revision += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func discard() {
        pendingFile = nil
        password = ""
    }
}
