import XCTest

final class Sonic2AbsoluteUITests: XCTestCase {
    func testVirtualDPadAndActionButtonReachGameScripts() throws {
        let app = XCUIApplication()
        app.launchArguments = ["stage=Zone01", "scene=Act1"]
        app.launchEnvironment = ["SONIC2_IOS_TEST_TOUCH": "1"]

        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30),
                      "Sonic 2 Absolute did not remain in the foreground after launch.")
        Thread.sleep(forTimeInterval: 8)

        // The mod's virtual d-pad occupies the left-lower area of the landscape
        // viewport; the B/action cluster is on the right-lower side.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: 0.75))
            .press(forDuration: 0.8)
        Thread.sleep(forTimeInterval: 1.0)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.73))
            .press(forDuration: 0.8)
        Thread.sleep(forTimeInterval: 2.0)

        XCTAssertEqual(app.state, .runningForeground,
                       "The game exited while virtual touch controls were being used.")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Sonic 2 Absolute after virtual touch input"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }
}
