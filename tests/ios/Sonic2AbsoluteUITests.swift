import XCTest
import UIKit

final class Sonic2AbsoluteUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func assertScreenHasVisibleContent(_ app: XCUIApplication, label: String) {
        guard let cgImage = app.screenshot().image.cgImage,
              let rawData = cgImage.dataProvider?.data else {
            XCTFail("\(label): could not inspect the simulator screenshot.")
            return
        }

        let bytes = [UInt8](rawData as Data)
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        let step = 8
        guard bytesPerPixel >= 3 else {
            XCTFail("\(label): screenshot pixel format is unsupported.")
            return
        }

        var visibleSamples = 0
        var totalSamples = 0
        for y in stride(from: 0, to: cgImage.height, by: step) {
            for x in stride(from: 0, to: cgImage.width, by: step) {
                let offset = y * cgImage.bytesPerRow + x * bytesPerPixel
                guard offset + 2 < bytes.count else { continue }
                totalSamples += 1
                let brightness = Int(bytes[offset]) + Int(bytes[offset + 1]) + Int(bytes[offset + 2])
                if brightness > 48 {
                    visibleSamples += 1
                }
            }
        }

        XCTAssertGreaterThan(
            visibleSamples,
            max(1, totalSamples / 100),
            "\(label): rendered screen is nearly black; possible blank-screen startup failure."
        )
    }

    private func launchAndCapture(
        _ app: XCUIApplication,
        environment: [String: String] = [:],
        attachmentName: String
    ) {
        app.launchArguments = []
        app.launchEnvironment = environment
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 30),
            "Sonic 2 Absolute did not remain in the foreground after launch."
        )
        Thread.sleep(forTimeInterval: 12)
        XCTAssertEqual(
            app.state,
            .runningForeground,
            "Sonic 2 Absolute exited during the startup smoke test."
        )
        assertScreenHasVisibleContent(app, label: attachmentName)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = attachmentName
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }

    func testTitlePresentationSceneStarts() {
        let app = XCUIApplication()
        launchAndCapture(
            app,
            attachmentName: "Sonic 2 Absolute presentation/title startup"
        )
    }

    func testFirstRegularStageLoadsFromGameConfig() {
        let app = XCUIApplication()
        launchAndCapture(
            app,
            environment: ["SONIC2_IOS_TEST_FIRST_REGULAR_STAGE": "1"],
            attachmentName: "Sonic 2 Absolute first regular stage"
        )
    }

    func testVirtualDPadAndActionButtonReachGameScripts() {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launchEnvironment = [
            "SONIC2_IOS_TEST_FIRST_REGULAR_STAGE": "1",
            "SONIC2_IOS_TEST_TOUCH": "1"
        ]
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 30),
            "Sonic 2 Absolute did not remain in the foreground after launch."
        )
        Thread.sleep(forTimeInterval: 12)

        // Landscape viewport: left-lower virtual d-pad and right-lower action cluster.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: 0.75))
            .press(forDuration: 0.8)
        Thread.sleep(forTimeInterval: 1.0)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.73))
            .press(forDuration: 0.8)
        Thread.sleep(forTimeInterval: 2.0)

        XCTAssertEqual(
            app.state,
            .runningForeground,
            "The game exited while virtual touch controls were being used."
        )
        assertScreenHasVisibleContent(app, label: "screen after virtual touch input")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Sonic 2 Absolute after virtual touch input"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
    }
}
