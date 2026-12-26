// The main flows on a simulator, with screenshots that CI keeps (artifact Collage-screenshots) to be checked by eye.
// The photo library is filled by CI with drawn pictures (scripts/test-photos.py).
import XCTest

final class FlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func start(_ env: [String: String] = [:]) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["UITEST_RESET"] = "1"
        for (k, v) in env { app.launchEnvironment[k] = v }
        app.launch()
        return app
    }
    @MainActor private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }
    @MainActor private func wait(_ e: XCUIElement, _ what: String, _ app: XCUIApplication, _ time: TimeInterval = 30) {
        if e.waitForExistence(timeout: time) { return }
        shot("failed-" + what)
        let t = XCTAttachment(string: app.debugDescription); t.name = "tree-" + what; t.lifetime = .keepAlways; add(t)
        XCTFail("not found: \(what)")
    }
    @MainActor private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The real Photos picker: several photos, no permission prompt, straight into a collage.
    @MainActor func testPickSeveralFromPhotos() {
        let app = start()
        wait(any(app, "new-collage"), "new-collage", app)
        any(app, "new-collage").tap()
        wait(any(app, "from-photos"), "from-photos", app)
        any(app, "from-photos").tap()
        let grid = app.images.matching(NSPredicate(format: "identifier BEGINSWITH 'PXGGridLayout' OR label BEGINSWITH 'Photo,'"))
        wait(grid.element(boundBy: 2), "picker-photos", app, 60)
        sleep(2) // the sheet settles
        // the picker is another process: its photos are found, but can only be tapped by position
        let middle = CGVector(dx: 0.5, dy: 0.5)
        for i in 0..<3 { grid.element(boundBy: i).coordinate(withNormalizedOffset: middle).tap() }
        sleep(1)
        shot("picker-photos")
        let add = app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'}")).firstMatch
        wait(add, "picker-add", app)
        add.coordinate(withNormalizedOffset: middle).tap()
        wait(any(app, "cell-2"), "three-cells", app, 90)
        XCTAssertFalse(any(app, "cell-2").label.contains("empty"))
        sleep(2)
        shot("picked-from-photos")
    }

    @MainActor func testFilesPickerOpens() {
        let app = start()
        wait(any(app, "new-collage"), "new-collage", app)
        wait(any(app, "brand"), "brand", app)
        shot("home")
        any(app, "new-collage").tap()
        wait(any(app, "from-files"), "from-files", app)
        any(app, "from-files").tap()
        let cancel = app.buttons.matching(NSPredicate(format: "label IN {'Cancel', 'Close'}")).firstMatch
        wait(cancel, "files-picker", app, 60)
        shot("picker-files")
        cancel.tap()
        wait(any(app, "auto-collage"), "home-again", app)
    }

    @MainActor func testEditAndExport() {
        let app = start(["UITEST_SAMPLES": "1"])
        wait(any(app, "cell-0"), "editor", app, 90)
        sleep(2); shot("editor-portrait")
        any(app, "cell-0").tap()
        wait(any(app, "swap"), "photo-actions", app)
        shot("editor-selected")
        any(app, "swap").tap()
        any(app, "cell-1").tap()
        XCTAssertTrue(any(app, "undo").isEnabled)
        // move the selected photo, then drag another one onto it
        any(app, "cell-1").swipeLeft()
        let from = any(app, "cell-0").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: any(app, "cell-1").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        for p in ["frame", "border", "look", "size"] {
            any(app, "panel-" + p).tap()
            sleep(1); shot("panel-" + p)
        }
        any(app, "panel-look").tap()
        app.buttons["All the same"].firstMatch.tap()
        app.buttons["Warm"].firstMatch.tap()
        sleep(2); shot("look-warm")
        any(app, "panel-frame").tap()
        any(app, "best-fit").tap()
        sleep(1)
        any(app, "random-frame").tap()
        let made = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'frame-random-'")).firstMatch
        wait(made, "random-frame-in-list", app)
        XCTAssertTrue(any(app, "cell-2").exists)
        sleep(1); shot("random-frame")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3); shot("editor-landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        any(app, "export").tap()
        wait(any(app, "export-preview"), "export-preview", app, 60)
        shot("export")
        let save = any(app, "save-photos")
        if !save.isHittable { app.swipeUp() }
        save.tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 15) { alert.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow' OR label == 'OK'")).firstMatch.tap() }
        wait(app.staticTexts["Saved to Photos."], "saved", app)
        shot("saved")
    }

    @MainActor func testLargerCollage() {
        let app = start(["UITEST_SAMPLES": "1"])
        wait(any(app, "cell-0"), "editor", app, 90)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        wait(any(app, "larger-collage"), "home", app)
        sleep(1); shot("home")
        any(app, "larger-collage").tap()
        wait(app.buttons["Collage 1"].firstMatch, "saved-collage", app)
        app.buttons["Collage 1"].firstMatch.tap()
        shot("compose")
        any(app, "create-larger").tap()
        wait(any(app, "cell-0-0"), "nested-cell", app)
        any(app, "cell-0-0").tap()
        any(app, "panel-frame").tap()
        app.buttons["Selected collage"].firstMatch.tap()
        any(app, "best-fit").tap()
        sleep(2); shot("larger-collage")
        XCTAssertTrue(any(app, "cell-3-2").exists)
    }

    /// Reads the whole library of the simulator, with the real permission prompt.
    @MainActor func testWholeGallery() {
        let app = start()
        wait(any(app, "whole-gallery"), "whole-gallery", app)
        any(app, "whole-gallery").tap()
        wait(any(app, "scan-start"), "scan-start", app)
        shot("gallery-start")
        any(app, "scan-start").tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 15) { alert.buttons.matching(NSPredicate(format: "label CONTAINS 'Full Access'")).firstMatch.tap() }
        let end = Date().addingTimeInterval(240)
        while !any(app, "gallery-save").exists, Date() < end {
            if any(app, "scan-denied").exists { shot("failed-denied"); XCTFail("the app was refused access to the photos"); return }
            sleep(1)
        }
        wait(any(app, "gallery-save"), "gallery-results", app, 1)
        sleep(4); shot("gallery-results")
        XCTAssertTrue(any(app, "gallery-save").isEnabled, any(app, "gallery-summary").label)
        let dice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'random-' AND enabled == true")).firstMatch
        wait(dice, "gallery-random", app, 60)
        dice.tap()
        sleep(3); shot("gallery-random")
        any(app, "gallery-save").tap()
        wait(app.staticTexts["Your collages"], "home-after-gallery", app, 60)
        sleep(2); shot("home-after-gallery")
    }

    @MainActor func testAutoCollage() {
        let app = start(["UITEST_AUTO": "12"])
        wait(any(app, "auto-collage"), "home", app)
        any(app, "auto-collage").tap()
        wait(any(app, "make"), "review", app, 120)
        sleep(3); shot("auto-review")
        any(app, "sorting").tap()
        wait(app.buttons["Sort again"], "sort-settings", app)
        shot("auto-settings")
        app.buttons["Cancel"].firstMatch.tap()
        any(app, "make").tap()
        wait(any(app, "result-0"), "results", app, 90)
        sleep(3); shot("auto-results")
        if any(app, "next-0").isEnabled { any(app, "next-0").tap(); sleep(2); shot("auto-next-choice") }
        any(app, "random-0").tap()
        wait(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "Choice ([0-9]+) of \\1")).firstMatch, "random-choice", app, 60)
        sleep(3); shot("auto-random")
        any(app, "save-all").tap()
        wait(app.staticTexts["Your collages"], "home-after-auto", app)
        sleep(3); shot("home-after-auto")
    }
}
