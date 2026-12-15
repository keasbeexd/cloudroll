import XCTest
@testable import Cloudroll

final class WidgetLinkTests: XCTestCase {
    func testRoundTrip() throws {
        let photo = WidgetPhoto(fileid: 42, dayid: 20_000, file: "42.jpg")
        let url = try XCTUnwrap(WidgetLink.url(for: photo))
        XCTAssertEqual(url.absoluteString, "cloudroll://photo/20000/42")
        let parsed = try XCTUnwrap(WidgetLink.photo(from: url))
        XCTAssertEqual(parsed.dayid, 20_000)
        XCTAssertEqual(parsed.fileid, 42)
    }

    func testRejectsAnythingButWholeNumbers() {
        for text in [
            "cloudroll://photo/1/2x",
            "cloudroll://photo/1;alert(1)/2",
            "cloudroll://photo/1/2/3",
            "cloudroll://photo/1",
            "cloudroll://photo/1/0",
            "cloudroll://other/1/2",
            "https://photo/1/2",
        ] {
            XCTAssertNil(WidgetLink.photo(from: URL(string: text)!), text)
        }
    }
}
