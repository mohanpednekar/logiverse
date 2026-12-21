import XCTest

/// Every puzzle type, in the app's order, by the raw values used in accessibility identifiers.
let allKinds = ["sudoku", "futoshiki", "takuzu", "nonogram", "latinSquare",
                "magicSquare", "maze", "pegSolitaire", "shapeFit", "sowing"]

extension XCUIApplication {
    @MainActor
    func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "tab \(name)", file: file, line: line)
        tab.tap()
    }

    /// Opens a pack's sheet the way a player does: the Worlds tab, the region chip, the pack.
    @MainActor
    func openPack(_ id: String, region: String, file: StaticString = #filePath, line: UInt = #line) {
        openTab("Worlds", file: file, line: line)
        let chip = buttons["region-\(region)"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "region \(region)", file: file, line: line)
        // The chip row scrolls sideways on narrow phones.
        for _ in 0..<6 where !chip.isHittable {
            let chips = buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "region-")).allElementsBoundByIndex
            chips.first(where: \.isHittable)?.swipeLeft()
        }
        chip.tap()
        let pack = buttons["pack-\(id)"]
        XCTAssertTrue(pack.waitForExistence(timeout: 10), "pack \(id)", file: file, line: line)
        XCTAssertTrue(pack.isHittable, "pack \(id) is on screen without scrolling", file: file, line: line)
        pack.tap()
    }

    /// Asserts an element is fully on screen: visible, and not under the tab bar.
    @MainActor
    func assertOnScreen(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(what) exists", file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(what) is on screen", file: file, line: line)
        let tabBar = tabBars.firstMatch
        if tabBar.exists {
            XCTAssertLessThanOrEqual(element.frame.maxY, tabBar.frame.minY + 1,
                                     "\(what) sits above the tab bar (\(element.frame) vs \(tabBar.frame))", file: file, line: line)
        }
    }
}

extension XCTestCase {
    @MainActor
    func attachScreenshot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
