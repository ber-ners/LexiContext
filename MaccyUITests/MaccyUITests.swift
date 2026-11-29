import XCTest

@MainActor
final class MaccyUITests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    try await super.setUp()
    continueAfterFailure = false
    app.launchArguments = ["enable-testing"]
    app.launch()
  }

  override func tearDown() async throws {
    app.terminate()
    try await super.tearDown()
  }

  func testOpenLearningWindowFromMenuBar() {
    openMenuBarPopover()
    openLearningWindow()
    XCTAssertTrue(app.windows.firstMatch.buttons["词汇库"].waitForExistence(timeout: 5))
  }

  func testPauseAndResumeCaptureFromMenuBar() {
    openMenuBarPopover()
    let toggle = app.descendants(matching: .any)["capture-pause-switch"].firstMatch
    XCTAssertTrue(toggle.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["捕获中"].exists)

    toggle.click()
    XCTAssertTrue(app.staticTexts["已暂停"].waitForExistence(timeout: 5))

    toggle.click()
    XCTAssertTrue(app.staticTexts["捕获中"].waitForExistence(timeout: 5))
  }

  func testQuickAddWordAppearsInVocabularyLibrary() {
    openMenuBarPopover()
    let word = "resilience"
    let field = app.textFields["quick-add-word-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.click()
    field.typeText(word)

    let addButton = app.buttons["quick-add-word-button"]
    XCTAssertTrue(addButton.waitForExistence(timeout: 5))
    addButton.click()

    let recentWord = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word)).firstMatch
    XCTAssertTrue(recentWord.waitForExistence(timeout: 5))
    recentWord.click()
    XCTAssertTrue(app.windows.firstMatch.staticTexts[word].firstMatch.waitForExistence(timeout: 5))
  }

  private func openMenuBarPopover(file: StaticString = #filePath, line: UInt = #line) {
    let statusItem = app.statusItems.firstMatch
    XCTAssertTrue(statusItem.waitForExistence(timeout: 5), file: file, line: line)
    statusItem.click()
    XCTAssertTrue(app.buttons["open-learning-window"].waitForExistence(timeout: 5), file: file, line: line)
  }

  private func openLearningWindow(file: StaticString = #filePath, line: UInt = #line) {
    app.buttons["open-learning-window"].click()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5), file: file, line: line)
  }
}
