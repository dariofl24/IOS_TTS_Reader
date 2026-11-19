import XCTest
import UIKit

final class ReaderUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor func testEditorClearAndVoiceComparison() throws {
        let app = XCUIApplication()
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("# A native story\n\nHello from the iPhone.")
        XCTAssertTrue(app.staticTexts["passageStats"].label.contains("passage"))
        app.buttons["dismissKeyboard"].tap()
        app.buttons["compareVoices"].tap()
        XCTAssertTrue(app.textViews["previewSample"].waitForExistence(timeout: 3))
        app.buttons["closeComparison"].tap()
        app.buttons["clearText"].tap()
        XCTAssertEqual(editor.value as? String, "")
    }

    @MainActor func testEnglishAndSpanishStreamingWithPauseAndResume() {
        let app = XCUIApplication()
        app.launch()
        let ready = app.staticTexts["modelStatus"]
        let readyCheck = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label IN %@", ["On-device speech ready", "Speech unavailable"]), object: ready)
        XCTAssertEqual(XCTWaiter.wait(for: [readyCheck], timeout: 180), .completed)
        XCTAssertEqual(ready.label, "On-device speech ready", app.staticTexts["modelError"].exists ? app.staticTexts["modelError"].label : "Model not ready")
        guard ready.label == "On-device speech ready" else { return }
        let editor = app.textViews["storyEditor"]
        editor.tap()
        editor.typeText("The night train left the station. Through the window, the city lights slowly faded into the dark. She opened her book and began to read.")
        app.buttons["dismissKeyboard"].tap()
        let play = app.buttons["playPause"]
        play.tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Pause"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 30), .completed)
        play.tap()
        XCTAssertTrue(play.label.contains("Resume"))
        play.tap()
        let status = app.staticTexts["playbackStatus"]
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 120), .completed)
        app.buttons["languagePicker"].tap()
        app.buttons["Español"].tap()
        app.buttons["clearText"].tap()
        editor.tap()
        editor.typeText("Hola. Esta historia se lee en el dispositivo, sin internet.")
        app.buttons["dismissKeyboard"].tap()
        play.tap()
        let spanishFinished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [spanishFinished], timeout: 120), .completed)
    }

    @MainActor func testReadingCollapsesVoiceAndEnlargesTextUntilStopped() {
        let app = XCUIApplication()
        app.launch()
        let ready = app.staticTexts["modelStatus"]
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label IN %@", ["On-device speech ready", "Speech unavailable"]), object: ready)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 180), .completed)
        XCTAssertEqual(ready.label, "On-device speech ready")
        let editor = app.textViews["storyEditor"]
        editor.tap()
        editor.typeText("The night train left the station. Through the window, the lights of the city slowly faded into the dark. She opened her book and listened to the sound of the rain.")
        app.buttons["dismissKeyboard"].tap()
        let originalHeight = editor.frame.height
        let originalWidth = editor.frame.width
        let play = app.buttons["playPause"]
        play.tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Pause"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 30), .completed)
        XCTAssertFalse(app.buttons["languagePicker"].exists)
        XCTAssertFalse(app.buttons["voicePicker"].exists)
        XCTAssertFalse(app.buttons["previewVoice"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["voiceSummary"].exists)
        XCTAssertGreaterThan(editor.frame.height * editor.frame.width, originalHeight * originalWidth * 1.1)
        if screenBounds().width < 600 { XCTAssertGreaterThan(editor.frame.height, originalHeight + 40) }
        play.tap()
        XCTAssertTrue(play.label.contains("Resume"))
        XCTAssertTrue(app.descendants(matching: .any)["voiceSummary"].exists)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Expanded reading text"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["stopPlayback"].tap()
        XCTAssertTrue(app.buttons["languagePicker"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["previewVoice"].exists)
        XCTAssertEqual(editor.frame.height, originalHeight, accuracy: 2)
        app.buttons["previewVoice"].tap()
        XCTAssertTrue(app.buttons["languagePicker"].exists, "Voice previews keep their selection controls available")
        XCTAssertFalse(app.descendants(matching: .any)["voiceSummary"].exists)
        app.buttons["stopPlayback"].tap()
    }

    @MainActor private func screenBounds() -> CGRect {
        let image = XCUIScreen.main.screenshot().image
        let scale = UIScreen.main.scale
        return CGRect(x: 0, y: 0, width: CGFloat(image.cgImage!.width) / scale, height: CGFloat(image.cgImage!.height) / scale)
    }

    @MainActor func testLandscapeReaderDoesNotOverlapPlayer() {
        let app = XCUIApplication()
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let player = app.buttons["playPause"]
        XCTAssertTrue(screenBounds().contains(player.frame), "Player must remain entirely onscreen: \(player.frame), screen: \(screenBounds())")
        XCTAssertGreaterThanOrEqual(app.staticTexts["modelStatus"].frame.minY, app.navigationBars.firstMatch.frame.maxY)
        XCTAssertTrue(app.buttons["compareVoices"].isHittable)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Landscape reader"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testAccessibilityTextSizeKeepsReaderAndControlsVisible() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(editor.frame.height, 60)
        XCTAssertTrue(screenBounds().contains(app.buttons["playPause"].frame), "Player must remain entirely onscreen: \(app.buttons["playPause"].frame), screen: \(screenBounds())")
        XCTAssertGreaterThanOrEqual(app.staticTexts["modelStatus"].frame.minY, app.navigationBars.firstMatch.frame.maxY)
        if !app.buttons["compareVoices"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["compareVoices"].isHittable)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Accessibility reader"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testMissingModelHasRetryAndDoesNotDisableEditing() {
        let app = XCUIApplication()
        app.launchArguments = ["-forceMissingModels"]
        app.launch()
        XCTAssertTrue(app.buttons["retryModels"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textViews["storyEditor"].isEnabled)
        XCTAssertFalse(app.buttons["playPause"].isEnabled)
    }
}
