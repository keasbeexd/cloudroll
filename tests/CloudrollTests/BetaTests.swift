import XCTest
@testable import Cloudroll

final class BetaTests: XCTestCase {
    /// Once the public link is filled in, it has to be a TestFlight invitation.
    func testJoinLinkIsTestFlight() throws {
        guard let url = Beta.joinURL else { return }
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "testflight.apple.com")
        XCTAssertTrue(url.path.hasPrefix("/join/"))
    }
}
