import SwiftUI
import UIKit
import WidgetKit

@main
struct CloudrollWidgets: WidgetBundle {
    var body: some Widget {
        OnThisDayWidget()
        RandomPhotoWidget()
    }
}

// MARK: Entries

struct PhotoEntry: TimelineEntry {
    enum Note {
        /// Not signed in, or the app hasn't refreshed the widgets yet.
        case openApp
        /// The app lock is on, so no photos are kept for the widgets.
        case locked
        case noPhotosToday
    }

    let date: Date
    /// Only the file is kept here; the image is read when the widget draws, since a day of entries
    /// would not fit in the extension's memory as decoded images.
    let photo: WidgetPhoto?
    var image: UIImage? {
        photo.flatMap { WidgetStore.imageURL($0) }.flatMap { UIImage(contentsOfFile: $0.path) }
    }
    /// Under the photo: the year for "On this day", the date for a random photo.
    let caption: String?
    let note: Note?
}

enum Entries {
    /// A new photo every five minutes, for three hours; the app refreshes the photos behind them.
    static let steps = 36
    static let interval: TimeInterval = 5 * 60

    static func onThisDay(now: Date = .now) -> [PhotoEntry] {
        guard let manifest = WidgetStore.load() else { return [note(.openApp, now)] }
        if manifest.locked { return [note(.locked, now)] }
        // Start somewhere new each time, so a reload doesn't always begin with the same photo.
        let offset = Int.random(in: 0..<1000)
        return (0..<steps).map { step in
            let date = now.addingTimeInterval(Double(step) * interval)
            let todays = OnThisDay.photos(manifest.onThisDay, on: date)
            guard !todays.isEmpty else { return note(.noPhotosToday, date) }
            let photo = todays[(offset + step) % todays.count]
            return PhotoEntry(date: date, photo: photo, caption: String(OnThisDay.year(of: photo)), note: nil)
        }
    }

    static func random(now: Date = .now) -> [PhotoEntry] {
        guard let manifest = WidgetStore.load() else { return [note(.openApp, now)] }
        if manifest.locked { return [note(.locked, now)] }
        guard !manifest.random.isEmpty else { return [note(.openApp, now)] }
        // Start somewhere new each time, so a reload doesn't always begin with the same photo.
        let offset = Int.random(in: 0..<1000)
        return (0..<steps).map { step in
            let photo = manifest.random[(offset + step) % manifest.random.count]
            let date = now.addingTimeInterval(Double(step) * interval)
            return PhotoEntry(date: date, photo: photo, caption: caption(for: photo), note: nil)
        }
    }

    static func placeholder() -> PhotoEntry {
        PhotoEntry(date: .now, photo: nil, caption: nil, note: nil)
    }

    private static func note(_ note: PhotoEntry.Note, _ date: Date) -> PhotoEntry {
        PhotoEntry(date: date, photo: nil, caption: nil, note: note)
    }

    private static func caption(for photo: WidgetPhoto) -> String {
        photo.date.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated).year())
    }
}

struct PhotoProvider: TimelineProvider {
    let entries: (Date) -> [PhotoEntry]

    func placeholder(in context: Context) -> PhotoEntry { Entries.placeholder() }

    func getSnapshot(in context: Context, completion: @escaping (PhotoEntry) -> Void) {
        completion(entries(.now).first ?? Entries.placeholder())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhotoEntry>) -> Void) {
        completion(Timeline(entries: entries(.now), policy: .atEnd))
    }
}

// MARK: Widgets

struct OnThisDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.onThisDayKind, provider: PhotoProvider(entries: Entries.onThisDay)) { entry in
            PhotoWidgetView(entry: entry, title: "On This Day")
        }
        .configurationDisplayName("On This Day")
        .description("Photos from this day in past years.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct RandomPhotoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.randomKind, provider: PhotoProvider(entries: Entries.random)) { entry in
            PhotoWidgetView(entry: entry, title: "Random Photo")
        }
        .configurationDisplayName("Random Photo")
        .description("A random photo from your timeline.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: Views

struct PhotoWidgetView: View {
    let entry: PhotoEntry
    let title: LocalizedStringKey
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
            .widgetURL(entry.photo.flatMap { WidgetLink.url(for: $0) })
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryRectangular {
            accessory
        } else if let note = entry.note {
            VStack(spacing: 6) {
                Image(systemName: note == .locked ? "lock" : "photo.on.rectangle")
                    .font(.title2)
                Text(message(for: note))
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        } else if let caption = entry.caption {
            VStack(alignment: .leading) {
                Spacer()
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .shadow(radius: 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var accessory: some View {
        HStack(spacing: 8) {
            if let image = entry.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                if let caption = entry.caption {
                    Text(caption).font(.caption)
                } else if let note = entry.note {
                    Text(message(for: note)).font(.caption)
                }
            }
            .lineLimit(2)
        }
    }

    @ViewBuilder
    private var background: some View {
        if let image = entry.image, family != .accessoryRectangular {
            ZStack(alignment: .bottom) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            }
        } else {
            Color(.secondarySystemBackground)
        }
    }

    private func message(for note: PhotoEntry.Note) -> LocalizedStringKey {
        switch note {
        case .openApp: "Open Cloudroll to show your photos."
        case .locked: "Photos are hidden while Cloudroll's lock is on."
        case .noPhotosToday: "No photos from this day yet."
        }
    }
}
