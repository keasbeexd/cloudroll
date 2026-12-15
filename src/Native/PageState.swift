import Foundation
import Photos
import WebKit

/// Keeps the values Memories reads synchronously from `window.nativex` (media permission,
/// device folders) current inside the page, and tells the page when phone photos change.
@MainActor
final class PageState {
    static let shared = PageState()

    weak var webView: WKWebView?
    private var observer: LibraryObserver?

    /// Injected at document start; folders follow once the page has loaded.
    static var initialScript: String {
        "window.__cloudrollNative = { hasMediaPermission: \(PhotoLibrary.hasAccess), localFolders: '[]' };"
    }

    func push() async {
        let folders = await PhotoLibrary.shared.folders()
        do {
            let json = String(decoding: try JSONEncoder().encode(folders), as: UTF8.self)
            await evaluate("window.__cloudrollNative = { hasMediaPermission: \(PhotoLibrary.hasAccess), localFolders: \(ShellPage.jsString(json)) };")
        } catch {
            DiagnosticsLog.shared.add("native", "Encoding device folders failed: \(error.localizedDescription)")
        }
        observeLibraryIfAllowed()
        await openPendingPhoto()
    }

    private var pendingPhoto: (dayid: Int, fileid: Int, since: Date)?

    /// Opens a photo in the viewer (a widget was tapped). If the page isn't ready, as when the
    /// app was started by the tap, it is tried again each time the page reports in, for 30 seconds.
    func openPhoto(dayid: Int, fileid: Int) async {
        pendingPhoto = (dayid, fileid, .now)
        await openPendingPhoto()
    }

    private func openPendingPhoto() async {
        guard let photo = pendingPhoto else { return }
        guard Date.now.timeIntervalSince(photo.since) < 30 else {
            pendingPhoto = nil
            return
        }
        guard let webView else { return }
        let script = "window.__cloudrollOpenPhoto ? window.__cloudrollOpenPhoto(\(photo.dayid), \(photo.fileid)) : false"
        if (try? await webView.evaluateJavaScript(script)) as? Bool == true {
            pendingPhoto = nil
        }
    }

    /// Memories caches local days and clears them on `nativex:db:updated` (src/native/days.ts),
    /// but only `memories:timeline:soft-refresh` makes the open timeline fetch them again.
    func libraryChanged() async {
        await PhotoLibrary.shared.invalidate()
        await evaluate("""
        window._nc_event_bus?.emit('nativex:db:updated', null);
        window._nc_event_bus?.emit('memories:timeline:soft-refresh', null)
        """)
    }

    /// The async API throws when a script's result can't be bridged (objects, undefined),
    /// so every script ends in a plain boolean.
    private func evaluate(_ script: String) async {
        guard let webView else { return }
        do {
            _ = try await webView.evaluateJavaScript(script + "; true")
        } catch {
            DiagnosticsLog.shared.add("native", "Updating the page failed: \(error.localizedDescription)")
        }
    }

    /// Server and phone days are both cached by Memories, so a source change needs a hard refresh.
    func refreshTimeline() async {
        await evaluate("""
        window._nc_event_bus?.emit('nativex:db:updated', null);
        window._nc_event_bus?.emit('memories:timeline:hard-refresh', null)
        """)
    }

    /// Memories' "Square grid mode" (`square_thumbs`) is a per-device setting it keeps in
    /// browser storage, through @nextcloud/browser-storage for the app "memories" with
    /// clearOnLogout (the volatile scope): `nextcloud_vol_<base64 "memories">_memories_<key>`.
    static let squareThumbsKey = "nextcloud_vol_" + Data("memories".utf8).base64EncodedString() + "_memories_square_thumbs"

    /// Nil while no page is loaded.
    func squareThumbs() async -> Bool? {
        guard let webView else { return nil }
        do {
            let value = try await webView.evaluateJavaScript("String(localStorage.getItem(\(ShellPage.jsString(Self.squareThumbsKey))))")
            return (value as? String) == "true"
        } catch {
            DiagnosticsLog.shared.add("native", "Reading Memories' square grid setting failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Memories reads the setting once at startup, so the page reloads to apply it.
    func setSquareThumbs(_ on: Bool) async {
        await evaluate("localStorage.setItem(\(ShellPage.jsString(Self.squareThumbsKey)), '\(on)'); location.reload()")
    }

    /// After access is first granted the timeline has to fetch days again.
    func reloadPage() {
        webView?.reload()
    }

    private func observeLibraryIfAllowed() {
        guard observer == nil, PhotoLibrary.hasAccess else { return }
        let observer = LibraryObserver()
        PHPhotoLibrary.shared().register(observer)
        self.observer = observer
    }
}

private final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in await PageState.shared.libraryChanged() }
    }
}
