import SwiftUI

/// Cloudroll's own settings; Memories' settings stay in Memories.
struct SettingsView: View {
    let source: MemoriesSource?

    @Environment(AppLock.self) private var lock
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var icon = AppIcon.current
    @State private var showsAddAccount = false
    @State private var signingOut: Account?
    @State private var isTestFlight = true
    /// Memories' square grid setting; nil hides the row (no page loaded).
    @State private var squareThumbs: Bool?
    /// Whether the server has the optional Memories Power Tools app (0014).
    /// Nil while the check runs.
    @State private var hasPowerTools: Bool?
    @State private var showsPowerTools = false

    var body: some View {
        NavigationStack {
            List {
                accountsSection

                if let server = model.current?.credential.server {
                    ClientCertificateSection(serverKey: ServerTrust.key(for: server))
                }

                Section {
                    NavigationLink {
                        TipJarView()
                    } label: {
                        Label("Support Cloudroll", systemImage: "heart")
                    }
                    Link(destination: ReviewPrompt.writeReviewURL) {
                        Label("Rate Cloudroll", systemImage: "star")
                    }
                    if let joinURL = Beta.joinURL, !isTestFlight {
                        Link(destination: joinURL) {
                            Label("Join the Beta", systemImage: "testtube.2")
                        }
                    }
                }

                if let squareThumbs {
                    Section {
                        Toggle(isOn: Binding(get: { squareThumbs }, set: { on in
                            self.squareThumbs = on
                            Task { await PageState.shared.setSquareThumbs(on) }
                        })) {
                            Label("Square Thumbnails", systemImage: "square.grid.3x3")
                        }
                    } header: {
                        Text("Timeline")
                    } footer: {
                        Text("Shows every photo and video as a square, like the Photos app. This is Memories' Square grid mode, also under Explore → Settings.")
                    }
                }

                if model.current != nil {
                    Section {
                        if hasPowerTools == true {
                            Button {
                                showsPowerTools = true
                            } label: {
                                Label("Memories Power Tools", systemImage: "chart.bar.xaxis")
                            }
                        } else {
                            // Not installed (or not known yet): the row leads to the project's page instead.
                            Link(destination: ServerURL.powerToolsHomepage) {
                                HStack {
                                    Label("Memories Power Tools", systemImage: "chart.bar.xaxis")
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if hasPowerTools == nil {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "arrow.up.right")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(hasPowerTools == nil)
                        }
                    } footer: {
                        if hasPowerTools == true {
                            Text("An optional Nextcloud app from another developer, not part of Cloudroll. It shows camera, lens and exposure statistics for your photos.")
                        } else {
                            Text("An optional Nextcloud app from another developer, not part of Cloudroll. It shows camera, lens and exposure statistics for your photos. It isn't installed on your server: this opens its page on GitHub, which explains how to install it.")
                        }
                    }
                }

                Section {
                    Toggle(isOn: Binding(get: { lock.isEnabled }, set: { enabled in
                        Task { await lock.setEnabled(enabled) }
                    })) {
                        Label("Require \(AppLock.methodName)", systemImage: AppLock.methodSymbol)
                    }
                    .disabled(!AppLock.isAvailable)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(AppLock.isAvailable
                        ? "Cloudroll locks whenever you leave it. Your passcode works too."
                        : "Set a passcode in the Settings app to lock Cloudroll.")
                }

                Section {
                    // iOS's own page for Cloudroll, where its language is chosen.
                    Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                        HStack {
                            Label("Language", systemImage: "globe")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(Self.currentLanguage)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Cloudroll follows the language chosen for it in the Settings app. Memories follows the language in your Nextcloud account's personal settings.")
                }

                Section {
                    NavigationLink {
                        AppIconPicker(selected: $icon)
                    } label: {
                        HStack(spacing: 12) {
                            AppIconImage(icon: icon, size: 29)
                            Text("App Icon")
                        }
                    }
                }

                Section {
                    NavigationLink {
                        DiagnosticsView(source: source)
                    } label: {
                        Label("Diagnostics", systemImage: "stethoscope")
                    }
                    LabeledContent("Version", value: DiagnosticsView.appVersion)
                }
            }
            .navigationTitle("Cloudroll")
            .navigationBarTitleDisplayMode(.inline)
            .task { isTestFlight = await Beta.isTestFlight }
            .task { squareThumbs = await PageState.shared.squareThumbs() }
            .task {
                guard let credential = model.current?.credential else { return }
                hasPowerTools = await NextcloudAPI.hasPowerTools(credential)
            }
            .sheet(isPresented: $showsPowerTools) {
                if let credential = model.current?.credential {
                    PowerToolsView(credential: credential)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showsAddAccount) {
                ServerSetupView(
                    title: String(localized: "Add Account"),
                    isBusy: model.isSigningIn,
                    onCancel: { showsAddAccount = false }
                ) { input in
                    Task {
                        // Success opens the new account, which replaces this whole screen.
                        if await model.signIn(serverInput: input) { showsAddAccount = false }
                    }
                }
                .interactiveDismissDisabled(model.isSigningIn)
            }
            .confirmationDialog(
                "Sign out of \(signingOut?.address ?? "")?",
                isPresented: Binding(get: { signingOut != nil }, set: { if !$0 { signingOut = nil } }),
                titleVisibility: .visible,
                presenting: signingOut
            ) { account in
                Button("Sign Out", role: .destructive) {
                    Task { await model.signOut(account.id) }
                }
            } message: { _ in
                Text("Photos on this \(ThisDevice.name) aren't touched. Cloudroll forgets this account and revokes its app password.")
            }
        }
    }

    /// The language Cloudroll is shown in, named in that language (e.g. "Deutsch").
    private static var currentLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?.localizedCapitalized ?? code
    }

    private var accountsSection: some View {
        Section {
            ForEach(model.accounts) { account in
                Button {
                    guard account.id != model.currentID else { return }
                    Task { await model.open(account.id) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.title).foregroundStyle(.primary)
                            Text(account.address).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if account.id == model.currentID {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tint)
                                .accessibilityLabel("Current account")
                        }
                    }
                }
                // No destructive role: SwiftUI would animate the row away before the confirmation.
                .swipeActions {
                    Button("Sign Out") { signingOut = account }
                        .tint(.red)
                }
                .contextMenu {
                    Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        signingOut = account
                    }
                }
            }
            Button {
                showsAddAccount = true
            } label: {
                Label("Add Account", systemImage: "plus")
            }
        } header: {
            Text("Accounts")
        } footer: {
            if model.accounts.count > 1 {
                Text("Tap an account to switch. Swipe left to sign out.")
            }
        }
    }
}
