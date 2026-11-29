import UIKit
import XCTest

/// Layout checks for the screens and orientations the App Store shots don't cover:
/// the timeline, viewer, info panel and Settings in portrait and in landscape.
/// Run by .github/workflows/screenshots.yml with suite "layout", against the same demo
/// account. Nothing here fails on looks: it saves a PNG per step for a person to review,
/// and lists what it couldn't reach in problems.txt.
///
/// Split View, Stage Manager and iPhone Duo's inner display can't be driven from
/// XCUITest on CI, so those stay a check by hand (docs/decisions/0009).
final class LayoutTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var outputDir: URL!
    private var problems: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        outputDir = URL(fileURLWithPath: env["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()).appending(path: "layout")
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        for key in ["CLOUDROLL_DEMO_SERVER", "CLOUDROLL_DEMO_LOGIN", "CLOUDROLL_DEMO_APP_PASSWORD", "CLOUDROLL_DEMO_NAME"] {
            app.launchEnvironment[key] = env[key]
        }
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        try problems.joined(separator: "\n").write(to: outputDir.appending(path: "problems.txt"), atomically: true, encoding: .utf8)
    }

    func testLayoutInEachOrientation() throws {
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        guard waitForTimeline() else {
            save("00-not-loaded")
            XCTFail("The timeline never loaded")
            return
        }
        pause(10) // thumbnails

        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            pause(3) // the web timeline relayouts to the new width
            save("\(name)-1-timeline")

            // The middle of the window is a thumbnail in both orientations on every screen size.
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if app.buttons["Info"].waitForExistence(timeout: 10) {
                pause(3)
                save("\(name)-2-viewer")
                if tap(app.buttons["Info"], "Info (\(name))") {
                    pause(5)
                    save("\(name)-3-info")
                    // Swiping the sheet away differs by orientation; Close works in both.
                    app.swipeDown()
                    pause(2)
                }
                if app.buttons["Close"].exists { app.buttons["Close"].tap() }
                if !app.buttons["Cloudroll Settings"].waitForExistence(timeout: 8) {
                    problems.append("The viewer didn't close (\(name))")
                    save("\(name)-dbg-close")
                    app.swipeDown()
                }
            } else {
                problems.append("Couldn't open a photo (\(name))")
            }
            pause(2)

            if tap(app.buttons["Cloudroll Settings"], "Cloudroll Settings (\(name))") {
                pause(2)
                save("\(name)-4-settings")
                app.swipeDown()
                pause(2)
            }
        }
    }

    // MARK: - Helpers (same behavior as ScreenshotTests)

    private func waitForTimeline() -> Bool {
        let settings = app.buttons["Cloudroll Settings"]
        let deadline = Date().addingTimeInterval(240)
        var retried = false
        while Date() < deadline {
            if settings.exists { return true }
            if !retried, app.buttons["Retry"].exists {
                app.buttons["Retry"].tap()
                retried = true
            }
            if app.buttons["Allow access"].exists { app.buttons["Allow access"].tap() }
            for label in ["Allow Full Access", "Allow Access to All Photos"] where springboard.buttons[label].exists {
                springboard.buttons[label].tap()
            }
            pause(2)
        }
        return false
    }

    @discardableResult
    private func tap(_ element: XCUIElement, _ what: String) -> Bool {
        guard element.waitForExistence(timeout: 10), element.isHittable else {
            problems.append("Couldn't tap \(what)")
            return false
        }
        element.tap()
        return true
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func save(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appending(path: "\(name).png"))
        try? app.debugDescription.write(to: outputDir.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }
}
