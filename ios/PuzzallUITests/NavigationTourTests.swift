import XCTest
import UIKit

/// Walks every tab and its main pages and attaches a screenshot of each. Games and sheets must
/// fit the screen without scrolling at the default text size, and so must Today's five dailies. The pack list on
/// Worlds and the puzzle lists in free play and on Profile grow with every new type, so they scroll: each tile must be reachable and clear of
/// the tab bar. CI's iOS app build runs it on
/// one iPhone; the Screenshots workflow (on request) runs it on the smallest and largest.
final class NavigationTourTests: XCTestCase {
    @MainActor
    func testDevToolsPreviewAndPersistentDockUseVisibleControls() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-dev-mode", "-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let launcher = app.buttons["dev-mode-button"]
        XCTAssertTrue(launcher.waitForExistence(timeout: 10) && launcher.isHittable)
        let initialTab = app.tabButton("Today")
        XCTAssertTrue(initialTab.waitForExistence(timeout: 5) && initialTab.isHittable)
        let originalFrame = initialTab.frame
        launcher.tap()
        let useDev = app.buttons["dev-save-toggle"]
        XCTAssertTrue(useDev.waitForExistence(timeout: 5) && useDev.isHittable)
        app.setVisibleDevSave(false)
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        let bank = app.descendants(matching: .any)["token-bank"]
        let before = bank.label
        let category = app.buttons["dev-category"]
        XCTAssertTrue(category.isHittable)
        category.tap()
        app.buttons["Previews"].tap()
        let haptics = app.buttons["Feel every haptic"]
        XCTAssertTrue(haptics.waitForExistence(timeout: 5) && haptics.isHittable)
        haptics.tap()
        let sample = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Puzzle solved")).firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 5) && sample.isHittable)
        sample.tap()
        // The simulator verifies the visible action; the physical phone is
        // required to verify the sensation itself.
        let hapticsDoneByID = app.buttons["dev-haptics-close"]
        let hapticsDone = hapticsDoneByID.exists
            ? hapticsDoneByID : app.navigationBars["Haptics"].buttons["Done"]
        XCTAssertTrue(hapticsDone.waitForExistence(timeout: 5) && hapticsDone.isHittable)
        hapticsDone.tap()
        XCTAssertTrue(hapticsDone.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 5))
        XCTAssertEqual(bank.label, before)
        let visual = app.buttons["dev-visual-preview"]
        let controls = app.descendants(matching: .any)["dev-controls"]
        for _ in 0..<4 {
            if visual.exists && visual.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(visual.waitForExistence(timeout: 5) && visual.isHittable)
        visual.tap()
        let sky = app.buttons["dev-preview-sky"]
        XCTAssertTrue(sky.waitForExistence(timeout: 5) && sky.isHittable)
        sky.tap()
        app.buttons["Aurora"].tap()
        XCTAssertTrue(app.staticTexts["dev-preview-sky-name"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["dev-preview-sky-name"].label, "Aurora")
        attachScreenshot(app, "dev-tools-normal-preview")
        let promotion = app.buttons["dev-preview-league-flight"]
        XCTAssertTrue(promotion.isHittable)
        promotion.tap()
        app.buttons["Asteroid"].tap()
        let flight = app.descendants(matching: .any)["space-flight"]
        XCTAssertTrue(flight.waitForExistence(timeout: 10) && flight.isHittable)
        attachScreenshot(app, "dev-tools-promotion-preview")
        flight.tap()
        // A promotion preview holds its arrival until tapped again.
        if flight.waitForExistence(timeout: 2), flight.isHittable { flight.tap() }
        XCTAssertTrue(flight.waitForNonExistence(timeout: 12))
        app.buttons["dev-preview-close"].tap()
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 5))
        XCTAssertEqual(bank.label, before)

        app.setVisibleDevSave(true)
        XCTAssertTrue(app.staticTexts["dev-save-active"].waitForExistence(timeout: 10))
        category.tap()
        app.buttons["Save & date"].tap()
        let day = app.buttons["dev-time-skip-day"]
        for _ in 0..<6 {
            if day.exists && day.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(day.exists && day.isHittable)
        day.tap()
        XCTAssertTrue(day.isHittable, "Repeated controls remain in the dock")
        day.tap()
        attachScreenshot(app, "dev-tools-expanded")
        app.buttons["dev-panel-minimize"].tap()
        XCTAssertTrue(app.buttons["dev-panel-restore"].waitForExistence(timeout: 5))
        XCTAssertTrue(day.waitForNonExistence(timeout: 5), "The minimized panel exposes no hidden Form controls")
        XCTAssertTrue(category.waitForNonExistence(timeout: 5))
        XCTAssertTrue(useDev.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dev-quick-day"].isHittable)
        attachScreenshot(app, "dev-tools-minimized")
        app.openTab("League")
        app.buttons["dev-panel-restore"].tap()
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        XCTAssertTrue(category.label.contains("Save & date"))
        category.tap()
        app.buttons["Current screen"].tap()
        XCTAssertTrue(category.label.contains("League"))
        // Context and Show all remain distinct; all exposes unrelated categories.
        let thisScreen = app.buttons["This screen"]
        XCTAssertTrue(thisScreen.exists && thisScreen.isHittable)
        thisScreen.tap()
        category.tap()
        XCTAssertFalse(app.buttons["Advanced"].exists)
        app.buttons["Current screen"].tap()
        let all = app.buttons["Show all"]
        XCTAssertTrue(all.exists && all.isHittable)
        all.tap()
        category.tap()
        XCTAssertTrue(app.buttons["Advanced"].waitForExistence(timeout: 5))
        app.buttons["Advanced"].tap()
        app.setVisibleDevSave(false)
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Apply"].isHittable)
        app.buttons["dev-panel-close"].tap()
        XCTAssertTrue(launcher.waitForExistence(timeout: 5) && launcher.isHittable)
        XCTAssertTrue(initialTab.waitForExistence(timeout: 5) && initialTab.isHittable)
        XCTAssertEqual(initialTab.frame.minY, originalFrame.minY, accuracy: 1, "Closed Dev dock never displaces native navigation")
        XCTAssertEqual(initialTab.frame.midX, originalFrame.midX, accuracy: 1)
    }

    @MainActor
    func testMinimizedDevToolsCanSolveActualPuzzleWithoutCoveringBoard() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-dev-mode", "-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let launcher = app.buttons["dev-mode-button"]
        XCTAssertTrue(launcher.waitForExistence(timeout: 10) && launcher.isHittable)
        launcher.tap()
        let toggle = app.buttons["dev-save-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isHittable)
        app.setVisibleDevSave(true)
        XCTAssertTrue(app.staticTexts["dev-save-active"].waitForExistence(timeout: 10))
        let category = app.buttons["dev-category"]
        category.tap()
        app.buttons["Save & date"].tap()
        let reset = app.buttons["dev-save-reset"]
        let controls = app.descendants(matching: .any)["dev-controls"]
        for _ in 0..<5 {
            if reset.exists && reset.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(reset.exists && reset.isHittable)
        reset.tap()
        category.tap()
        app.buttons["Current screen"].tap()
        app.buttons["dev-panel-minimize"].tap()
        XCTAssertTrue(app.buttons["dev-panel-restore"].waitForExistence(timeout: 5))
        XCTAssertFalse(category.exists)
        app.openTab("Today")
        // -today/-player-seed are the same controlled fixture even after a dev
        // save reset; these known five real Daily buttons must be present.
        let daily = app.buttons["daily-sudoku"]
        guard daily.waitForExistence(timeout: 10) && daily.isHittable else {
            XCTFail("Controlled Daily Sudoku is not visible after minimizing")
            return
        }
        daily.tap()
        let cell = app.descendants(matching: .any)["number-grid-cell-0"]
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let pad = app.buttons["number-pad-1"]
        let restore = app.buttons["dev-panel-restore"]
        XCTAssertTrue(cell.isHittable && pad.isHittable && restore.isHittable)
        XCTAssertLessThanOrEqual(pad.frame.maxY, restore.frame.minY + 2)
        attachScreenshot(app, "dev-tools-puzzle-minimized")
        let solve = app.buttons["dev-quick-solve"]
        guard solve.waitForExistence(timeout: 10) && solve.isHittable else {
            XCTFail("The minimized dock must offer a visible Solve action for the loaded puzzle")
            return
        }
        XCTAssertFalse(app.buttons["dev-quick-day"].exists)
        solve.tap()
        let home = app.buttons["Back to the universe"]
        XCTAssertTrue(home.waitForExistence(timeout: 15) && home.isHittable)
        attachScreenshot(app, "dev-tools-actual-solve")
        home.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 10) && restore.isHittable)
        restore.tap()
        XCTAssertTrue(app.buttons["dev-category"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dev-category"].label.contains("Daily ladder"))
        app.setVisibleDevSave(false)
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        app.buttons["dev-panel-close"].tap()
        XCTAssertTrue(launcher.waitForExistence(timeout: 5))
    }

    @MainActor
    func testWeeklyLeaguePreviewOwnsOneOpenAttemptAndRetryBudget() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-dev-mode", "-test-store", "-reset-test-store", "-sample-dailies", "0"]
        app.launch()
        app.openTab("League")
        let dev = app.buttons["dev-mode-button"]
        XCTAssertTrue(dev.waitForExistence(timeout: 10) && dev.isHittable)
        dev.tap()
        let useDev = app.buttons["dev-save-toggle"]
        XCTAssertTrue(useDev.waitForExistence(timeout: 5) && useDev.isHittable)
        app.setVisibleDevSave(true)
        XCTAssertTrue(app.staticTexts["dev-save-active"].waitForExistence(timeout: 10))
        // The dock lives outside the rebuilt game tabs; switching saves should
        // not dismiss it. Select the Save category explicitly.
        let category = app.buttons["dev-category"]
        XCTAssertTrue(category.isHittable)
        category.tap()
        app.buttons["Save & date"].tap()
        let reset = app.buttons["dev-save-reset"]
        let controls = app.descendants(matching: .any)["dev-controls"]
        for _ in 0..<4 {
            if reset.exists && reset.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(reset.waitForExistence(timeout: 5) && reset.isHittable)
        reset.tap()
        app.openTab("League")
        XCTAssertTrue(category.isHittable)
        category.tap()
        // SwiftUI Menu on some iOS versions does not forward the identifier.
        // Its distinct, visible title is still unique from the League tab.
        let leagueCategory = app.buttons["dev-category-option-league"]
        let choice = leagueCategory.exists ? leagueCategory : app.buttons["League controls"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5) && choice.isHittable)
        choice.tap()
        let preview = app.buttons["dev-league-score-preview"]
        for _ in 0..<6 {
            if preview.exists && preview.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(preview.exists && preview.isHittable)
        preview.tap()
        app.buttons["dev-panel-close"].tap()
        let total = app.descendants(matching: .any)["league-week-points"]
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        let first = app.buttons["league-slot-1"], second = app.buttons["league-slot-2"]
        // The native pentagon presents each weekday as its own button with a
        // unique ID. Assert the actual first/second released slots before using
        // the selected detail card below (not hidden legacy cards).
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "league-slot-1").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "league-slot-2").count, 1)
        XCTAssertTrue(first.label.contains("Released") && second.label.contains("Released"))
        app.assertReachable(second, "Second weekly challenge")
        second.tap()
        XCTAssertTrue(second.isSelected)
        XCTAssertFalse(app.buttons["league-score-open-1"].exists)
        XCTAssertFalse(app.buttons["league-event-horizon"].exists)
        let secondOpen = app.buttons["league-score-open-2"]
        app.assertReachable(secondOpen, "Selected second challenge's real Open card")
        app.scrollToTop()
        app.assertReachable(first, "First weekly challenge")
        first.tap()
        XCTAssertTrue(first.isSelected)
        attachScreenshot(app, "weekly-league-orbit")
        let open = app.buttons["league-score-open-1"]
        app.assertReachable(open, "First scored League puzzle")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: open)
        wait(for: [ready], timeout: 30)
        XCTAssertTrue(app.descendants(matching: .any)["league-reference-1"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["league-slot-remaining-1"].label.contains("5"), "First Asteroid entry starts with five attempts")
        open.tap()
        let start = app.buttons["league-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        // A fresh dev-save puzzle presents the same first-use rules as normal
        // play. Dismiss the visible sheet before touching the Start card.
        app.dismissFirstRules()
        let startReady = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: start)
        guard XCTWaiter.wait(for: [startReady], timeout: 30) == .completed else {
            XCTFail("The League Start button must be visible and enabled after the rules")
            return
        }
        XCTAssertTrue(app.descendants(matching: .any)["game-reference-time"].exists)
        start.tap()
        guard start.waitForNonExistence(timeout: 5) else {
            XCTFail("Start must reveal the puzzle and begin the attempt")
            return
        }
        XCTAssertFalse(app.buttons["game-tool-hint"].exists)
        XCTAssertFalse(app.buttons["game-tool-check"].exists)
        XCTAssertFalse(app.buttons["game-tool-restart"].exists)
        app.goBack()
        let clock = app.descendants(matching: .any)["league-clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 10))
        let activeSlot = app.buttons["league-slot-1"]
        XCTAssertTrue(activeSlot.waitForExistence(timeout: 5))
        XCTAssertTrue(activeSlot.label.contains("Open attempt"))
        XCTAssertFalse(app.buttons["league-score-open-1"].exists, "An open slot cannot be started again")
        let abandon = app.buttons["Abandon"]
        app.assertReachable(abandon, "Abandon the current attempt")
        abandon.tap()
        let confirm = app.buttons["Abandon attempt"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5) && confirm.isHittable)
        confirm.tap()
        let retry = app.buttons["league-score-open-1"]
        app.assertReachable(retry, "Retry after an abandoned attempt")
        XCTAssertTrue(app.descendants(matching: .any)["league-slot-remaining-1"].label.contains("4"), "Abandoning consumes exactly one attempt")

        // The sandbox's explicit visual replay works in the weekly preview
        // too; it must not alter the real retry budget or weekly score.
        app.scrollToTop()
        XCTAssertTrue(total.waitForExistence(timeout: 5) && total.isHittable)
        let scoreBefore = total.label
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        XCTAssertTrue(category.waitForExistence(timeout: 5) && category.isHittable)
        category.tap()
        let replayCategory = app.buttons["dev-category-option-league"]
        let replayChoice = replayCategory.exists ? replayCategory : app.buttons["League controls"]
        XCTAssertTrue(replayChoice.waitForExistence(timeout: 5) && replayChoice.isHittable)
        replayChoice.tap()
        let replay = app.buttons["dev-replay-promotion"]
        for _ in 0..<8 {
            if replay.exists && replay.isHittable { break }
            controls.swipeUp(velocity: .slow)
        }
        guard replay.waitForExistence(timeout: 5) && replay.isHittable else {
            XCTFail("The dock must present a visible promotion replay control")
            return
        }
        replay.tap()
        let promotion = app.buttons["dev-replay-promotion-1"]
        let cancel = app.buttons["dev-replay-cancel"]
        let flight = app.descendants(matching: .any)["space-flight"]
        guard promotion.waitForExistence(timeout: 10) && promotion.isHittable,
              cancel.exists && cancel.isHittable else {
            XCTFail("The replay chooser must present real visible choices")
            return
        }
        XCTAssertEqual(promotion.label, "Asteroid to Comet")
        attachScreenshot(app, "weekly-sandbox-promotion-chooser")
        cancel.tap()
        XCTAssertTrue(promotion.waitForNonExistence(timeout: 5))
        XCTAssertFalse(flight.exists, "Cancel must not queue a promotion replay")
        guard replay.waitForExistence(timeout: 5) && replay.isHittable else {
            XCTFail("The replay control must remain reachable after cancel")
            return
        }
        replay.tap()
        guard promotion.waitForExistence(timeout: 10) && promotion.isHittable else {
            XCTFail("The Asteroid to Comet replay choice must be visible")
            return
        }
        promotion.tap()
        XCTAssertTrue(promotion.waitForNonExistence(timeout: 5), "Dismiss the chooser before the flight")
        guard flight.waitForExistence(timeout: 10) && flight.isHittable else {
            XCTFail("Selecting a promotion must play the actual flight")
            return
        }
        attachScreenshot(app, "weekly-sandbox-promotion-replay")
        flight.tap()
        if flight.waitForExistence(timeout: 2), flight.isHittable { flight.tap() }
        XCTAssertTrue(flight.waitForNonExistence(timeout: 12))
        app.buttons["dev-panel-close"].tap()
        app.scrollToTop()
        XCTAssertTrue(total.waitForExistence(timeout: 5) && total.isHittable)
        XCTAssertEqual(total.label, scoreBefore)
        app.assertReachable(retry, "Retry budget after the preview flight")
        XCTAssertTrue(app.descendants(matching: .any)["league-slot-remaining-1"].label.contains("4"))
        // This suite relaunches the app without wiping the optional sandbox.
        // Leave the normal save active after the actual weekly assertions.
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        XCTAssertTrue(useDev.waitForExistence(timeout: 5) && useDev.isHittable)
        app.setVisibleDevSave(false)
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        app.buttons["dev-panel-close"].tap()
    }

    @MainActor
    func testCompactHUDStreakAndDirectSoloRestart() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        // UIKit exposes the shoulder button and its label with the same ID.
        // Query the actual tappable balance, not the ambiguous AX descendants.
        let bank = app.photonBalance()
        XCTAssertTrue(bank.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10 of 10"), object: bank)], timeout: 10)
        XCTAssertTrue(bank.isHittable)
        XCTAssertEqual(app.buttons.matching(identifier: "token-bank").allElementsBoundByIndex.filter(\.isHittable).count, 1)
        attachScreenshot(app, "ui-compact-today")
        let streak = app.buttons["today-streak"]
        XCTAssertTrue(streak.isHittable)
        streak.tap()
        XCTAssertTrue(app.descendants(matching: .any)["streak-current"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["streak-best"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["streak-next-milestone"].exists)
        XCTAssertTrue(app.buttons["streak-star"].exists)
        XCTAssertFalse(app.buttons["Your sky"].exists)
        attachScreenshot(app, "ui-streak-hero")
        app.goBack()
        let daily = app.buttons["daily-sudoku"]
        XCTAssertTrue(daily.waitForExistence(timeout: 5))
        daily.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "9 of 10"), object: bank)], timeout: 5)
        let restart = app.buttons["game-tool-restart"]
        XCTAssertTrue(restart.isHittable)
        XCTAssertTrue(bank.isHittable)
        XCTAssertEqual(app.buttons.matching(identifier: "token-bank").allElementsBoundByIndex.filter(\.isHittable).count, 1)
        attachScreenshot(app, "ui-compact-game")
        restart.tap()
        let alert = app.scrollViews["game-restart-dialog"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let cancel = alert.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertEqual(alert.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).count, 1)
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(bank.label.contains("9 of 10"), "Cancellation is free")
        restart.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let confirm = alert.buttons["Restart · 1 Photon"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(alert.buttons.matching(NSPredicate(format: "label == %@", "Restart · 1 Photon")).count, 1)
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "8 of 10"), object: bank)], timeout: 5)
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].exists)
    }

    @MainActor
    func testAdaptiveLayoutKeepsTheSameGameAndControlHierarchy() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let sudoku = app.buttons["daily-sudoku"]
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10))
        sudoku.tap()
        let first = app.descendants(matching: .any)["number-grid-cell-0"]
        let last = app.descendants(matching: .any)["number-grid-cell-80"]
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        app.enterOneNumber()
        let notes = app.buttons["game-tool-notes"], undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(notes.isHittable && undo.isEnabled)
        notes.tap()
        XCTAssertTrue(notes.isSelected)
        let bank = app.descendants(matching: .any)["token-bank"]
        let expected = bank.label
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let frame = app.windows.firstMatch.frame
            return (UIDevice.current.userInterfaceIdiom != .pad || frame.width > frame.height) &&
                first.isHittable && last.isHittable && notes.isHittable && undo.isHittable &&
                app.buttons["number-pad-9"].isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 10), .completed)
        XCTAssertTrue(notes.isSelected, "Resizing does not restart a puzzle or clear Notes mode")
        XCTAssertTrue(undo.isEnabled, "Resizing does not erase the previous move")
        // The same Photon balance; refill countdown copy may differ by a minute.
        XCTAssertTrue(bank.label.contains("9 of 10"), expected)
        let check = app.buttons["game-tool-check"]
        XCTAssertTrue(check.isHittable)
        XCTAssertTrue(app.buttons["number-pad-1"].isHittable)
        XCTAssertLessThan(check.frame.midY, undo.frame.midY, "Help stays above play controls")
        let frame = app.windows.firstMatch.frame
        if frame.width >= 700 && frame.width >= frame.height * 1.12 {
            XCTAssertLessThanOrEqual(last.frame.maxX, undo.frame.minX, "Wide board fits to the left of the controls")
            XCTAssertGreaterThan(undo.frame.midY, frame.midY, "Play controls are anchored toward the bottom")
            XCTAssertLessThan(check.frame.midY, frame.midY, "Help remains near the top")
            attachScreenshot(app, "adaptive-wide-game")
        } else {
            XCTAssertLessThanOrEqual(last.frame.maxY, undo.frame.minY, "Compact board stays above bottom controls")
        }
        XCUIDevice.shared.orientation = .portrait
        if UIDevice.current.userInterfaceIdiom == .pad {
            let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let frame = app.windows.firstMatch.frame
                return frame.height > frame.width && notes.isHittable
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 10), .completed)
        }
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        XCTAssertTrue(notes.isSelected)
        XCTAssertTrue(undo.isEnabled)
        app.goBack()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.tabButton("Today").waitForExistence(timeout: 5))
        if UIDevice.current.userInterfaceIdiom == .pad {
            let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let frame = app.windows.firstMatch.frame
                return frame.width > frame.height && app.tabBars.firstMatch.exists && app.tabButton("Today").isHittable
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed)
        }
        let window = app.windows.firstMatch.frame
        if window.width >= 700 && window.width >= window.height * 1.12 {
            XCTAssertTrue(app.tabBars.firstMatch.exists, "Wide navigation stays native")
            for tab in ["Today", "Explore", "Atlas", "League"] {
                app.openTab(tab)
                XCTAssertTrue(app.tabButton(tab).isSelected)
                attachScreenshot(app, "adaptive-wide-\(tab.lowercased())")
            }
        } else {
            XCTAssertTrue(app.tabBars.firstMatch.exists, "Compact navigation stays native")
        }
    }

    @MainActor
    func testTodayDifficultySwipeKeepsTierLocksAndPhotonBalance() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let lunar = app.buttons["daily-level-beginner"]
        let solar = app.buttons["daily-level-easy"]
        let sudoku = app.buttons["daily-sudoku"]
        // UIKit exposes the shoulder button and its label with the same ID.
        // Query the actual tappable balance, not the ambiguous AX descendants.
        let bank = app.photonBalance()
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10) && sudoku.isHittable)
        XCTAssertTrue(lunar.isSelected)
        let accessory = app.descendants(matching: .any)["today-difficulty-accessory"]
        if #available(iOS 26.1, *), app.windows.firstMatch.frame.width < 600, !app.hasVerticalTabRail {
            XCTAssertTrue(accessory.waitForExistence(timeout: 5), "Today has a native difficulty accessory")
            XCTAssertTrue(solar.isHittable)
            XCTAssertGreaterThan(solar.frame.midY, sudoku.frame.midY, "The selector sits below the orbit")
            XCTAssertFalse(solar.frame.intersects(app.tabButton("Today").frame), "The picker does not cover navigation")
        }
        // All five labels remain actual visible controls, including the locked
        // levels. The celestial emblem is decorative, not a second AX element.
        for (rank, title) in [("beginner", "Lunar"), ("easy", "Solar"), ("medium", "Stellar"), ("hard", "Galactic"), ("expert", "Cosmic")] {
            let level = app.buttons["daily-level-\(rank)"]
            app.assertOnScreen(level, title)
            XCTAssertTrue(level.label.hasPrefix(title))
            XCTAssertEqual(app.buttons.matching(identifier: "daily-level-\(rank)").count, 1)
        }
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10 of 10"), object: bank)], timeout: 10)

        XCTAssertTrue(bank.isHittable)
        XCTAssertEqual(app.buttons.matching(identifier: "token-bank").allElementsBoundByIndex.filter(\.isHittable).count, 1)

        func drag(_ element: XCUIElement, dx: CGFloat, dy: CGFloat = 0) {
            XCTAssertTrue(element.isHittable)
            let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)))
        }
        // A vertical drag over a planet is not a purchase or a tier change.
        drag(sudoku, dx: 0, dy: -90)
        XCTAssertTrue(lunar.isSelected)
        XCTAssertTrue(bank.label.contains("10 of 10"))
        drag(sudoku, dx: -100)
        let locked = app.descendants(matching: .any)["daily-locked-easy"]
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        XCTAssertTrue(solar.isSelected)
        XCTAssertFalse(sudoku.exists, "Swiping to a locked difficulty must not reveal playable puzzles")
        XCTAssertTrue(bank.label.contains("10 of 10"), "Difficulty navigation never spends Photons")

        drag(locked, dx: 100)
        XCTAssertTrue(sudoku.waitForExistence(timeout: 5))
        XCTAssertTrue(lunar.isSelected)
        XCTAssertTrue(sudoku.isHittable)
        drag(sudoku, dx: 100)
        XCTAssertTrue(lunar.isSelected, "No wrap from Lunar to Cosmic")

        // The selector remains available regardless of touch gesture or accessibility interaction.
        solar.tap()
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        lunar.tap()
        XCTAssertTrue(sudoku.waitForExistence(timeout: 5))
        XCTAssertTrue(bank.label.contains("10 of 10"))
        // The selector belongs to Today, not the neighbouring destinations.
        app.openTab("Atlas")
        XCTAssertFalse(accessory.exists && accessory.isHittable)
        app.openTab("Today")
        app.waitForPlayable(lunar)
        XCTAssertTrue(lunar.isSelected)
    }

    @MainActor
    func testLeagueEmblemsInspectRulesWithoutChangingLeague() {
        continueAfterFailure = false
        let app = launchLeague(["-sample-dailies", "0", "-sample-league", "planet"])
        let current = app.buttons["league-ladder-4"], locked = app.buttons["league-ladder-8"]
        XCTAssertTrue(current.waitForExistence(timeout: 10))
        XCTAssertTrue(current.isHittable && current.isSelected)
        XCTAssertEqual(app.buttons.matching(identifier: "league-ladder-4").count, 1)
        XCTAssertTrue(current.label.contains("Planet"))
        let deadline = app.buttons["league-deadline"]
        XCTAssertTrue(deadline.waitForExistence(timeout: 5) && deadline.isHittable)
        deadline.tap()
        XCTAssertTrue(app.staticTexts["League week closes"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertFalse(app.buttons["league-next"].exists)
        XCTAssertFalse(app.buttons["league-previous"].exists)
        let focus = app.descendants(matching: .any)["league-orbit-focus"]
        XCTAssertTrue(focus.waitForExistence(timeout: 5))
        XCTAssertTrue(focus.label.contains("Planet"))
        // Start a genuine vertical scroll on the actual sphere. The orbit
        // must not consume the enclosing catalogue scroll or open rules.
        if app.frame.width < 600 {
            let beforeVertical = focus.frame.minY
            let from = current.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -120)))
            // Wait for the actual scroll to settle; the required physical
            // movement is unchanged and must come from the visible drag.
            let scrolled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                focus.frame.minY < beforeVertical - 8
            }, object: focus)
            wait(for: [scrolled], timeout: 5)
            XCTAssertLessThan(focus.frame.minY, beforeVertical - 8, "A vertical drag on the sphere scrolls the real page")
            XCTAssertTrue(focus.label.contains("Planet"))
            XCTAssertFalse(app.buttons["league-rules-done"].exists)
            app.scrollToTop()
            XCTAssertTrue(current.isHittable)
            current.tap()
            let currentRulesDone = app.buttons["league-rules-done"]
            XCTAssertTrue(currentRulesDone.waitForExistence(timeout: 5) && currentRulesDone.isHittable)
            currentRulesDone.tap()
            XCTAssertTrue(focus.label.contains("Planet"))
        }
        let order = [("Asteroid", 1), ("Comet", 2), ("Moon", 3), ("Planet", 4), ("Protostar", 9),
                     ("Hypergiant", 10), ("Supernova", 6), ("Pulsar", 5), ("Quasar", 7), ("Singularity", 8)]
        func selectedIndex() -> Int {
            let name = focus.label.replacingOccurrences(of: "Inspected league, ", with: "")
            guard let index = order.firstIndex(where: { $0.0 == name }) else {
                XCTFail("No visible orbit focus: \(focus.label)")
                return 0
            }
            return index
        }
        func swipeTowardHigherTier() {
            let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Settled"), object: focus)
            wait(for: [settled], timeout: 6)
            let index = selectedIndex()
            let old = focus.label
            let sphere = app.buttons["league-ladder-\(order[index].1)"]
            guard sphere.waitForExistence(timeout: 5), sphere.isHittable else {
                XCTFail("Centered \(order[index].0) is not a real hittable target: \(sphere.debugDescription)")
                return
            }
            XCTAssertGreaterThanOrEqual(sphere.frame.width, 44)
            XCTAssertGreaterThanOrEqual(sphere.frame.height, 44)
            XCTAssertEqual(sphere.frame.midX, focus.frame.midX, accuracy: 4, "Focused sphere is actually centered")
            let start = sphere.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -app.frame.width * 0.32, dy: 0)))
            if index < order.count - 1 {
                let advanced = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "value == %@ AND label != %@", "Settled", old), object: focus)
                wait(for: [advanced], timeout: 6)
                XCTAssertGreaterThan(selectedIndex(), index, "A real left drag advances the bounded orbit")
            } else {
                XCTAssertEqual(selectedIndex(), index, "Orbit never wraps to Asteroid")
                XCTAssertEqual(focus.value as? String, "Settled", "Outward drag leaves endpoint settled")
            }
            XCTAssertFalse(app.buttons["league-rules-done"].exists,
                           "A real orbit swipe must not accidentally open a sphere’s rules")
        }
        for _ in 0..<8 where !focus.label.contains("Singularity") { swipeTowardHigherTier() }
        XCTAssertTrue(focus.label.contains("Singularity"))
        XCTAssertTrue(locked.isHittable && locked.label.contains("not yet reached"))
        // Two consecutive outward gestures exercise the endpoint without a
        // timed grace or synthetic state reset; then the real tap must work.
        swipeTowardHigherTier()
        swipeTowardHigherTier()
        let play = app.buttons["league-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(play.frame.minY, locked.frame.maxY, "The current puzzle is below the league emblems")
        locked.tap()
        let done = app.buttons["league-rules-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5) && done.isHittable)
        let difficulty = app.descendants(matching: .any)["league-rule-difficulty"]
        XCTAssertTrue(difficulty.waitForExistence(timeout: 5))
        XCTAssertTrue(difficulty.label.contains("Cosmic"))
        let attempts = app.descendants(matching: .any)["league-rule-attempts-per-day"]
        XCTAssertTrue(attempts.label.contains("1"))
        attachScreenshot(app, "league-rules-singularity")
        done.tap()
        XCTAssertTrue(focus.label.contains("Singularity"), "Inspecting rules preserves the inspected focus")
        app.openTab("Today")
        app.openTab("League")
        XCTAssertTrue(current.waitForExistence(timeout: 5) && current.isSelected, "Returning to League recenters the unchanged actual tier")
        XCTAssertTrue(focus.label.contains("Planet"))
        attachScreenshot(app, "league-carousel-current")
        XCTAssertTrue(play.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["league-clock"].exists)
    }

    @MainActor
    func testPhotonShopRepeatPurchaseAndManualRefill() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.openTab("Profile")
        app.assertReachable(app.buttons["profile-photons"], "Photon shop")
        app.buttons["profile-photons"].tap()
        let reserve = app.descendants(matching: .any)["photons-reserve"]
        let active = app.descendants(matching: .any)["photons-active"]
        let glimmer = app.buttons["photons-buy-glimmer"]
        let sheet = app.scrollViews["photons-scroll"]
        func reveal(_ element: XCUIElement, downward: Bool = false) {
            for _ in 0..<5 {
                if element.exists && element.isHittable { break }
                if downward { sheet.swipeDown(velocity: .slow) }
                else { sheet.swipeUp(velocity: .slow) }
            }
            XCTAssertTrue(element.waitForExistence(timeout: 5) && element.isHittable)
        }
        XCTAssertTrue(active.waitForExistence(timeout: 10), "Photon shop opens from the visible Profile row")
        XCTAssertTrue(app.buttons["sheet-close"].isHittable)
        XCTAssertTrue(glimmer.waitForExistence(timeout: 10), "mock Glimmer pack exists")
        reveal(glimmer)
        glimmer.tap()
        reveal(reserve, downward: true)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "50"), object: reserve)], timeout: 5)
        reveal(glimmer)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: glimmer)], timeout: 5)
        glimmer.tap()
        reveal(reserve, downward: true)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "100"), object: reserve)], timeout: 5)
        reveal(active, downward: true)
        XCTAssertTrue(active.label.contains("10/10"))
        XCTAssertFalse(app.buttons["photons-refill"].exists, "No disabled transfer placeholder when Core is full")
        XCTAssertTrue(app.staticTexts["photons-vault-state"].label.contains("Core full"))
        attachScreenshot(app, "53-photon-wallet-full-vault")
        app.closeSheet()
        app.openTab("Today")
        app.buttons["daily-sudoku"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        app.goBack()
        app.openTab("Profile")
        app.assertReachable(app.buttons["profile-photons"], "Photon shop")
        app.buttons["profile-photons"].tap()
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        XCTAssertTrue(active.label.contains("9/10"))
        XCTAssertTrue(reserve.label.contains("100"), "attempt never auto-spends reserve")
        reveal(app.buttons["photons-refill"])
        app.buttons["photons-refill"].tap()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10/10"), object: active)], timeout: 5)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "99"), object: reserve)], timeout: 5)
        XCTAssertFalse(app.buttons["photons-refill"].exists)
        attachScreenshot(app, "54-photon-wallet-refilled")
    }

    @MainActor
    func testPhotonShopEmptyVaultAndUnavailablePacks() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-sample-photon-half-refill", "-sample-photon-packs-unavailable", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let hud = app.photonBalance()
        XCTAssertTrue(hud.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "5 of 10"), object: hud)], timeout: 5)
        app.assertOnScreen(hud, "The halfway refill countdown shares the visible compact balance")
        XCTAssertFalse(hud.label.contains("Next Photon"), "The balance label remains concise; refill detail is its hint")
        if hud.elementType == .button {
            XCTAssertGreaterThanOrEqual(hud.frame.width, 44, "The compact shoulder retains its tap target")
            XCTAssertGreaterThanOrEqual(hud.frame.height, 44, "The compact shoulder retains its tap target")
            XCTAssertTrue(hud.isHittable)
        }
        attachScreenshot(app, "56-photon-refill-line")
        app.openTab("Profile")
        let open = app.buttons["profile-photons"]
        app.assertReachable(open, "Photon wallet")
        open.tap()
        let active = app.descendants(matching: .any)["photons-active"]
        XCTAssertTrue(active.waitForExistence(timeout: 10) && active.isHittable)
        XCTAssertTrue(active.label.contains("5/10"))
        let next = app.descendants(matching: .any)["photons-next-refill"]
        XCTAssertTrue(next.waitForExistence(timeout: 5) && next.isHittable)
        XCTAssertTrue(next.label.contains("Next Photon in"))
        XCTAssertLessThanOrEqual(active.frame.maxX, next.frame.minX + 1,
                                 "At normal text size the refill readout uses the right side of Core")
        XCTAssertLessThan(abs(active.frame.midY - next.frame.midY), max(active.frame.height, next.frame.height) / 2,
                          "Refill sits beside, not below, the balance")
        let vaultState = app.staticTexts["photons-vault-state"]
        XCTAssertTrue(vaultState.isHittable && vaultState.label.contains("Vault empty"))
        XCTAssertFalse(app.buttons["photons-refill"].exists)
        let unavailable = app.staticTexts["photons-store-unavailable"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 10))
        let sheet = app.scrollViews["photons-scroll"]
        for _ in 0..<3 where !unavailable.isHittable { sheet.swipeUp(velocity: .slow) }
        XCTAssertTrue(unavailable.isHittable, "Unavailable packs are shown honestly, not a blank heading")
        XCTAssertFalse(app.staticTexts["Get Photons"].exists)
        XCTAssertFalse(app.buttons["photons-buy-glimmer"].exists)
        attachScreenshot(app, "55-photon-wallet-empty-compact")
        app.closeSheet()
    }

    @MainActor
    func testReserveReplacesAdUntilCombinedBalanceIsInsufficient() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-sample-photon-reserve", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 10))
        let status = app.descendants(matching: .any)["token-bank"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "0 of 10"), object: status)], timeout: 5)
        app.buttons["daily-sudoku"].tap()
        let refill = app.buttons["photon-refill"]
        XCTAssertTrue(refill.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ad-unlock-watch"].exists)
        XCTAssertFalse(app.buttons["ad-unlock-shop"].exists)
        XCTAssertFalse(app.buttons["ad-unlock-plus"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shortfall-vault"].exists)
        attachScreenshot(app, "ui-photon-admission-reserve")
        refill.tap()
        let play = app.buttons["ad-unlock-tokens"]
        XCTAssertTrue(play.isEnabled)
        XCTAssertFalse(app.buttons["ad-unlock-watch"].exists)
        play.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30))

        app.terminate()
        app.launchArguments = app.launchArguments.filter { $0 != "-sample-photon-reserve" } + ["-sample-photon-empty"]
        app.launch()
        app.waitForGameLanding()
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 10))
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "0 of 10"), object: status)], timeout: 5)
        app.buttons["daily-sudoku"].tap()
        XCTAssertTrue(app.buttons["ad-unlock-watch"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["photon-refill"].exists)
    }

    @MainActor
    func testMockAdCreditsCoreAndDeliversRequestedHint() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-sample-photon-one", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        var core = app.photonBalance()
        XCTAssertTrue(core.waitForExistence(timeout: 10))
        // Wait for purchase readiness, then require the precise fixture balance.
        // A wrong balance does not pass merely because the HUD has loaded.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", "Loading photons"), object: core)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed, "Photon HUD readiness")
        XCTAssertEqual(core.label, "1 of 10 photons", "expected the isolated one-Photon fixture")
        app.assertOnScreen(core, "initial Photon balance")
        let daily = app.buttons["daily-sudoku"]
        XCTAssertTrue(daily.isHittable)
        daily.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        core = app.photonBalance()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "0 of 10"), object: core)], timeout: 5)
        let hint = app.buttons["game-tool-hint"]
        XCTAssertTrue(hint.isHittable)
        hint.tap()
        let watchButtons = app.buttons.matching(identifier: "game-photon-watch")
        let ad = app.buttons["game-photon-watch"]
        XCTAssertTrue(ad.waitForExistence(timeout: 10))
        XCTAssertEqual(watchButtons.count, 1, "only a single visible ad action")
        XCTAssertTrue(ad.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["shortfall-core"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shortfall-next"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shortfall-vault"].exists)
        XCTAssertFalse(app.buttons["game-photon-shop"].exists)
        XCTAssertTrue(app.buttons["game-photon-wait"].isHittable)
        attachScreenshot(app, "ui-game-shortfall")
        ad.tap()
        let cancelAd = app.buttons["hint-ad-cancel"]
        XCTAssertTrue(cancelAd.waitForExistence(timeout: 10))
        cancelAd.tap()
        XCTAssertTrue(cancelAd.waitForNonExistence(timeout: 10))
        XCTAssertTrue(core.label.contains("0 of 10"), "Cancelled flight never credits")
        let resume = app.buttons["Resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(hint.isHittable)
        hint.tap()
        XCTAssertTrue(ad.waitForExistence(timeout: 10))
        ad.tap()
        let done = app.buttons["hint-ad-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["hint-ad-plus"].exists)
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: done)], timeout: 12)
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hint-text"].waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "4 of 10"), object: core)], timeout: 5)
    }

    @MainActor
    func testPaidDailyHeadStartsAndPreclearedPuzzlesArePlayable() {
        for (fixture, expected) in [("-sample-eternity", "easy"), ("-sample-infinity", "medium")] {
            let app = XCUIApplication.onTestDay()
            app.launchArguments += ["-sample-dailies", "0", fixture, "-test-store", "-reset-test-store"]
            app.launch()
            app.waitForGameLanding()
            let level = app.buttons["daily-level-\(expected)"]
            wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: level)], timeout: 15)
            let stardust = app.descendants(matching: .any)["daily-stardust"]
            XCTAssertTrue(stardust.waitForExistence(timeout: 5))
            XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "daily-stardust").count, 1)
            XCTAssertTrue(stardust.label.contains("0 Stardust"))
            let lunar = app.buttons["daily-level-beginner"]
            XCTAssertTrue(lunar.isHittable)
            lunar.tap()
            XCTAssertTrue(app.descendants(matching: .any)["daily-precleared-beginner"].waitForExistence(timeout: 5))
            let sudoku = app.buttons["daily-sudoku"]
            XCTAssertTrue(sudoku.label.contains("no time record"))
            XCTAssertTrue(sudoku.isHittable)
            sudoku.tap()
            XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30))
            app.terminate()
        }
    }

    @MainActor
    func testResetProgressReappliesActivePaidDailyHeadStart() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-sample-infinity", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let stellar = app.buttons["daily-level-medium"]
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: stellar)], timeout: 15)
        app.openTab("Profile")
        app.scrollToTop()
        app.buttons["profile-settings"].tap()
        let reset = app.buttons["Reset all progress"]
        app.assertReachable(reset, "actual reset progress control")
        reset.tap()
        let confirm = app.buttons["Reset"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        app.goBack()
        app.openTab("Today")
        for rank in ["beginner", "easy"] {
            let precleared = app.buttons["daily-level-\(rank)"]
            XCTAssertTrue(precleared.waitForExistence(timeout: 5))
            wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "pre-cleared"), object: precleared)], timeout: 5)
        }
        XCTAssertTrue(stellar.isSelected)
    }

    @MainActor
    func testMazeSwipesAndTapsUseLiteralEdges() throws {
        // Pinned generated daily set; first two tiers are earned in the existing isolated test fixture.
        let app = XCUIApplication()
        app.launchArguments += ["-today", "2026-12-23", "-player-seed", "1",
                                "-sample-dailies", "10", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        app.openTab("Today")
        let medium = app.buttons["daily-level-medium"]
        XCTAssertTrue(medium.waitForExistence(timeout: 10) && medium.isHittable)
        medium.tap()
        XCTAssertTrue(medium.isSelected, "The real Stellar daily tier is selected")
        let daily = app.buttons["daily-medium-maze"]
        XCTAssertTrue(daily.waitForExistence(timeout: 10) && daily.isHittable)
        XCTAssertTrue(daily.label.contains("Maze") && daily.label.contains("Stellar"))
        daily.tap()
        let cells = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "maze-cell-"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let n = 10
        XCTAssertEqual(cells.count, n * n)
        func cell(_ index: Int) -> XCUIElement { cells.matching(identifier: "maze-cell-\(index)").firstMatch }
        let directions = [("north", -n), ("east", 1), ("south", n), ("west", -1)]
        func opens(_ index: Int, _ direction: String) -> Bool {
            guard let side = cell(index).label.components(separatedBy: "open to the ").last else { return false }
            return side.contains(direction)
        }
        // A three-way junction has at least one straight-through pair. Choose it from
        // the generated maze's accessible, on-screen corridors, not an injected board.
        let joint = try XCTUnwrap((0..<n*n).first { i in
            directions.filter { direction, offset in
                (0..<n*n).contains(i + offset) && opens(i, direction)
            }.count >= 3 && !cell(i).label.contains("entrance") && !cell(i).label.contains("exit")
        })
        let vertical = opens(joint,"north") && opens(joint,"south")
        let a = joint + (vertical ? -n : -1), b = joint + (vertical ? n : 1)
        let side = try XCTUnwrap(directions.first { direction,offset in
            joint+offset != a && joint+offset != b && (0..<n*n).contains(joint+offset) && opens(joint,direction)
        })
        let c = joint+side.1
        func center(_ index: Int) -> XCUICoordinate {
            cell(index).coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5))
        }
        func swipe(_ from: Int, _ to: Int) {
            XCTAssertTrue(cell(from).isHittable && cell(to).isHittable)
            center(from).press(forDuration: 0.1, thenDragTo: center(to))
        }
        func tapEdge(_ a: Int, _ b: Int) {
            let p = cell(a).frame, q = cell(b).frame, window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: (p.midX+q.midX)/2-window.frame.minX,
                                                                                  dy: (p.midY+q.midY)/2-window.frame.minY)).tap()
        }
        let undo = app.buttons["game-tool-undo"], clock = app.buttons["game-clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 5) && clock.isHittable)
        let idle = clock.label
        XCTAssertTrue(idle.contains("0:00") && idle.contains("first move"), "The untouched puzzle clock waits at zero")
        tapEdge(joint,c)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertEqual(clock.label, idle, "Tapping the empty edge is a genuine no-op, including the idle clock")
        XCTAssertTrue(clock.label.contains("0:00") && clock.label.contains("first move"))
        swipe(a,b)
        XCTAssertTrue(undo.isEnabled)
        let running = NSPredicate(format: "label BEGINSWITH %@ AND NOT (label CONTAINS %@)", "Pause,", "first move")
        wait(for: [XCTNSPredicateExpectation(predicate: running, object: clock)], timeout: 5)
        XCTAssertFalse(clock.label.contains("first move"), "A real drawn edge starts the clock")
        let drawn = cell(joint).label
        XCTAssertTrue(drawn.contains("drawn " + (vertical ? "north, south" : "east, west")))
        swipe(b,a)
        XCTAssertEqual(cell(joint).label, drawn)
        swipe(joint,c)
        XCTAssertNotEqual(cell(joint).label, drawn)
        tapEdge(joint,c)
        XCTAssertEqual(cell(joint).label, drawn)
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        XCTAssertEqual(cell(joint).label, drawn)
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        XCTAssertTrue(cell(joint).label.contains("no drawn edges"))
    }

    @MainActor
    func testSoloCorrectionsStayFreeInVisibleControls() {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        app.openTab("Today")
        let daily = app.buttons["daily-sudoku"]
        app.waitForPlayable(daily)
        daily.tap()
        XCTAssertTrue(app.buttons["number-pad-1"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        app.waitForPlayable(app.buttons["number-pad-1"])
        let empty = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'number-grid-cell-' AND label CONTAINS ', empty'"))
        let cells = empty.allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertGreaterThanOrEqual(cells.count, 3)
        let ids = cells.prefix(3).map(\.identifier)
        let bank = app.photonBalance()
        XCTAssertTrue(bank.waitForExistence(timeout: 5))
        let originalBalance = bank.label
        let undo = app.buttons["game-tool-undo"]
        let erase = app.buttons["game-tool-erase"]
        for id in ids {
            let cell = app.descendants(matching: .any)[id]
            app.waitForPlayable(cell)
            cell.tap()
            app.buttons["number-pad-1"].tap()
            XCTAssertFalse(cell.label.contains(", empty"))
        }
        let first = app.descendants(matching: .any)[ids[0]]
        first.tap()
        app.buttons["number-pad-2"].tap()
        XCTAssertEqual(undo.label, "Undo")
        XCTAssertEqual(erase.label, "Erase")
        erase.tap()
        XCTAssertTrue(first.label.contains(", empty"))
        undo.tap()
        XCTAssertFalse(first.label.contains(", empty"))
        undo.tap()
        XCTAssertEqual(undo.label, "Undo")
        XCTAssertEqual(bank.label, originalBalance)
        XCTAssertFalse(app.buttons["game-clock"].label.contains("first move"))
    }

    @MainActor
    func testTokenStatusStaysVisibleAboveSoloBoard() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        let status = app.descendants(matching: .any)["token-bank"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10 of 10"), object: status)], timeout: 5)
        app.assertOnScreen(status, "balance near the top")
        let normalFrame = status.frame
        let usesShoulder = status.elementType == .button
        attachScreenshot(app, "49-photon-hud-normal-full")
        app.buttons["daily-sudoku"].tap()
        let cell = app.descendants(matching: .any)["number-grid-cell-0"]
        XCTAssertTrue(cell.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "9 of 10"), object: status)], timeout: 5)
        for id in ["game-tool-check", "game-tool-hint", "game-rules"] {
            app.assertOnScreen(app.buttons[id], "solo toolbar: \(id)")
        }
        XCTAssertLessThanOrEqual(status.frame.maxY, cell.frame.minY, "the balance never overlays the board")
        // The time is the pause button, beside the cutout or, without one, in the top bar.
        let clock = app.buttons["game-clock"]
        app.assertOnScreen(clock, "the clock that pauses")
        XCTAssertTrue(clock.isHittable)
        let playingFrame = status.frame
        if usesShoulder && status.elementType == .button {
            XCTAssertEqual(playingFrame.midX, normalFrame.midX, accuracy: 1)
            XCTAssertEqual(playingFrame.midY, normalFrame.midY, accuracy: 1)
            XCTAssertEqual(playingFrame.width, normalFrame.width, accuracy: 1)
            XCTAssertEqual(playingFrame.height, normalFrame.height, accuracy: 1)
            // Both visible capsules use the same geometry within these
            // symmetric accessible shoulder hit targets.
            XCTAssertEqual(clock.frame.midY, playingFrame.midY, accuracy: 1)
            XCTAssertEqual(clock.frame.width, playingFrame.width, accuracy: 1)
            XCTAssertEqual(clock.frame.height, playingFrame.height, accuracy: 1)
            XCTAssertGreaterThanOrEqual(clock.frame.height, 44)
        }
        attachScreenshot(app, "50-game-top")
        clock.tap()
        let resume = app.buttons["Resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "tapping the time pauses")
        XCTAssertTrue(clock.label.hasPrefix("Resume"))
        app.assertOnScreen(status, "The paused game keeps its Photon HUD")
        XCTAssertEqual(status.frame.midX, playingFrame.midX, accuracy: 1)
        XCTAssertEqual(status.frame.midY, playingFrame.midY, accuracy: 1)
        attachScreenshot(app, "51-game-paused")
        clock.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5), "tapping it again resumes")
        // Until a real move, the solo clock must not start; opening the wallet
        // before that would not need to hold an active clock. Exercise gameplay.
        app.enterOneNumber()
        let running = NSPredicate(format: "label BEGINSWITH %@ AND NOT (label CONTAINS %@)", "Pause,", "first move")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: running, object: clock)], timeout: 10),
                       .completed, "A real move starts the solo clock")
        status.tap()
        let vault = app.descendants(matching: .any)["photons-reserve"]
        XCTAssertTrue(vault.waitForExistence(timeout: 5), "the counter opens Core, Vault and refill")
        XCTAssertTrue(app.descendants(matching: .any)["photons-next-refill"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet-close"].isHittable)
        attachScreenshot(app, "52-game-photons")
        app.closeSheet()
        XCTAssertTrue(vault.waitForNonExistence(timeout: 5))
        let held = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "Resume"), object: clock)
        XCTAssertEqual(XCTWaiter.wait(for: [held], timeout: 10), .completed,
                       "Opening the wallet preserves the running clock's hold")
        XCTAssertTrue(resume.isHittable, "The board remains paused until the player resumes")
        app.goBack()
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("9 of 10"))
        attachScreenshot(app, "49-photon-hud-normal-refilling")
    }

    @MainActor
    func testEveryTabFitsOneScreen() throws {
        continueAfterFailure = true
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-isolated-ui-test-profile", UUID().uuidString]
        app.launch()
        app.waitForGameLanding()

        // Today: the day's five Lunar dailies, and only those, all on screen at once; Solar waits.
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 10))
        for kind in testDayKinds { app.assertReachable(app.buttons["daily-\(kind)"], "daily \(kind)") }
        for kind in allKinds where !testDayKinds.contains(kind) {
            XCTAssertFalse(app.buttons["daily-\(kind)"].exists, "daily \(kind) is not in the day's set")
        }
        app.buttons["daily-level-easy"].tap()
        app.assertReachable(app.descendants(matching: .any)["daily-locked-easy"], "locked Solar level")
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForNonExistence(timeout: 5), "a locked level has no puzzles to press")
        app.buttons["daily-level-beginner"].tap()
        app.scrollToTop()

        // A game takes the whole screen: no tab bar, board and number pad both visible.
        app.buttons["daily-sudoku"].tap()
        let lastCell = app.descendants(matching: .any)["number-grid-cell-80"]
        XCTAssertTrue(lastCell.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let worldsTab = app.tabButton("Atlas")
        XCTAssertFalse(worldsTab.exists && worldsTab.isHittable, "the tabs hide during a game")
        let pad = app.buttons["number-pad-9"], undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(lastCell.isHittable && pad.isHittable && undo.isHittable)
        let gameFrame = app.windows.firstMatch.frame
        if gameFrame.width >= 700 && gameFrame.width >= gameFrame.height * 1.12 {
            XCTAssertLessThanOrEqual(lastCell.frame.maxX, undo.frame.minX, "the board ends before the tools")
        } else {
            XCTAssertLessThanOrEqual(lastCell.frame.maxY, undo.frame.minY, "the board ends above the tools")
        }
        attachScreenshot(app, "02-game-daily-sudoku")
        app.enterOneNumber()
        app.goBack()

        // Back on Today, now with Continue just above the tab bar, everything still fits without
        // scrolling.
        let resume = app.buttons["today-continue"]
        app.assertOnScreen(resume, "continue bar")
        if !app.hasVerticalTabRail && app.tabButton("Today").frame.midY > app.windows.firstMatch.frame.midY {
            XCTAssertLessThanOrEqual(resume.frame.maxY, app.tabButton("Today").frame.minY + 1, "Continue is clear of the native tabs")
        } else {
            XCTAssertGreaterThan(resume.frame.midY, app.windows.firstMatch.frame.midY, "Continue is docked at the bottom")
        }
        for kind in testDayKinds { app.assertOnScreen(app.buttons["daily-\(kind)"], "daily \(kind) with a game to continue") }
        attachScreenshot(app, "01-today")

        // Worlds: one list of every pack, grouped by region. The first region's packs open the
        // screen; any pack opens its sheet with the whole level grid; the last pack scrolls into view.
        app.openTab("Atlas")
        app.scrollToTop()
        let primary = ["Today", "Explore", "Atlas", "League"].map { app.tabButton($0) }
        XCTAssertTrue(primary.allSatisfy { $0.exists && $0.isHittable })
        XCTAssertEqual(app.tabButton("Explore").label, "Explore")
        XCTAssertTrue(app.tabButton("Atlas").isHittable && app.tabButton("Atlas").isSelected)
        XCTAssertFalse(app.buttons.matching(identifier: "tab-profile").allElementsBoundByIndex.contains { $0.isHittable })
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "tab-", "Worlds")).firstMatch.exists)
        app.assertOnScreen(app.buttons["free-play-shelf-sudoku"], "Free Play is directly reachable")
        app.assertReachable(app.descendants(matching: .any)["explore-worlds-heading"], "Worlds section")
        app.assertReachable(app.buttons["pack-grand-tour"], "the first pack")
        attachScreenshot(app, "03-worlds")
        app.openPack("durer-engraving")
        XCTAssertTrue(app.buttons["pack-play-next"].waitForExistence(timeout: 5))
        let lastLevel = app.buttons["pack-level-12"]
        XCTAssertTrue(lastLevel.exists && lastLevel.isHittable, "the whole level grid fits the sheet")
        attachScreenshot(app, "04-pack-sheet")
        app.closeSheet()
        app.assertReachable(app.buttons["pack-indiana-to-tokyo"], "the last pack")
        app.assertOnScreen(app.descendants(matching: .any)["token-bank"], "Photon balance stays visible when Worlds scrolls")

        // Free play: a row at the top of Worlds, and every planet on its own page. The difficulty
        // sheet fits its first size. Tapping the current tab goes back to the top.
        app.openTab("Atlas")
        app.assertOnScreen(app.buttons["free-play-shelf-sudoku"], "the first planet in the row")
        app.buttons["worlds-free-play"].tap()
        XCTAssertTrue(app.buttons["free-play-sudoku"].waitForExistence(timeout: 5), "free play opens")
        attachScreenshot(app, "05-free-play")
        for kind in allKinds { app.assertReachable(app.buttons["free-play-\(kind)"], "free play \(kind)") }
        app.scrollToTop()
        // A type no other test leaves unfinished: those top the sheet.
        app.buttons["free-play-latinSquare"].tap()
        let hard = app.buttons["new-game-hard"]
        XCTAssertTrue(hard.waitForExistence(timeout: 5), "the harder tier still fits")
        XCTAssertFalse(hard.isEnabled, "prior mastery must be earned before checking out a harder puzzle")
        XCTAssertTrue(app.buttons["new-game-beginner"].isHittable, "Beginner tops the list")
        attachScreenshot(app, "06-new-game")
        app.closeSheet()
        // Tapping the current tab goes back to its first page.
        app.openTab("Atlas")
        XCTAssertTrue(app.buttons["worlds-free-play"].waitForExistence(timeout: 5), "back to Worlds")

        // Profile: totals and every planet tile; records and settings open on their own pages.
        app.openTab("Profile")
        attachScreenshot(app, "07-profile")
        for kind in allKinds { app.assertReachable(app.buttons["profile-kind-\(kind)"], "profile \(kind)") }
        app.scrollToTop()
        app.buttons["profile-kind-sudoku"].tap()
        XCTAssertTrue(app.staticTexts["Planet Nine"].waitForExistence(timeout: 5))
        attachScreenshot(app, "08-planet-records")
        app.goBack()
        app.buttons["profile-settings"].tap()
        XCTAssertTrue(app.buttons["Haptic feedback"].waitForExistence(timeout: 5))
        attachScreenshot(app, "09-settings")
        app.goBack()

        // Expedition: the ship's planet and its sites sit clear of the tab bar.
        app.openTab("Expedition")
        let suggested = app.buttons.containing(NSPredicate(format: "identifier BEGINSWITH %@ AND value CONTAINS %@", "expedition-planet-", "suggested destination")).firstMatch
        XCTAssertTrue(suggested.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: suggested)], timeout: 5)
        XCTAssertTrue(suggested.isHittable, "the suggested destination is visible")
        XCTAssertFalse(app.buttons["expedition-panel-close"].exists, "nothing is preselected")
        attachScreenshot(app, "15-expedition-map")
        suggested.tap()
        app.assertOnScreen(app.buttons["expedition-land"], "landing on the selected planet")
        attachScreenshot(app, "15-expedition")

        // Ordinary players now use the five weekly practice slots. Play the
        // actual Monday card instead of the retired one-puzzle legacy button.
        app.openTab("League")
        let practice = app.descendants(matching: .any)["league-practice-notice"]
        XCTAssertTrue(practice.waitForExistence(timeout: 15))
        XCTAssertTrue(practice.label.contains("no live rank or rewards"))
        let firstSlot = app.buttons["league-slot-1"]
        guard firstSlot.waitForExistence(timeout: 10) else { return XCTFail("first weekly challenge exists") }
        app.assertReachable(firstSlot, "first weekly challenge")
        firstSlot.tap()
        let leagueOpen = app.buttons["league-score-open-1"]
        guard leagueOpen.waitForExistence(timeout: 10) else { return XCTFail("weekly challenge Open exists") }
        app.assertReachable(leagueOpen, "weekly practice Open")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: leagueOpen)
        guard XCTWaiter.wait(for: [ready], timeout: 30) == .completed else { return XCTFail("weekly practice is ready") }
        attachScreenshot(app, "12-league")
        leagueOpen.tap()
        XCTAssertTrue(app.descendants(matching: .any)["league-game-label"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        XCTAssertFalse(app.buttons["game-tool-hint"].exists, "league games have no Hint")
        XCTAssertFalse(app.buttons["game-tool-check"].exists, "league games have no Check")
        XCTAssertFalse(app.buttons["game-tool-restart"].exists, "league games cannot restart")
        // The board stays hidden, with no clock, until Start.
        let start = app.buttons["league-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "a league try waits for Start")
        attachScreenshot(app, "13-league-start")
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5), "Start shows the board")
        // testDay is past the fixed-fee week boundary. Explain the rule through
        // the player's actual How to play sheet, not an off-screen test locator.
        let rules = app.buttons["game-rules"]
        app.waitForPlayable(rules)
        rules.tap()
        let fixedCopy = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "same fixed time for your league")).firstMatch
        let gotIt = app.buttons["rules-got-it"]
        XCTAssertTrue(gotIt.waitForExistence(timeout: 5))
        let grabber = app.buttons["Sheet Grabber"]
        if grabber.exists && grabber.isHittable { grabber.swipeUp(velocity: .slow) }
        for _ in 0..<5 where !fixedCopy.exists || !fixedCopy.isHittable {
            guard let scroll = app.scrollViews.allElementsBoundByIndex.first(where: { $0.isHittable }) else { break }
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(fixedCopy.exists && fixedCopy.isHittable, "new weekly practice explains the visible flat fee")
        app.waitForPlayable(gotIt)
        gotIt.tap()
        attachScreenshot(app, "14-league-game")
        app.goBack()
        app.assertReachable(app.buttons["Resume"], "continue the weekly practice try")
        XCTAssertTrue(firstSlot.label.contains("Open attempt"))
        XCTAssertTrue(app.descendants(matching: .any)["league-clock"].waitForExistence(timeout: 5), "the try's clock runs on League")
        attachScreenshot(app, "14-league-clock")

        // Archive, from Profile: by date opens a day's dailies; by puzzle lists every day of one type.
        app.openArchive()
        // The chosen view is remembered between launches, so pick By date rather than assume it.
        let byDate = app.segmentedControls["archive-browse"].buttons["By date"]
        XCTAssertTrue(byDate.waitForExistence(timeout: 5))
        byDate.tap()
        // The app runs on the test day, so that is the newest day in the archive.
        let todayKey = testDay
        let todayRow = app.buttons["archive-\(todayKey)"]
        XCTAssertTrue(todayRow.waitForExistence(timeout: 5), "today is the newest day in the archive")
        XCTAssertTrue(app.staticTexts["archive-month"].exists, "By date is a month calendar")
        XCTAssertFalse(app.buttons["archive-month-next"].isEnabled, "there is no month after today's")
        attachScreenshot(app, "10-archive-by-date")
        todayRow.tap()
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 5), "a day lists its ladder")
        app.goBack()
        app.segmentedControls["archive-browse"].buttons["By puzzle"].tap()
        for kind in allKinds { app.assertReachable(app.buttons["archive-kind-\(kind)"], "archive \(kind)") }
        app.scrollToTop()
        app.buttons["archive-kind-futoshiki"].tap()
        XCTAssertTrue(app.buttons["archive-futoshiki-\(todayKey)"].waitForExistence(timeout: 5),
                      "a puzzle shows every archive day in the calendar")
        attachScreenshot(app, "11-archive-by-puzzle")
    }

    /// Native navigation is the only presentation, including large text.
    @MainActor
    func testNativeTabsKeepStableSelectionAndReachability() throws {
        continueAfterFailure = false
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication.onTestDay()
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
            app.launch()
            app.waitForGameLanding()
            let today = app.tabButton("Today"), window = app.windows.firstMatch.frame
            app.waitForPlayable(today)
            XCTAssertTrue(today.isSelected, "the app opens on Today")
            let controls = ["Today", "Explore", "Atlas", "League"].map { app.tabButton($0) }
            XCTAssertTrue(controls.allSatisfy { $0.exists && $0.isEnabled && $0.isHittable })
            XCTAssertEqual(Set(controls.map(\.label)).count, 4)
            XCTAssertTrue(app.tabBars.firstMatch.exists, "The actual system tab bar owns the controls")
            let positions = controls.map { $0.frame.midX }
            XCTAssertTrue(positions == positions.sorted() || positions == positions.sorted(by: >),
                          "Today, Explore and Atlas precede League (mirrored for RTL)")
            for name in ["Explore", "Atlas", "League"] {
                let control = app.tabButton(name)
                app.waitForPlayable(control)
                XCTAssertTrue(window.intersects(control.frame))
                control.tap()
                XCTAssertTrue(control.isSelected)
                XCTAssertFalse(today.isSelected)
                if size.hasSuffix("XXXL") { attachScreenshot(app, "31-large-text-\(name.lowercased())") }
            }
            app.openTab("Atlas")
            let profile = app.buttons["root-profile"]
            app.waitForPlayable(profile)
            // Accessibility sizes turn off the shoulder HUD. The real fallback count must
            // not displace the account/settings entrance from the trailing header edge.
            if size.hasSuffix("XXXL") {
                let count = app.descendants(matching: .any)["atlas-progress-count"]
                XCTAssertTrue(count.waitForExistence(timeout: 5), "Atlas fallback progress is visible")
                XCTAssertFalse(count.frame.isEmpty)
                XCTAssertTrue(window.contains(count.frame))
                XCTAssertFalse(profile.frame.intersects(count.frame), "Progress never obscures Profile")
                if (positions.first ?? 0) > (positions.last ?? 0) {
                    XCTAssertLessThanOrEqual(profile.frame.minX, count.frame.minX + 1, "Trailing Profile mirrors for RTL")
                } else {
                    XCTAssertGreaterThanOrEqual(profile.frame.maxX + 1, count.frame.maxX, "Profile stays at the trailing edge")
                }
            }
            app.openTab("Profile")
            let close = app.buttons["profile-close"]
            app.waitForPlayable(close)
            if size.hasSuffix("XXXL") {
                let settings = app.buttons["profile-settings"]
                app.assertReachable(settings, "Profile settings")
                app.waitForPlayable(settings)
                settings.tap()
                XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
                app.goBack()
                app.waitForPlayable(close)
            }
            XCTAssertFalse(today.exists && today.isHittable)
            for _ in 0..<3 { app.swipeUp() }
            app.waitForPlayable(close)
            close.tap()
            app.waitForPlayable(app.tabButton("Atlas"))
            XCTAssertTrue(app.tabButton("Atlas").isSelected, "Avatar close returns to the exact Atlas route")
            app.waitForPlayable(today)
            today.tap()
            XCTAssertTrue(today.isSelected)
        }
    }

    /// Genuine native prominent separation, available only on modern OS.
    @MainActor
    func testBalancedNativeTabsAndLeagueHeaderNavigation() throws {
        continueAfterFailure = false
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native prominent layout requires iOS 27") }
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.onTestDay()
        app.launch()
        app.waitForGameLanding()
        let controls = ["Today", "Explore", "Atlas", "League"].map { app.tabButton($0) }
        XCTAssertTrue(controls.allSatisfy { $0.exists && $0.isHittable })
        XCTAssertTrue(app.tabBars.firstMatch.exists)
        let x = controls.map { $0.frame.midX }
        XCTAssertTrue(x == x.sorted() || x == x.sorted(by: >))
        XCTAssertFalse(app.buttons.matching(identifier: "tab-profile").allElementsBoundByIndex.contains { $0.isHittable })
        attachScreenshot(app, "native27-balanced-prominent-league")
        app.openTab("Atlas")
        attachScreenshot(app, "native27-atlas-selected")
        app.openTab("Explore")
        XCTAssertFalse(app.tabButton("Atlas").isSelected)
        app.openTab("Atlas")
        app.openTab("Profile")
        XCTAssertFalse(controls[0].exists && controls[0].isHittable)
        let close = app.buttons["profile-close"]
        app.waitForPlayable(close)
        close.tap()
        app.waitForPlayable(app.tabButton("Atlas"))
        XCTAssertTrue(app.tabButton("Atlas").isSelected)
        app.openTab("League")
        attachScreenshot(app, "native27-prominent-league-selected")
        app.openTab("Profile")
        app.waitForPlayable(close)
        close.tap()
        XCTAssertTrue(app.tabButton("League").isSelected, "Profile returns to League")
    }

    /// The real saved board is resumed through one native accessory or inline
    /// contextual action, on any supported OS, without charging twice.
    @MainActor
    func testNativeResumeAccessoryPreservesGame() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "0", "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        app.openTab("Today")
        let resume = app.buttons["today-continue"]
        XCTAssertFalse(resume.exists, "No filler accessory before a puzzle is played")
        let daily = app.buttons["daily-sudoku"]
        app.waitForPlayable(daily)
        daily.tap()
        XCTAssertTrue(app.buttons["number-pad-9"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let edited = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'number-grid-cell-' AND label CONTAINS ', empty'")).firstMatch
        app.waitForPlayable(edited)
        let editedID = edited.identifier, beforeEntry = edited.label
        app.enterOneNumber()
        let enteredCell = app.descendants(matching: .any)[editedID]
        let savedEntry = enteredCell.label
        XCTAssertNotEqual(savedEntry, beforeEntry)
        app.goBack()
        app.waitForPlayable(resume)
        let difficultyAccessory = app.descendants(matching: .any)["today-difficulty-accessory"]
        XCTAssertFalse(difficultyAccessory.exists && difficultyAccessory.isHittable, "Resume keeps the single native accessory slot")
        let pagePicker = app.buttons["daily-level-beginner"]
        app.waitForPlayable(pagePicker)
        XCTAssertEqual(app.buttons.matching(identifier: "daily-level-beginner").allElementsBoundByIndex.filter(\.isHittable).count, 1)
        let bank = app.descendants(matching: .any)["token-bank"]
        XCTAssertTrue(bank.waitForExistence(timeout: 5))
        let balance = bank.label
        XCTAssertTrue(balance.contains("9 of 10"))
        app.openTab("Atlas")
        app.waitForPlayable(resume)
        XCTAssertEqual(app.buttons.matching(identifier: "today-continue").allElementsBoundByIndex.filter(\.isHittable).count, 1)
        XCTAssertEqual(bank.label, balance)
        let atlas = app.tabButton("Atlas")
        app.waitForPlayable(atlas)
        XCTAssertTrue(app.tabBars.firstMatch.exists)
        XCTAssertFalse(resume.frame.intersects(atlas.frame), "The contextual action does not cover navigation")
        attachScreenshot(app, "native-tab-resume-accessory")
        app.openTab("Profile")
        XCTAssertFalse(resume.exists && resume.isHittable)
        app.openTab("Atlas")
        app.waitForPlayable(resume)
        resume.tap()
        let paused = app.buttons["Resume"].firstMatch
        app.waitForPlayable(paused, timeout: 30)
        XCTAssertFalse(atlas.exists && atlas.isHittable)
        XCTAssertFalse(resume.exists && resume.isHittable)
        paused.tap()
        app.waitForPlayable(enteredCell)
        XCTAssertEqual(enteredCell.label, savedEntry)
        app.goBack()
        app.waitForPlayable(atlas)
        XCTAssertTrue(atlas.isSelected)
        XCTAssertEqual(bank.label, balance, "Resume does not spend a second Photon")
        app.waitForPlayable(resume)
        let hide = app.buttons["today-continue-hide"]
        app.waitForPlayable(hide)
        hide.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5))
        app.openTab("Today")
        app.waitForPlayable(daily)
        if #available(iOS 26.1, *), app.windows.firstMatch.frame.width < 600, !app.hasVerticalTabRail {
            XCTAssertTrue(difficultyAccessory.waitForExistence(timeout: 5), "Dismissed Resume gives its slot back to difficulty")
        }
        daily.tap()
        app.waitForPlayable(paused, timeout: 30)
        app.goBack()
        XCTAssertEqual(bank.label, balance)
    }

    @MainActor
    func testDiscoveryAccessoryRoutesToTheRealFrontier() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-discovery-preview", "-sample-world-mastery", "-isolated-ui-test-profile",
                                UUID().uuidString, "-test-store", "-reset-test-store"]
        app.launch()
        app.waitForGameLanding()
        app.openTab("Atlas")
        let cue = app.buttons["nav-odyssey-discovery"]
        app.waitForPlayable(cue)
        XCTAssertEqual(app.buttons.matching(identifier: cue.identifier).allElementsBoundByIndex.filter(\.isHittable).count, 1)
        XCTAssertFalse(cue.frame.intersects(app.tabButton("Atlas").frame))
        cue.tap()
        XCTAssertTrue(app.descendants(matching: .any)["frontier-progress"].waitForExistence(timeout: 10))
        XCTAssertFalse(cue.exists && cue.isHittable)
        XCTAssertTrue(app.buttons["frontier-explore-takuzu"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSettingsNoLongerOfferNavigationStyle() throws {
        continueAfterFailure = false
        let app = XCUIApplication.onTestDay()
        app.launch()
        app.waitForGameLanding()
        app.openTab("Profile")
        let settings = app.buttons["profile-settings"]
        app.waitForPlayable(settings)
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for _ in 0..<5 {
            XCTAssertFalse(app.buttons["settings-nav-classic"].exists)
            XCTAssertFalse(app.buttons["settings-nav-liquid-glass"].exists)
            app.swipeUp()
        }
        app.goBack()
        app.openTab("Today")
        app.terminate()
        app.launch()
        app.waitForGameLanding()
        app.waitForPlayable(app.tabButton("Today"))
        XCTAssertTrue(app.tabBars.firstMatch.exists)
    }

    /// The five dailies stay balanced, and on one screen, however far along the player is.
    @MainActor
    func testFiveDailiesStayBalanced() throws {
        continueAfterFailure = true
        // Untouched: one planet on top and two pairs, the same distance either side of the middle.
        let app = launchDailies(solved: 0)
        assertBalanced(app, testDayKinds.map { "daily-\($0)" })
        attachScreenshot(app, "20-dailies-new")
        app.buttons["daily-level-easy"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["daily-locked-easy"].waitForExistence(timeout: 5))
        settle()
        attachScreenshot(app, "21-dailies-locked")

        // Partway through a level.
        let started = launchDailies(solved: 3)
        assertBalanced(started, testDayKinds.map { "daily-\($0)" })
        attachScreenshot(started, "22-dailies-started")

        // Lunar cleared: the tab opens on Solar, and Lunar shows the way on.
        let cleared = launchDailies(solved: 7)
        XCTAssertTrue(cleared.buttons["daily-level-easy"].isSelected, "Today opens on the level still to clear")
        attachScreenshot(cleared, "23-dailies-second-level")
        cleared.buttons["daily-level-beginner"].tap()
        XCTAssertTrue(cleared.buttons["daily-next"].waitForExistence(timeout: 5))
        let extrasOffer = cleared.buttons["daily-extras-plus-beginner"]
        XCTAssertTrue(extrasOffer.waitForExistence(timeout: 5), "one line about the extras")
        XCTAssertTrue(extrasOffer.isHittable)
        settle()
        assertBalanced(cleared, testDayKinds.map { "daily-\($0)" })
        attachScreenshot(cleared, "24-dailies-cleared")
        cleared.buttons["daily-next"].tap()
        XCTAssertTrue(cleared.buttons["daily-level-easy"].isSelected, "On to Solar")

        // Infinity adds the rest of a cleared level's types in one row.
        let infinity = launchDailies(solved: 7, ["-sample-infinity"])
        infinity.buttons["daily-level-beginner"].tap()
        XCTAssertTrue(infinity.buttons["daily-extra-beginner-takuzu"].waitForExistence(timeout: 5), "extras")
        settle()
        attachScreenshot(infinity, "25-dailies-extras")
        assertCentredLines(infinity, "daily-extra-beginner-", count: 18)
        infinity.assertReachable(infinity.buttons["daily-extra-beginner-lightUp"], "the last extra")
        attachScreenshot(infinity, "25-dailies-extras-all")

        // With a game to continue, the page scrolls behind Continue, which stays where it is.
        infinity.scrollToTop()
        infinity.assertReachable(infinity.buttons["daily-extra-beginner-latinSquare"], "an extra")
        infinity.buttons["daily-extra-beginner-latinSquare"].tap()
        XCTAssertTrue(infinity.buttons["game-tool-undo"].waitForExistence(timeout: 30))
        infinity.dismissFirstRules()
        infinity.enterOneNumber()
        infinity.goBack()
        let resume = infinity.buttons["today-continue"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "a game to continue")
        infinity.scrollToTop()
        settle()
        let place = resume.frame
        attachScreenshot(infinity, "25-dailies-extras-continue")
        infinity.assertReachable(infinity.buttons["daily-extra-beginner-lightUp"], "the last extra above Continue")
        XCTAssertEqual(resume.frame.minY, place.minY, accuracy: 1, "Continue stays put while Today scrolls")
        attachScreenshot(infinity, "25-dailies-extras-continue-all")

        // Each level has its own body in the middle, from the moon to the whole cosmos.
        let top = launchDailies(solved: 23, ["-sample-infinity"])
        settle()
        attachScreenshot(top, "28-dailies-cosmic")
        for (level, name) in [("hard", "galactic"), ("medium", "stellar")] {
            top.buttons["daily-level-\(level)"].tap()
            settle()
            attachScreenshot(top, "28-dailies-\(name)")
        }
    }

    /// Continue shows only for a game whose clock has started, and can be put away by a swipe or
    /// its close button. The game is untouched: its own place resumes it.
    @MainActor
    func testContinueCanBePutAway() throws {
        continueAfterFailure = true
        let app = launchDailies(solved: 0)
        let resume = app.buttons["today-continue"], sudoku = app.buttons["daily-sudoku"]
        sudoku.tap()
        XCTAssertTrue(app.buttons["number-pad-9"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        app.goBack()
        XCTAssertTrue(sudoku.waitForExistence(timeout: 5))
        settle()
        XCTAssertFalse(resume.exists, "a puzzle that was only opened isn't offered")

        sudoku.tap()
        XCTAssertTrue(app.buttons["number-pad-9"].waitForExistence(timeout: 30))
        app.enterOneNumber()
        app.goBack()
        app.assertOnScreen(resume, "continue bar")

        // A nudge springs back; a swipe puts it away without opening the game.
        let from = resume.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 30, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.4)
        settle()
        app.assertOnScreen(resume, "continue bar after a nudge")
        resume.swipeLeft()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5), "a swipe puts Continue away")
        XCTAssertTrue(sudoku.isHittable, "and stays on Today")

        // The puzzle's own place has the game, paused. Playing on brings Continue back.
        sudoku.tap()
        let paused = app.buttons["Resume"].firstMatch
        XCTAssertTrue(paused.waitForExistence(timeout: 30), "it opens paused, as it was left")
        app.goBack()
        settle()
        XCTAssertFalse(resume.exists, "looking at it isn't playing it")
        sudoku.tap()
        XCTAssertTrue(paused.waitForExistence(timeout: 30))
        paused.tap()
        app.enterOneNumber()
        app.goBack()
        app.assertOnScreen(resume, "continue bar once it's played again")

        app.buttons["today-continue-hide"].tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5), "the close button puts it away too")
        attachScreenshot(app, "34-continue-put-away")
        app.openTab("Atlas")
        app.buttons["free-play-shelf-sudoku"].tap()
        XCTAssertTrue(app.buttons["unfinished-0"].waitForExistence(timeout: 5), "its planet lists it")
        attachScreenshot(app, "35-unfinished-on-its-planet")
        app.buttons["unfinished-0"].tap()
        XCTAssertTrue(paused.waitForExistence(timeout: 30), "and opens it")
    }

    /// Clearing a level flies to the next: pictures along the way, then a real flight that lands
    /// on the next level, and one that is skipped.
    @MainActor
    func testClearingALevelFliesToTheNext() throws {
        continueAfterFailure = true
        for (name, at) in [("takeoff", "0.24"), ("passing", "0.45"), ("arriving", "0.72"), ("landing", "0.92")] {
            let app = launchDailies(solved: 5, ["-replay-clear", "beginner", "-flight-at", at])
            XCTAssertTrue(app.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 5), name)
            attachScreenshot(app, "30-flight-\(name)")
        }
        let locked = launchDailies(solved: 15, ["-replay-clear", "medium", "-flight-at", "0.72"])
        XCTAssertTrue(locked.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 5))
        attachScreenshot(locked, "31-flight-arrives-locked")
        let finale = launchDailies(solved: 25, ["-replay-clear", "expert", "-flight-at", "0.6", "-sample-infinity"])
        XCTAssertTrue(finale.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 5))
        attachScreenshot(finale, "32-flight-finale")
        // Dev replays fly as a first time (the whole screen into space); a repeat is the ordinary
        // flight, and higher levels fly grander.
        for (name, at) in [("repeat-passing", "0.45"), ("repeat-arriving", "0.72")] {
            let repeated = launchDailies(solved: 5, ["-replay-clear", "beginner", "-repeat-flights", "-flight-at", at])
            XCTAssertTrue(repeated.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 5), name)
            attachScreenshot(repeated, "36-flight-\(name)")
        }
        let grand = launchDailies(solved: 20, ["-replay-clear", "hard", "-repeat-flights", "-flight-at", "0.76", "-sample-infinity"])
        XCTAssertTrue(grand.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 5))
        attachScreenshot(grand, "37-flight-grand-arriving")

        let app = launchDailies(solved: 5, ["-replay-clear", "beginner"])
        // On a busy Mac it can be over before the first look, so check where it ends, not that it was seen.
        let landed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.buttons["daily-level-easy"])
        XCTAssertEqual(XCTWaiter.wait(for: [landed], timeout: 20), .completed, "it flies on to Solar")
        XCTAssertTrue(app.descendants(matching: .any)["space-flight"].waitForNonExistence(timeout: 10), "the flight lands by itself")
        settle()
        attachScreenshot(app, "33-flight-landed")

        let skipped = launchDailies(solved: 5, ["-replay-clear", "beginner", "-flight-at", "0.3"])
        let held = skipped.descendants(matching: .any)["space-flight"]
        XCTAssertTrue(held.waitForExistence(timeout: 5))
        held.tap()
        XCTAssertTrue(held.waitForNonExistence(timeout: 5), "a tap skips the flight")
        XCTAssertTrue(skipped.buttons["daily-level-easy"].isSelected, "and still ends on Solar")
    }

    /// Larger text: still in orbit up to the largest ordinary size, then a list.
    @MainActor
    func testDailiesAtLargerTextSizes() throws {
        continueAfterFailure = true
        let large = launchDailies(solved: 2, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        assertBalanced(large, testDayKinds.map { "daily-\($0)" }, onOneScreen: false)
        attachScreenshot(large, "26-dailies-largest-ordinary-text")
        // Exercise the width-adapted native menu only if the real system layout chose it.
        // The ordinary bar remains non-minimizing; do not force inline placement in the test.
        let largeAccessory = large.descendants(matching: .any)["today-difficulty-accessory"]
        let largeMenu = large.buttons["daily-levels"]
        if largeAccessory.exists && largeMenu.exists && largeMenu.isHittable {
            inspectDifficultyMenu(large)
        }

        let list = launchDailies(solved: 2, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(list.descendants(matching: .any)["daily-levels"].exists, "a menu of levels")
        attachScreenshot(list, "27-dailies-accessibility-text")
        // Accessibility Dynamic Type deliberately keeps the original page menu.
        inspectDifficultyMenu(list)
        for kind in testDayKinds { list.assertReachable(list.buttons["daily-\(kind)"], "daily \(kind)") }
    }

    @MainActor
    private func inspectDifficultyMenu(_ app: XCUIApplication) {
        let menu = app.buttons["daily-levels"]
        app.scrollToTop()
        let bank = app.photonBalance()
        let balance = bank.exists && bank.isHittable && bank.label.contains(" of ") ? bank.label : nil

        func choose(_ raw: String, title: String) {
            app.scrollToTop()
            app.assertReachable(menu, "difficulty menu")
            guard menu.isEnabled && menu.isHittable else {
                XCTFail("The visible difficulty menu could not be opened")
                return
            }
            menu.tap()
            // SwiftUI menus can expose the actual action by its native label instead of its
            // identifier. Only tap a visible, enabled action in the opened menu.
            let identified = app.buttons.matching(identifier: "daily-level-menu-\(raw)")
            let labelled = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ", "))
            func visibleAction() -> XCUIElement? {
                (identified.allElementsBoundByIndex + labelled.allElementsBoundByIndex)
                    .first { $0.exists && $0.isEnabled && $0.isHittable }
            }
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                visibleAction() != nil
            }, object: nil)
            guard XCTWaiter.wait(for: [ready], timeout: 5) == .completed, let action = visibleAction() else {
                XCTFail("The visible \(title) menu action could not be found")
                return
            }
            action.tap()
        }

        choose("easy", title: "Solar")
        let locked = app.descendants(matching: .any)["daily-locked-easy"]
        XCTAssertTrue(locked.waitForExistence(timeout: 10), "Solar remains locked after selecting it")
        app.scrollToTop()
        app.assertReachable(menu, "selected Solar menu")
        XCTAssertTrue(menu.label.contains("Solar") && menu.label.contains("locked"))
        choose("beginner", title: "Lunar")
        app.scrollToTop()
        app.assertReachable(menu, "selected Lunar menu")
        XCTAssertTrue(menu.label.contains("Lunar"))
        XCTAssertTrue(locked.waitForNonExistence(timeout: 5), "Returning to Lunar removes the locked Solar screen")
        if let balance {
            app.scrollToTop()
            let currentBank = app.photonBalance()
            XCTAssertTrue(currentBank.exists && currentBank.isHittable, "The original visible balance remains available")
            if currentBank.exists && currentBank.isHittable {
                XCTAssertEqual(currentBank.label, balance, "Difficulty menu navigation does not spend Photons")
            }
        }
    }

    @MainActor
    private func launchDailies(solved: Int, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-dailies", "\(solved)", "-test-store", "-reset-test-store"] + extra
        app.launch()
        if extra.contains("-flight-at") {
            // A pinned flight owns the screen instead of the underlying tab.
            app.waitForPlayable(app.descendants(matching: .any)["space-flight"])
        } else if !extra.contains("-replay-clear") {
            app.waitForGameLanding()
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'daily-level'")).firstMatch
                .waitForExistence(timeout: 10))
        }
        // The unpinned replay is asserted at its true landing by its caller;
        // the frozen modal has no need to expose underlying controls.
        return app
    }

    /// Lines of at most five, each centred on the screen, with no puzzle alone on the last.
    @MainActor
    private func assertCentredLines(_ app: XCUIApplication, _ prefix: String, count: Int) {
        let frames = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(frames.count, count)
        let middle = app.windows.firstMatch.frame.midX
        let lines = Dictionary(grouping: frames) { Int($0.minY.rounded()) }.values
        for line in lines {
            XCTAssertTrue((2...5).contains(line.count), "\(line.count) on a line")
            let centres = line.map(\.midX).sorted()
            XCTAssertEqual((centres[0] + centres[centres.count - 1]) / 2, middle, accuracy: 1, "a line is centred")
        }
    }

    /// Five planets, clockwise from the top: mirrored left and right, none overlapping.
    @MainActor
    private func assertBalanced(_ app: XCUIApplication, _ ids: [String], onOneScreen: Bool = true) {
        XCTAssertTrue(app.buttons[ids[0]].waitForExistence(timeout: 5))
        let frames = ids.map { app.buttons[$0].frame }
        let middle = app.windows.firstMatch.frame.midX
        XCTAssertEqual(frames[0].midX, middle, accuracy: 1, "the first sits in the middle")
        for (right, left) in [(1, 4), (2, 3)] {
            XCTAssertEqual(frames[right].midX - middle, middle - frames[left].midX, accuracy: 1, "\(ids[right]) mirrors \(ids[left])")
            XCTAssertEqual(frames[right].minY, frames[left].minY, accuracy: 1, "\(ids[right]) is level with \(ids[left])")
        }
        for a in frames.indices {
            for b in frames.indices where b > a {
                XCTAssertFalse(frames[a].intersects(frames[b]), "\(ids[a]) and \(ids[b]) overlap")
            }
            if onOneScreen { app.assertOnScreen(app.buttons[ids[a]], ids[a]) }
        }
    }

    /// The sky fills the screen, its counters fly to rewards, and dragging looks around.
    @MainActor
    func testTheSkyFillsTheScreen() throws {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-sky", "45"]
        app.launch()
        let canvas = app.openSky()
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(canvas.frame.width, window.width, accuracy: 1, "the sky is as wide as the screen")
        XCTAssertEqual(canvas.frame.height, window.height, accuracy: 1, "the sky is as tall as the screen")
        let caption = app.descendants(matching: .any)["sky-caption"]
        settle()
        XCTAssertEqual(app.buttons["sky-visit-starburst"].label, "1 Superbubble")
        attachScreenshot(app, "14-sky")
        for (reward, word) in [("constellation", "Constellation"), ("tierReward", "Nebula"), ("fullClear", "Supernova"),
                               ("galaxy", "Galaxy"), ("starburst", "Superbubble")] {
            app.buttons["sky-visit-\(reward)"].tap()
            settle()
            XCTAssertTrue(caption.label.contains(word), "the caption names the \(reward): \(caption.label)")
            attachScreenshot(app, "15-sky-\(reward)")
        }
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
        canvas.pinch(withScale: 0.4, velocity: -1)
        settle()
        attachScreenshot(app, "16-sky-stepped-back")
        app.buttons["sky-close"].tap()

        // Three across and two down, and each tile opens the sky on its own reward.
        let rows = [["star", "tierReward", "fullClear"], ["constellation", "galaxy", "starburst"]]
        XCTAssertTrue(app.buttons["streak-galaxy"].waitForExistence(timeout: 5), "back to the streak page")
        attachScreenshot(app, "18-streak-grid")
        for row in rows {
            let frames = row.map { app.buttons["streak-\($0)"].frame }
            for (left, right) in zip(frames, frames.dropFirst()) {
                XCTAssertEqual(left.minY, right.minY, accuracy: 1, "\(row) share a row")
                XCTAssertLessThanOrEqual(left.maxX, right.minX)
            }
        }
        XCTAssertLessThan(app.buttons["streak-star"].frame.maxY, app.buttons["streak-constellation"].frame.minY)
        app.buttons["streak-galaxy"].tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertTrue(caption.label.contains("Galaxy"), "opens on the reward tapped: \(caption.label)")
        settle()
        attachScreenshot(app, "19-sky-opened-on-galaxy")

        // Looking straight up and on over the top: the sky carries on in every direction.
        app.buttons["sky-visit-star"].tap()
        settle()
        canvas.pinch(withScale: 0.4, velocity: -1)
        for turn in 1...4 {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65)))
            settle()
            attachScreenshot(app, "20-sky-over-the-top-\(turn)")
        }
    }

    /// A sky with nothing in it yet shows where the first star goes, and its counters say how.
    @MainActor
    func testAnEmptySkyShowsWhereTheFirstStarGoes() throws {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-sample-sky", "0"]
        app.launch()
        app.openSky()
        let caption = app.descendants(matching: .any)["sky-caption"]
        XCTAssertTrue(caption.label.contains("first star"), caption.label)
        settle()
        XCTAssertEqual(app.buttons["sky-visit-starburst"].label, "0 Superbubbles")
        attachScreenshot(app, "17-sky-empty")
        app.buttons["sky-visit-fullClear"].tap()
        XCTAssertTrue(caption.label.contains("25 daily challenges"), caption.label)
    }

    /// A week that ends in promotion flies from the old league's body to the new one when League
    /// opens: pictures along the way, then a flight that waits on its arrival until tapped.
    @MainActor
    func testAPromotionFliesToTheNextLeague() throws {
        // Use the already isolated sample save. The ordinary weekly-practice
        // save intentionally does not play simulated legacy promotion flights.
        continueAfterFailure = true
        for (name, at) in [("takeoff", "0.24"), ("passing", "0.45"), ("arriving", "0.72")] {
            let app = launchLeague(["-sample-dailies", "0", "-replay-promotion", "moon", "-flight-at", at])
            XCTAssertTrue(app.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 8), name)
            attachScreenshot(app, "40-promotion-\(name)")
        }
        for (name, league) in [("repeat-waiting", "moon"), ("grand-waiting", "quasar")] {
            let app = launchLeague(["-sample-dailies", "0", "-replay-promotion", league, "-repeat-flights", "-flight-at", "0.74"])
            XCTAssertTrue(app.descendants(matching: .any)["space-flight"].waitForExistence(timeout: 8), name)
            attachScreenshot(app, "42-promotion-\(name)")
        }
        let app = launchLeague(["-sample-dailies", "0", "-replay-promotion", "quasar"])
        let flight = app.descendants(matching: .any)["space-flight"]
        XCTAssertTrue(flight.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: FlightPathTiming.journey + 1)
        XCTAssertTrue(flight.exists, "the arrival stays on screen until tapped")
        app.waitForPlayable(flight)
        flight.tap()
        XCTAssertTrue(flight.waitForNonExistence(timeout: 10), "a tap lands it")
        settle()
        attachScreenshot(app, "41-promotion-landed")
    }

    @MainActor
    func testReplayDoesNotDropPendingPromotion() {
        let app = launchLeague(["-sample-dailies", "0", "-sample-promotion", "-replay-promotion", "moon", "-flight-at", "0.3"])
        let all = app.descendants(matching: .any)
        let replay = all.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@",
                                               "space-flight", "Promoted to Planet")).firstMatch
        let actual = all.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@",
                                               "space-flight", "Promoted to Comet")).firstMatch
        XCTAssertTrue(replay.waitForExistence(timeout: 8))
        // One tap skips to the arrival, the next lands it.
        app.waitForPlayable(replay)
        replay.tap()
        app.waitForPlayable(replay)
        replay.tap()
        XCTAssertTrue(actual.waitForExistence(timeout: 8), "the pending real promotion follows the replay")
        app.waitForPlayable(actual)
        actual.tap()
        app.waitForPlayable(actual)
        actual.tap()
        XCTAssertTrue(actual.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Up to Comet!"].exists)
    }

    /// The actual player save (not the separate Dev/sample save) takes the weekly practice path.
    @MainActor
    func testOrdinaryLeagueShowsWeeklyPracticeNotLegacySimulation() {
        let app = launchLeague(["-isolated-ui-test-profile", UUID().uuidString])
        let first = app.buttons["league-slot-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        let notice = app.descendants(matching: .any)["league-practice-notice"]
        app.assertOnScreen(notice, "Practice is disclosed")
        XCTAssertTrue(notice.label.contains("no live rank or rewards"))
        for index in 1...5 {
            XCTAssertTrue(app.buttons["league-slot-\(index)"].exists)
        }
        XCTAssertFalse(app.buttons["league-play"].exists)
        XCTAssertFalse(app.staticTexts["Simulation · this week"].exists)
        first.tap()
        let pips = app.descendants(matching:.any)["league-slot-remaining-1"]
        app.assertReachable(pips, "Actual weekly attempt bank")
        XCTAssertTrue(pips.label.contains("5") || pips.label.contains("4"))
    }

    /// A league with a week under way: the player's place, the zones and the table.
    @MainActor
    func testLeagueShowsWhereThePlayerStands() {
        let app = launchLeague(["-sample-dailies", "0", "-sample-league", "planet", "-sample-league-played"])
        let current = app.descendants(matching: .any)["league-current"]
        XCTAssertTrue(current.waitForExistence(timeout: 10))
        let notice = app.descendants(matching: .any)["league-practice-notice"]
        app.assertOnScreen(notice, "practice is disclosed before play")
        XCTAssertTrue(notice.label.contains("Simulated opponents"))
        XCTAssertTrue(current.label.contains("Planet"))
        // The place shows once the week's rivals are built.
        let placed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "of 100 simulated"), object: current)
        XCTAssertEqual(XCTWaiter.wait(for: [placed], timeout: 30), .completed, "the player's place this week")
        attachScreenshot(app, "12-league-standing")
        app.swipeUp()
        let simulation = app.staticTexts["Simulation · this week"]
        app.assertReachable(simulation, "standings are explicitly local simulation")
        XCTAssertTrue(simulation.isHittable)
        attachScreenshot(app, "12-league-table")
    }

    @MainActor
    func testCosmicLeagueIsFreeAndLimitedToOneTry() {
        let app = launchLeague(["-sample-dailies", "0", "-sample-league", "singularity"])
        let current = app.descendants(matching: .any)["league-current"]
        XCTAssertTrue(current.waitForExistence(timeout: 10))
        XCTAssertTrue(current.label.contains("Singularity"))
        XCTAssertTrue(current.label.contains("Cosmic"))
        XCTAssertTrue(current.label.contains("1 try a day"))
        app.assertReachable(app.buttons["league-play"], "Cosmic league play is free")
        app.buttons["league-play"].tap()
        let gameLabels = app.descendants(matching: .any).matching(identifier: "league-game-label")
        XCTAssertTrue(gameLabels.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(gameLabels.count, 1, "League context has one accessible label")
        guard gameLabels.count == 1 else { return }
        XCTAssertTrue(gameLabels.element.label.contains("practice"))
        XCTAssertTrue(app.buttons["rules-got-it"].waitForExistence(timeout: 10), "fresh Cosmic try presents its rules")
        app.dismissFirstRules()
        XCTAssertFalse(app.buttons["game-tool-hint"].exists)
        XCTAssertFalse(app.buttons["game-tool-check"].exists)
        let start = app.buttons["league-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isHittable, "Start is reachable after closing the rules")
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
    }

    /// Opens the actual League tab through the same visible button used by players.
    @MainActor
    private func launchLeague(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += extra
        app.launch()
        app.waitForGameLanding()
        app.openTab("League", promotionMayCoverTab: extra.contains("-replay-promotion"))
        return app
    }

    /// Lets a flight through the sky finish.
    private func settle() { Thread.sleep(forTimeInterval: 2.5) }
}

/// A journey's length (`FlightPath.journeyDuration`); UI tests can't import the engine.
private enum FlightPathTiming {
    static let journey = 4.4
}
