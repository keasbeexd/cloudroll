import Foundation

/// Which photos the main timeline shows. Albums, folders and other views are unaffected.
enum TimelineSource: String, CaseIterable, Identifiable {
    case all
    case cloud
    case phone

    static let storageKey = "timelineSource"

    /// Read from UserDefaults (thread-safe) so the local server can check it per request.
    static var current: TimelineSource {
        UserDefaults.standard.string(forKey: storageKey).flatMap(TimelineSource.init(rawValue:)) ?? .all
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: String(localized: "All photos")
        case .cloud: String(localized: "Nextcloud only")
        case .phone: String(localized: "This \(ThisDevice.name) only")
        }
    }

    var symbol: String {
        switch self {
        case .all: "photo.on.rectangle.angled"
        case .cloud: "cloud"
        case .phone: "iphone"
        }
    }

    /// The main timeline's day requests (the day list, `/days/<id>` for one day or
    /// `/days/<id>,<id>` for several, and POST) carry only layout parameters; any filter
    /// parameter (albums, folder, archive, …) means another view, which is never hidden.
    /// `hidden` is added for days that also have phone photos (so Memories can merge them with
    /// their server copies) and `nopreload` when it skips preloading; neither changes the view.
    static func isMainTimelineDays(method: String, path: String, queryNames: [String], webRoot: String) -> Bool {
        let layoutOnly: Set<String> = ["monthView", "reverse", "hidden", "nopreload"]
        let isDaysPath = [webRoot + "/index.php/apps/memories/api/days", webRoot + "/apps/memories/api/days"].contains { base in
            guard path.hasPrefix(base) else { return false }
            let rest = path.dropFirst(base.count)
            guard !rest.isEmpty else { return true }
            guard rest.hasPrefix("/") else { return false }
            let ids = rest.dropFirst().split(separator: ",", omittingEmptySubsequences: false)
            return !ids.isEmpty && ids.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
        }
        return isDaysPath && ["GET", "POST"].contains(method.uppercased()) && Set(queryNames).isSubset(of: layoutOnly)
    }
}
