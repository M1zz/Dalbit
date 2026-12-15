//
//  QAExploreTests.swift — QA 세션: 화면 계층을 로그로 남겨 요소 찾는 법을 배운다. (QA_EXPLORE=1 일 때만)
//
import XCTest

final class QAExploreTests: XCTestCase {
    func testDumpScreens() throws {
        guard ProcessInfo.processInfo.environment["QA_EXPLORE"] == "1" else { throw XCTSkip("탐색 전용") }
        continueAfterFailure = true
        let app = QA.launch(lang: "ko")
        let moon = app.descendants(matching: .any)["home.moon"]
        XCTAssertTrue(moon.waitForExistence(timeout: 30))
        sleep(3)
        QA.dismissInterruptions(app)
        QA.dump(app, "HOME")
        moon.press(forDuration: 1.5); sleep(2)
        QA.dump(app, "HOME_LONGPRESS")
        QA.dismissInterruptions(app)
        moon.swipeDown()
        _ = app.buttons["library.add"].waitForExistence(timeout: 10)
        sleep(2)
        app.buttons["library.add"].tap(); sleep(3)
        QA.dismissInterruptions(app)
        app.buttons["studio.bg.rain"].tap(); sleep(2)
        QA.dismissInterruptions(app)
        app.buttons["studio.effect.SoftRain"].tap(); sleep(2)
        QA.dump(app, "STUDIO_SELECTED")
        app.navigationBars.buttons["완료"].tap(); sleep(3)
        QA.dismissInterruptions(app)
        QA.dump(app, "SAVE")
    }

    func testDumpSettingsTimerAlarm() throws {
        guard ProcessInfo.processInfo.environment["QA_EXPLORE"] == "1" else { throw XCTSkip("탐색 전용") }
        continueAfterFailure = true
        let app = QA.launch(lang: "ko")
        let moon = app.descendants(matching: .any)["home.moon"]
        XCTAssertTrue(moon.waitForExistence(timeout: 30)); sleep(3)
        QA.dismissInterruptions(app)
        moon.swipeDown()
        _ = app.buttons["library.settings"].waitForExistence(timeout: 10); sleep(2)
        QA.dump(app, "LIBRARY2")
        app.buttons["library.settings"].tap(); sleep(2)
        QA.dismissInterruptions(app)
        QA.dump(app, "SETTINGS")
        app.swipeUp(); sleep(1); QA.dump(app, "SETTINGS2")
        app.swipeUp(); sleep(1); QA.dump(app, "SETTINGS3")
        app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(2)
        app.buttons["library.close"].tap(); sleep(2)
        moon.swipeUp(); sleep(2)
        app.buttons["segment.alarm"].tap(); sleep(2)
        QA.dump(app, "ALARM")
        if app.buttons["alarm.add"].exists { app.buttons["alarm.add"].tap(); sleep(2); QA.dump(app, "ALARM_EDIT") }
    }
}
