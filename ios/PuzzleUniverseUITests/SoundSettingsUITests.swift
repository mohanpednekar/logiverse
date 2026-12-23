import XCTest

final class SoundSettingsUITests: XCTestCase {
    @MainActor
    func testSoundToggleDoesNotChangeHaptics() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0"]
        app.launch()
        app.openTab("Profile")
        app.buttons["profile-settings"].tap()
        let sounds = app.switches["settings-sounds"]
        let haptics = app.switches["Haptic feedback"]
        XCTAssertTrue(sounds.waitForExistence(timeout: 5))
        XCTAssertTrue(haptics.exists)
        let originalSound = sounds.value as? String
        let originalHaptic = haptics.value as? String
        sounds.flip()
        XCTAssertNotEqual(sounds.value as? String, originalSound)
        XCTAssertEqual(haptics.value as? String, originalHaptic)
        let switchedSound = sounds.value as? String
        haptics.flip()
        XCTAssertNotEqual(haptics.value as? String, originalHaptic)
        XCTAssertEqual(sounds.value as? String, switchedSound)
    }
}
