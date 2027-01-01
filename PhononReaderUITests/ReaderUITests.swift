import XCTest
import UIKit

final class ReaderUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func menu(_ action: String, in app: XCUIApplication) {
        app.buttons["readerMenu"].tap()
        app.buttons[action].tap()
    }

    @MainActor func testPasteWithoutOpeningKeyboard() {
        let app = XCUIApplication()
        app.launchArguments = ["-testLibrary", UUID().uuidString, "-forceMissingModels"]
        let story = "Hola 🌎.\nSecond line."
        UIPasteboard.general.string = story
        app.launch()
        let paste = app.buttons["pasteText"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        let editor = app.textViews["storyEditor"]
        for expected in [story, story + story] {
            XCTAssertTrue(paste.isEnabled, app.debugDescription)
            paste.tap()
            expectation(for: NSPredicate(format: "value == %@", expected), evaluatedWith: editor)
            waitForExpectations(timeout: 5)
        }
    }

    @MainActor func testLibraryCopyAndDelete() {
        let app = XCUIApplication()
        app.launchArguments = ["-testLibrary", UUID().uuidString, "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        editor.tap()
        editor.typeText("Original")
        app.buttons["dismissKeyboard"].tap()
        menu("Clear Text", in: app)
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.textFields["saveTitle"].waitForExistence(timeout: 3))
        app.textFields["saveTitle"].tap()
        app.textFields["saveTitle"].typeText("Book")
        XCTAssertTrue(app.buttons["confirmSave"].isEnabled)
        app.buttons["confirmSave"].tap()
        XCTAssertTrue(app.textFields["saveTitle"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(editor.value as? String, "", app.debugDescription)
        menu("Library", in: app)
        app.buttons["Book"].tap()
        XCTAssertEqual(editor.value as? String, "Original")
        menu("Save As…", in: app)
        app.buttons["confirmSave"].tap()
        menu("Library", in: app)
        app.buttons["Actions for Book copy"].tap()
        app.buttons["Delete"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertFalse(app.buttons["Book copy"].exists)
        XCTAssertTrue(app.buttons["Book"].exists)
    }

    @MainActor func testLibraryFolders() {
        let app = XCUIApplication()
        app.launchArguments = ["-testLibrary", UUID().uuidString, "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        editor.tap()
        editor.typeText("Original")
        app.buttons["dismissKeyboard"].tap()
        menu("Save", in: app)
        app.textFields["saveTitle"].tap()
        app.textFields["saveTitle"].typeText("Book")
        app.buttons["New Folder"].tap()
        app.alerts.textFields.firstMatch.typeText("Fiction")
        app.alerts.buttons["Create"].tap()
        app.buttons["confirmSave"].tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 3))
        app.terminate()
        app.launch()
        menu("Library", in: app)
        XCTAssertFalse(app.buttons["Book"].exists)
        app.buttons["Folder actions for Fiction"].tap()
        app.buttons["Rename"].tap()
        app.alerts.textFields.firstMatch.typeText("s")
        app.alerts.buttons["Rename"].tap()
        XCTAssertTrue(app.buttons["Folder actions for Fictions"].waitForExistence(timeout: 3))
        app.staticTexts["Fictions"].firstMatch.tap()
        app.buttons["Actions for Book"].tap()
        app.buttons["Move to Folder"].tap()
        app.buttons["Unfiled"].tap()
        XCTAssertTrue(app.buttons["Book"].waitForNonExistence(timeout: 3))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Actions for Book"].tap()
        app.buttons["Move to Folder"].tap()
        app.buttons["Fictions"].tap()
        app.buttons["Folder actions for Fictions"].tap()
        app.buttons["Delete"].tap()
        app.alerts.buttons["Delete"].tap()
        app.buttons["Book"].tap()
        XCTAssertEqual(editor.value as? String, "Original")
    }

    @MainActor func testLibraryDuringOptimization() {
        let app = XCUIApplication()
        app.launchArguments = ["-testLibrary", UUID().uuidString, "-testOptimizer", "-slowTestOptimizer", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        editor.tap()
        editor.typeText("Story 2.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        menu("Save", in: app)
        app.textFields["saveTitle"].tap()
        app.textFields["saveTitle"].typeText("Story")
        app.buttons["confirmSave"].tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["cancelOptimization"].exists)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 20))
        app.terminate()
        app.launch()
        menu("Library", in: app)
        app.buttons["Story"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, "Optimized story two.")
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Story 2.")
        editor.tap()
        editor.typeText("More")
        app.buttons["dismissKeyboard"].tap()
        let edited = editor.value as? String
        menu("Save", in: app)
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 3))
        app.terminate()
        app.launch()
        menu("Library", in: app)
        app.buttons["Story"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, edited)
    }

    @MainActor func testOptimizationWithKeyboardOpenKeepsReaderResponsive() {
        executionTimeAllowance = 30
        let app = XCUIApplication()
        app.launchArguments = ["-testOptimizer", "-resetReaderDraft", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap(); editor.typeText("Keep this story 2.")
        XCTAssertTrue(app.buttons["dismissKeyboard"].exists)
        // Deliberately keep the keyboard active when optimization disables editing.
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "Optimized story two.")
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Keep this story 2.")
        editor.tap(); editor.typeText(" Still editable.")
        XCTAssertTrue((editor.value as? String ?? "").contains("Still editable."))
    }

    @MainActor func testAutomaticOptimizationCompletesWithActualBackend() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetReaderDraft", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap(); editor.typeText("Mr. Smith met Dr. Jones.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 120))
        XCTAssertFalse(app.alerts["Optimization Failed"].exists)
        XCTAssertFalse((editor.value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Mr. Smith met Dr. Jones.")
    }

    @MainActor func testMalformedAppleResponseFallsBackToLocalRules() {
        let app = XCUIApplication()
        app.launchArguments = ["-testOptimizerInvalidResponse", "-resetReaderDraft", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap(); editor.typeText("Mr. Smith met Dr. Jones.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.alerts["Optimization Failed"].exists)
        XCTAssertEqual(editor.value as? String, "Mister Smith met Doctor Jones.\n")
        menu("View Report", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Apple Intelligence could not complete")).firstMatch.waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Mr. Smith met Dr. Jones.")
    }

    @MainActor func testUnavailableAppleIntelligenceUsesLocalScriptAndRestoresOriginal() {
        let app = XCUIApplication()
        app.launchArguments = ["-testLocalOptimizer", "-resetReaderDraft", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap(); editor.typeText("At 3:45 p.m. on March 5, 1994.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "At three forty-five P M on March fifth, nineteen ninety-four.\n")
        XCTAssertFalse(app.buttons["shareOptimization"].exists)
        XCTAssertFalse(app.buttons["Use ChatGPT or Claude"].exists)
        XCTAssertFalse(app.buttons["continueHandoff"].exists)
        XCTAssertFalse(app.buttons["pasteOptimizedResult"].exists)
        menu("View Report", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "No language model was used")).firstMatch.waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "At 3:45 p.m. on March 5, 1994.")
        menu("Clear Text", in: app)
        app.buttons["Discard"].tap()
        app.buttons["voiceSummary"].tap()
        app.buttons["languagePicker"].tap()
        app.buttons["Español"].tap()
        app.buttons["Done"].tap()
        editor.tap(); editor.typeText("Un 14% y 1.200 casos.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "Un catorce por ciento y mil doscientos casos.\n")
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Un 14% y 1.200 casos.")
    }

    @MainActor func testOptimizationAppliesReportAndRestoresOriginal() {
        let app = XCUIApplication()
        app.launchArguments = ["-testOptimizer", "-resetReaderDraft"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Original story 2.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "Optimized story two.")
        waitForSpeech(in: app)
        app.buttons["playPause"].tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"), object: app.staticTexts["playbackStatus"])
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 60), .completed)
        XCTAssertEqual(editor.value as? String, "Optimized story two.")
        menu("View Report", in: app)
        XCTAssertTrue(app.staticTexts["Two was expanded. No flags."].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        menu("Restore Original", in: app)
        XCTAssertEqual(editor.value as? String, "Original story 2.")
    }

    @MainActor func testOptimizationCancellationKeepsOriginal() {
        let app = XCUIApplication()
        app.launchArguments = ["-testOptimizer", "-slowTestOptimizer", "-resetReaderDraft", "-forceMissingModels"]
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap(); editor.typeText("Keep 2.")
        app.buttons["dismissKeyboard"].tap()
        menu("Optimize TTS", in: app)
        XCTAssertTrue(app.buttons["cancelOptimization"].waitForExistence(timeout: 3))
        app.buttons["cancelOptimization"].tap()
        XCTAssertEqual(editor.value as? String, "Keep 2.")
        app.buttons["readerMenu"].tap()
        XCTAssertFalse(app.buttons["Restore Original"].exists)
        XCTAssertTrue(app.buttons["Open File"].isEnabled)
    }

    @MainActor func testEditorClearAndVoiceComparison() throws {
        let app = XCUIApplication()
        app.launch()
        let editor = app.textViews["storyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("# A native story\n\nHello from the iPhone.")
        XCTAssertTrue(app.staticTexts["passageStats"].label.contains("passage"))
        app.buttons["dismissKeyboard"].tap()
        menu("Compare Voices", in: app)
        XCTAssertTrue(app.textViews["previewSample"].waitForExistence(timeout: 3))
        app.buttons["closeComparison"].tap()
        menu("Clear Text", in: app)
        app.buttons["Discard"].tap()
        XCTAssertEqual(editor.value as? String, "")
    }

    @MainActor func testEnglishAndSpanishStreamingWithPauseAndResume() {
        let app = XCUIApplication()
        app.launch()
        waitForSpeech(in: app)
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
        app.buttons["voiceSummary"].tap()
        app.buttons["languagePicker"].tap()
        app.buttons["Español"].tap()
        app.buttons["Done"].tap()
        menu("Clear Text", in: app)
        app.buttons["Discard"].tap()
        editor.tap()
        editor.typeText("Hola. Esta historia se lee en el dispositivo, sin internet.")
        app.buttons["dismissKeyboard"].tap()
        play.tap()
        let spanishFinished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Finished"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [spanishFinished], timeout: 120), .completed)
    }

    @MainActor func testLanguageAndGenderFilterVoicesIndependently() {
        let app = XCUIApplication()
        app.launch()
        waitForSpeech(in: app)
        app.buttons["voiceSummary"].tap()

        let language = app.buttons["languagePicker"]
        let gender = app.switches["genderSwitch"]
        let voice = app.buttons["voicePicker"]
        XCTAssertTrue(language.waitForExistence(timeout: 3))
        XCTAssertTrue(gender.exists)
        // SwiftUI exposes the form row as the switch. Tap its trailing control.
        let genderControl = gender.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        voice.tap()
        XCTAssertFalse(app.buttons["Easton"].exists)
        app.buttons["Zoey"].tap()

        genderControl.tap()
        voice.tap()
        XCTAssertFalse(app.buttons["Zoey"].exists)
        app.buttons["Easton"].tap()

        language.tap()
        app.buttons["Español"].tap()
        voice.tap()
        XCTAssertFalse(app.buttons["Noa"].exists)
        XCTAssertFalse(app.buttons["Easton"].exists)
        app.buttons["Marcos"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["voiceSummary"].label.contains("Español · Marcos"))

        app.buttons["voiceSummary"].tap()
        genderControl.tap()
        voice.tap()
        XCTAssertFalse(app.buttons["Marcos"].exists)
        app.buttons["Noa"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["voiceSummary"].label.contains("Español · Noa"))
    }

    @MainActor func testCompactVoiceAndEditorStayVisibleDuringReading() {
        let app = XCUIApplication()
        app.launch()
        waitForSpeech(in: app)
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
        XCTAssertEqual(editor.frame.height, originalHeight, accuracy: 2)
        XCTAssertEqual(editor.frame.width, originalWidth, accuracy: 2)
        XCTAssertGreaterThan(editor.frame.height, screenBounds().height * 0.5)
        play.tap()
        XCTAssertTrue(play.label.contains("Resume"))
        XCTAssertTrue(app.descendants(matching: .any)["voiceSummary"].exists)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Expanded reading text"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["stopPlayback"].tap()
        XCTAssertTrue(app.buttons["voiceSummary"].isHittable)
        XCTAssertEqual(editor.frame.height, originalHeight, accuracy: 2)
        menu("Voice Settings", in: app)
        XCTAssertTrue(app.buttons["languagePicker"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["voicePicker"].exists)
        app.buttons["previewVoice"].tap()
        XCTAssertTrue(app.buttons["languagePicker"].exists)
        app.buttons["Done"].tap()
        app.buttons["stopPlayback"].tap()
    }

    @MainActor private func waitForSpeech(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["voiceSummary"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["modelStatus"].waitForNonExistence(timeout: 180))
        XCTAssertFalse(app.staticTexts["modelError"].exists)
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
        if app.staticTexts["modelStatus"].exists {
            XCTAssertGreaterThanOrEqual(app.staticTexts["modelStatus"].frame.minY, app.navigationBars.firstMatch.frame.maxY)
        }
        XCTAssertTrue(app.buttons["voiceSummary"].isHittable)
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
        if app.staticTexts["modelStatus"].exists {
            XCTAssertGreaterThanOrEqual(app.staticTexts["modelStatus"].frame.minY, app.navigationBars.firstMatch.frame.maxY)
        }
        if !app.buttons["voiceSummary"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["voiceSummary"].isHittable)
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
