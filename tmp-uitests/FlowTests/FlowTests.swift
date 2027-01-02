// TEMPORARY: walks through the iOS app against the real Mac app.
import XCTest

final class FlowTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.rememberthis.ios")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let environment = ProcessInfo.processInfo.environment

    @MainActor func testFlow() throws {
        continueAfterFailure = true
        XCUIDevice.shared.appearance = .light
        app.launch()
        XCTAssert(app.staticTexts["No paired Macs yet"].waitForExistence(timeout: 20))
        shot("01-empty")

        app.buttons["Pair Mac"].tap()
        let deny = springboard.alerts.buttons.element(boundBy: 0)
        if deny.waitForExistence(timeout: 10) { shot("02-camera-prompt"); deny.tap() }
        XCTAssert(app.buttons["Open Settings"].waitForExistence(timeout: 10))
        shot("03-camera-denied")
        app.buttons["Cancel"].tap()

        launch(["RT_SPIKE_URI": environment["RT_URI"]!])
        let pair = app.buttons["Pair with this Mac"]
        XCTAssert(pair.waitForExistence(timeout: 10))
        XCTAssert(wait(for: pair, "isEnabled == true"))
        shot("04-ready-to-pair")
        pair.tap()
        XCTAssert(app.staticTexts["Paired Macs"].waitForExistence(timeout: 15))
        XCTAssert(app.staticTexts["Sends what you copied"].waitForExistence(timeout: 15))
        sleep(1)
        shot("05-paired")

        UIPasteboard.general.string = "Din Paste: șțăîâ, mâine la 9 📓"
        app.buttons["Paste"].tap()
        XCTAssert(app.staticTexts["Sent. Ready to paste on the Mac."].waitForExistence(timeout: 15))
        shot("06-sent")

        launch(["RT_SPIKE_SHARE": "1"])
        share("Share text", "07-share-text")
        share("Share link", "08-share-link")

        XCUIDevice.shared.appearance = .dark
        launch([:])
        XCTAssert(app.staticTexts["Sends what you copied"].waitForExistence(timeout: 20))
        sleep(1)
        shot("09-dark")
        launch(["RT_SPIKE_SHARE": "1"])
        share("Share text", "10-dark-share")

        XCUIDevice.shared.appearance = .light
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        launch([:])
        XCTAssert(app.buttons["Paste"].waitForExistence(timeout: 20))
        sleep(1)
        shot("11-large-text")

        app.launchArguments = []
        launch([:])
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unpair'")).firstMatch.tap()
        XCTAssert(app.buttons["Unpair"].waitForExistence(timeout: 10))
        shot("12-unpair")
        app.buttons["Unpair"].firstMatch.tap()
        XCTAssert(app.staticTexts["No paired Macs yet"].waitForExistence(timeout: 10))
    }

    @MainActor private func launch(_ environment: [String: String]) {
        app.terminate()
        app.launchEnvironment = environment
        app.launch()
    }

    @MainActor private func share(_ button: String, _ name: String) {
        app.buttons[button].tap()
        // The icon row of the share sheet.
        let target = app.cells.matching(NSPredicate(format: "label CONTAINS 'Remember This'")).firstMatch
        if !target.waitForExistence(timeout: 15) {
            shot(name + "-sheet")
            print("TREE \(app.debugDescription)")
            return XCTFail("not in the share sheet")
        }
        shot(name + "-sheet")
        target.tap()
        let send = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Send to '")).firstMatch
        if !send.waitForExistence(timeout: 20) {
            shot(name)
            print("TREE \(app.debugDescription)")
            return XCTFail("nothing to send to")
        }
        sleep(1)
        shot(name)
        send.tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sent to'")).firstMatch.waitForExistence(timeout: 15))
        shot(name + "-sent")
        sleep(3)
    }

    @MainActor private func wait(for element: XCUIElement, _ condition: String) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: element)], timeout: 25) == .completed
    }

    @MainActor private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: environment["RT_SHOTS"]! + "/\(name).png"))
    }
}
