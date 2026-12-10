import BackgroundTasks
import Foundation
import WidgetKit

/// Keeps the widgets' photos current. The app does all the network work with the account's
/// credential and leaves thumbnails in the App Group container; the widgets only read them,
/// so nothing secret is shared with the extension and self-signed servers work the same
/// way as in the app (decision 0013).
@MainActor
final class WidgetRefresher {
    static let shared = WidgetRefresher()
    static let taskID = "io.github.keasbeexd.cloudroll.widget-refresh"

    private static let minimumInterval: TimeInterval = 3 * 3600

    private var isRefreshing = false
    private var lastRefresh: (account: UUID, date: Date)?

    /// Registers the background refresh; must run before the app finishes launching.
    func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskID, using: nil) { task in
            Task { @MainActor in
                let work = Task { await WidgetRefresher.shared.refreshCurrent(force: true) }
                task.expirationHandler = { work.cancel() }
                await work.value
                task.setTaskCompleted(success: !work.isCancelled)
                WidgetRefresher.shared.scheduleBackgroundTask()
            }
        }
    }

    func scheduleBackgroundTask() {
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            DiagnosticsLog.shared.add("widgets", "Background refresh not scheduled: \(error.localizedDescription)")
        }
    }

    /// Refreshes for the account that is open, unless that was done recently.
    func refreshCurrent(force: Bool = false) async {
        if UserDefaults.standard.bool(forKey: AppLock.enabledKey) {
            clear(locked: true)
            return
        }
        guard let accounts = try? AccountStore.load(),
              let id = AccountStore.currentID ?? accounts.first?.id,
              let account = accounts.first(where: { $0.id == id })
        else {
            clear(locked: false)
            return
        }
        if !force, let last = lastRefresh, last.account == id, Date().timeIntervalSince(last.date) < Self.minimumInterval {
            return
        }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let manifest = try await WidgetSync.fetch(for: account.credential)
            lastRefresh = (id, .now)
            try WidgetStore.write(manifest.manifest, images: manifest.images)
            WidgetCenter.shared.reloadAllTimelines()
        } catch is CancellationError {
            return
        } catch {
            DiagnosticsLog.shared.add("widgets", "Refresh failed: \(error.localizedDescription)")
        }
    }

    /// Signed out, or the app lock is on: widgets show a note instead of photos.
    func clear(locked: Bool) {
        lastRefresh = nil
        WidgetStore.clear(locked: locked)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// The network and file work, off the main actor.
private enum WidgetSync {
    /// Thumbnails are well under a megabyte each; this many keeps the cache small.
    static let onThisDayLimit = 30
    static let randomLimit = 24
    /// Years searched for "On this day", and days around the date, as in Memories' own page.
    static let yearsBack = 60
    static let windowDays = 3

    struct ServerPhoto: Decodable {
        let fileid: Int
        let etag: String
        let dayid: Int
    }

    struct DayCount: Decodable {
        let dayid: Int
        let count: Int
    }

    struct Fetched {
        var manifest: WidgetManifest
        var images: [String: Data]
    }

    static func fetch(for credential: Credential) async throws -> Fetched {
        let api = Memories(credential: credential)
        var onThisDay = try await api.onThisDay()
        let random = try await api.randomPhotos()
        onThisDay.shuffle()
        // Thumbnails are shared when a photo is in both lists.
        let wanted = Array(onThisDay.prefix(onThisDayLimit))
        let wantedRandom = Array(random.prefix(randomLimit))
        var images: [String: Data] = [:]
        var made: [Int: WidgetPhoto] = [:]
        for photo in wanted + wantedRandom where made[photo.fileid] == nil {
            try Task.checkCancellation()
            let name = "\(photo.fileid)-\(String(photo.etag.filter { $0.isLetter || $0.isNumber }.prefix(12))).jpg"
            let target = WidgetStore.directory?.appending(path: name)
            // A thumbnail from an earlier refresh is still right: the name carries the etag.
            if let target, FileManager.default.fileExists(atPath: target.path) {
                made[photo.fileid] = WidgetPhoto(fileid: photo.fileid, dayid: photo.dayid, file: name)
                continue
            }
            if let data = try? await api.thumbnail(of: photo) {
                images[name] = data
                made[photo.fileid] = WidgetPhoto(fileid: photo.fileid, dayid: photo.dayid, file: name)
            }
        }
        let manifest = WidgetManifest(
            locked: false,
            updated: .now,
            onThisDay: wanted.compactMap { made[$0.fileid] },
            random: wantedRandom.compactMap { made[$0.fileid] }
        )
        return Fetched(manifest: manifest, images: images)
    }

    /// Memories' API with the account's credential.
    struct Memories {
        let credential: Credential

        private var root: String {
            credential.server.appending(path: "index.php/apps/memories/api").absoluteString
        }

        private func request(_ url: URL, post: Data? = nil) -> URLRequest {
            var request = URLRequest(url: url, timeoutInterval: 30)
            request.setValue(HTTP.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue(credential.authorizationHeader, forHTTPHeaderField: "Authorization")
            request.setValue("true", forHTTPHeaderField: "OCS-APIRequest")
            if let post {
                request.httpMethod = "POST"
                request.httpBody = post
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            return request
        }

        private func decode<T: Decodable>(_ type: T.Type, _ request: URLRequest, context: String) async throws -> T {
            let (data, response) = try await ServerTrust.session.data(for: request)
            try HTTP.require(200, response, context: context)
            return try JSONDecoder().decode(type, from: data)
        }

        /// Photos from today's date (and a few days around it) in past years, found the way
        /// Memories' own "On this day" page does: a POST with every matching day id.
        func onThisDay() async throws -> [ServerPhoto] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let local = Calendar.current.dateComponents([.year, .month, .day], from: .now)
            guard let today = DateComponents(calendar: calendar, year: local.year, month: local.month, day: local.day).date else { return [] }
            var dayIDs: [Int] = []
            for years in 1...WidgetSync.yearsBack {
                for offset in -WidgetSync.windowDays...WidgetSync.windowDays {
                    guard let past = calendar.date(byAdding: .year, value: -years, to: today),
                          let day = calendar.date(byAdding: .day, value: offset, to: past)
                    else { continue }
                    dayIDs.append(Int(day.timeIntervalSince1970 / 86_400))
                }
            }
            let body = try JSONSerialization.data(withJSONObject: ["dayIds": dayIDs])
            return try await decode([ServerPhoto].self, request(URL(string: root + "/days")!, post: body), context: "Loading photos for the widgets")
        }

        /// Photos from a handful of days picked at random, weighted by how many photos each has.
        func randomPhotos() async throws -> [ServerPhoto] {
            let days = try await decode([DayCount].self, request(URL(string: root + "/days")!), context: "Loading photos for the widgets")
            guard !days.isEmpty else { return [] }
            var pool = days
            var chosen: [Int] = []
            while chosen.count < 10, !pool.isEmpty {
                let total = pool.reduce(0) { $0 + max($1.count, 1) }
                var pick = Int.random(in: 0..<total)
                let index = pool.firstIndex { day in
                    pick -= max(day.count, 1)
                    return pick < 0
                } ?? 0
                chosen.append(pool.remove(at: index).dayid)
            }
            let ids = chosen.map(String.init).joined(separator: ",")
            var photos = try await decode([ServerPhoto].self, request(URL(string: root + "/days/" + ids)!), context: "Loading photos for the widgets")
            photos.shuffle()
            return photos
        }

        func thumbnail(of photo: ServerPhoto) async throws -> Data {
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&=+#")
            let etag = photo.etag.addingPercentEncoding(withAllowedCharacters: allowed) ?? photo.etag
            // `a=1` keeps the photo's shape; the widget crops it to fit.
            guard let url = URL(string: "\(root)/image/preview/\(photo.fileid)?c=\(etag)&x=640&y=640&a=1") else {
                throw URLError(.badURL)
            }
            let (data, response) = try await ServerTrust.session.data(for: request(url))
            try HTTP.require(200, response, context: "Loading a photo for the widgets")
            return data
        }
    }
}
