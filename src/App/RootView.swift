import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .environment(lock)
            .environment(model)
            .onChange(of: scenePhase, initial: true) { _, phase in
                lock.sceneChanged(to: phase)
                widgetsSceneChanged(to: phase)
            }
            .onOpenURL { url in
                guard let photo = WidgetLink.photo(from: url) else { return }
                Task { await PageState.shared.openPhoto(dayid: photo.dayid, fileid: photo.fileid) }
            }
            .alert("Cloudroll", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK") { model.errorMessage = nil }
            } message: {
                Text(model.errorMessage ?? "")
            }
    }

    /// Keeps the widgets current: a refresh when the app opens and when it leaves (which also
    /// hides the photos once the app lock is on), and a background refresh for later.
    private func widgetsSceneChanged(to phase: ScenePhase) {
        switch phase {
        case .active:
            Task { await WidgetRefresher.shared.refreshCurrent() }
        case .background:
            WidgetRefresher.shared.scheduleBackgroundTask()
            Task { await WidgetRefresher.shared.refreshCurrent() }
        default:
            break
        }
    }

    @ViewBuilder
    private var content: some View {
        if let account = model.current {
            SignedInView(account: account) {
                Task { await model.signOut(account.id) }
            }
            .id(model.session)
        } else {
            ServerSetupView(isBusy: model.isSigningIn) { input in
                Task { await model.signIn(serverInput: input) }
            }
        }
    }
}
