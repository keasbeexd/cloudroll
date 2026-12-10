import XCTest
@testable import Cloudroll

final class WidgetStoreTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func photo(_ year: Int, _ month: Int, _ day: Int, id: Int = 1) -> WidgetPhoto {
        let date = DateComponents(calendar: utc, year: year, month: month, day: day).date!
        return WidgetPhoto(fileid: id, dayid: Int(date.timeIntervalSince1970 / 86_400), file: "\(id).jpg")
    }

    private func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        DateComponents(calendar: utc, year: year, month: month, day: day, hour: 12).date!
    }

    func testSameMonthAndDayInAnyYear() {
        let photos = [photo(2021, 12, 10, id: 1), photo(2019, 12, 10, id: 2), photo(2020, 12, 11, id: 3)]
        let picked = OnThisDay.photos(photos, on: date(12, 10), calendar: utc)
        XCTAssertEqual(Set(picked.map(\.fileid)), [1, 2])
    }

    func testFallsBackToNearbyDaysClosestFirst() {
        let photos = [photo(2020, 12, 13, id: 1), photo(2021, 12, 8, id: 2), photo(2022, 6, 1, id: 3)]
        let picked = OnThisDay.photos(photos, on: date(12, 10), calendar: utc)
        XCTAssertEqual(picked.map(\.fileid), [2, 1])
    }

    func testNothingNearGivesNothing() {
        XCTAssertTrue(OnThisDay.photos([photo(2020, 6, 1)], on: date(12, 10), calendar: utc).isEmpty)
    }

    func testWindowWrapsAroundNewYear() {
        let picked = OnThisDay.photos([photo(2020, 1, 2)], on: date(12, 31), calendar: utc)
        XCTAssertEqual(picked.count, 1)
    }

    func testLeapDayHasAPlace() {
        let picked = OnThisDay.photos([photo(2020, 2, 29)], on: date(2, 29, year: 2024), calendar: utc)
        XCTAssertEqual(picked.count, 1)
    }

    func testYearIsTheYearTaken() {
        XCTAssertEqual(OnThisDay.year(of: photo(2019, 12, 31)), 2019)
    }

    func testManifestRoundTrips() throws {
        let manifest = WidgetManifest(locked: false, updated: Date(timeIntervalSince1970: 100), onThisDay: [photo(2020, 1, 1)], random: [])
        let decoded = try JSONDecoder().decode(WidgetManifest.self, from: JSONEncoder().encode(manifest))
        XCTAssertEqual(decoded.onThisDay, manifest.onThisDay)
        XCTAssertEqual(decoded.locked, false)
    }
}
