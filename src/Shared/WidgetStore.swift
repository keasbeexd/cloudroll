import Foundation

/// A photo the widgets can show: its thumbnail is a file in the App Group container.
struct WidgetPhoto: Codable, Hashable, Sendable {
    let fileid: Int
    /// Days since 1970 (UTC) of the date taken, as Memories counts them.
    let dayid: Int
    let file: String

    var date: Date { Date(timeIntervalSince1970: TimeInterval(dayid) * 86_400) }
}

/// Everything the app hands to the widgets. The widgets never talk to the server or see the
/// account's password: the app fetches, writes thumbnails, and the widgets only read them
/// (decision 0013).
struct WidgetManifest: Codable, Sendable {
    /// The app lock is on, so no photos are kept in the container.
    var locked: Bool
    var updated: Date
    var onThisDay: [WidgetPhoto]
    var random: [WidgetPhoto]

    static let empty = WidgetManifest(locked: false, updated: .distantPast, onThisDay: [], random: [])
}

enum WidgetStore {
    static let groupID = "group.io.github.keasbeexd.cloudroll"
    static let onThisDayKind = "io.github.keasbeexd.cloudroll.widget.onthisday"
    static let randomKind = "io.github.keasbeexd.cloudroll.widget.random"

    /// Nil where the App Group isn't available (an unsigned or sideloaded build without it).
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "Widgets", directoryHint: .isDirectory)
    }

    private static let manifestName = "manifest.json"

    static func imageURL(_ photo: WidgetPhoto) -> URL? {
        directory?.appending(path: photo.file)
    }

    /// Nil when the app hasn't written anything yet (not signed in, or not opened since the update).
    static func load() -> WidgetManifest? {
        guard let url = directory?.appending(path: manifestName),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(WidgetManifest.self, from: data)
    }

    /// Writes the thumbnails and the manifest, then removes thumbnails no photo refers to.
    static func write(_ manifest: WidgetManifest, images: [String: Data]) throws {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        // Readable while the phone is locked: widgets render then too.
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        for (name, data) in images {
            try data.write(to: directory.appending(path: name), options: options)
        }
        try JSONEncoder().encode(manifest).write(to: directory.appending(path: manifestName), options: options)

        let keep = Set((manifest.onThisDay + manifest.random).map(\.file) + [manifestName])
        for name in (try? fm.contentsOfDirectory(atPath: directory.path)) ?? [] where !keep.contains(name) {
            try? fm.removeItem(at: directory.appending(path: name))
        }
    }

    /// Signed out, or the app lock turned on: nothing of the user's stays in the container.
    static func clear(locked: Bool) {
        try? write(WidgetManifest(locked: locked, updated: .now, onThisDay: [], random: []), images: [:])
    }
}

/// Which cached photos "On This Day" shows for a date.
enum OnThisDay {
    /// Photos from the same month and day in any year; with none, those within `window` days.
    static func photos(_ photos: [WidgetPhoto], on date: Date, window: Int = 3, calendar: Calendar = .current) -> [WidgetPhoto] {
        let today = dayOfYear(calendar.component(.month, from: date), calendar.component(.day, from: date))
        let ranked = photos.map { ($0, distance(from: today, to: $0)) }
        let exact = ranked.filter { $0.1 == 0 }.map(\.0)
        if !exact.isEmpty { return exact }
        return ranked.filter { $0.1 <= window }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    static func year(of photo: WidgetPhoto) -> Int {
        utc.component(.year, from: photo.date)
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    /// Position in a leap year, so February 29 has a place and every year lines up.
    private static func dayOfYear(_ month: Int, _ day: Int) -> Int {
        let reference = DateComponents(calendar: utc, year: 2000, month: month, day: day)
        guard let date = reference.date else { return 0 }
        return (utc.ordinality(of: .day, in: .year, for: date) ?? 1) - 1
    }

    private static func distance(from today: Int, to photo: WidgetPhoto) -> Int {
        let taken = dayOfYear(utc.component(.month, from: photo.date), utc.component(.day, from: photo.date))
        let gap = abs(today - taken)
        return min(gap, 366 - gap)
    }
}

/// The link a widget opens: `cloudroll://photo/<dayid>/<fileid>`. The app opens that photo in
/// Memories' viewer, which fetches the day itself (route fragment `#v/<dayid>/<fileid>`).
enum WidgetLink {
    static let scheme = "cloudroll"

    static func url(for photo: WidgetPhoto) -> URL? {
        URL(string: "\(scheme)://photo/\(photo.dayid)/\(photo.fileid)")
    }

    /// Only whole numbers are accepted, so a link from outside can't put anything else into the page's route.
    static func photo(from url: URL) -> (dayid: Int, fileid: Int)? {
        guard url.scheme == scheme, url.host() == "photo" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, let dayid = Int(parts[0]), let fileid = Int(parts[1]), fileid > 0 else { return nil }
        return (dayid, fileid)
    }
}
