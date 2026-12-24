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

    @MainActor
    func testMusicIsIndependent() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0"]
        app.launch()
        app.openTab("Profile")
        app.buttons["profile-settings"].tap()
        let music = app.switches["settings-music"]
        let sounds = app.switches["settings-sounds"]
        let haptics = app.switches["Haptic feedback"]
        app.assertReachable(music, "music toggle")
        let before = music.value as? String
        let sound = sounds.value as? String
        let haptic = haptics.value as? String
        XCTAssertEqual(before, "0")
        music.flip()
        XCTAssertNotEqual(music.value as? String, before)
        XCTAssertEqual(sounds.value as? String, sound)
        XCTAssertEqual(haptics.value as? String, haptic)
        let slider = app.sliders["settings-music-volume"]
        app.assertReachable(slider, "music volume")
        let oldVolume = slider.value as? String
        slider.adjust(toNormalizedSliderPosition: 0.7)
        XCTAssertNotEqual(slider.value as? String, oldVolume)
        app.scrollToTop()
        app.assertReachable(music, "music toggle again")
        music.flip()
        XCTAssertEqual(music.value as? String, "0")
    }
}
