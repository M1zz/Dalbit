//
//  QANewFeaturesTests.swift — QA 세션: 2026.51.1 릴리즈노트가 약속한 것(잠잘 시간 알림 · 친구에게 소개 ·
//  내 데이터는 어디에 · 업데이트 소식)을 설정에서 끝까지 따라간다(한국어 고정).
//
import XCTest

final class QANewFeaturesTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = QA.launch(lang: "ko")
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40), "홈의 달이 떠야 한다")
        sleep(2)
        QA.dismissInterruptions(app)
    }

    override func tearDownWithError() throws {
        if let run = testRun, run.failureCount > 0 {
            QA.shot(self, "실패-\(name)")
            QA.dump(app, "FAIL \(name)")
        }
    }

    private func openSettings() {
        XCTAssertTrue(QA.backToLibrary(app), "보관함")
        app.buttons["library.settings"].tap()
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 10), "설정 화면")
    }

    /// 설정에서 이름으로 시작하는 행을 화면 안으로 굴려 온다.
    private func row(_ label: String) -> XCUIElement {
        let e = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        for _ in 0..<5 where !(e.exists && e.isHittable) { app.swipeUp(); sleep(1) }
        return e
    }

    private func allowSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["허용", "Allow"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 3) { b.tap(); sleep(1) }
        }
    }

    private func bedtimeSwitch() -> XCUIElement {
        let sw = app.switches["잠잘 시간 알림"]
        for _ in 0..<4 where !(sw.exists && sw.isHittable) { app.swipeUp(); sleep(1) }
        return sw
    }

    private func isOn(_ sw: XCUIElement) -> Bool {
        let v = (sw.value as? String) ?? ""
        return v == "1" || v == "켬" || v == "켜짐"
    }

    // 잠잘 시간 알림을 켜면 다시 켠 뒤에도 켜져 있다.
    func test01_BedtimeReminderSurvivesRelaunch() throws {
        openSettings()
        var sw = bedtimeSwitch()
        XCTAssertTrue(sw.exists && sw.isHittable, "설정에 '잠잘 시간 알림' 스위치가 있어야 한다")
        let before = isOn(sw)
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        sleep(2)
        allowSystemAlerts()
        sleep(2)
        QA.dump(app, "BEDTIME-AFTER-TOGGLE")
        QA.shot(self, "잠잘시간알림-켠뒤")
        sw = bedtimeSwitch()
        let changed = isOn(sw)
        XCTAssertNotEqual(before, changed, "스위치를 누르면 '잠잘 시간 알림' 이 바뀌어야 한다")

        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(2)
        QA.dismissInterruptions(app)
        openSettings()
        sw = bedtimeSwitch()
        XCTAssertEqual(isOn(sw), changed, "다시 켠 뒤에도 '잠잘 시간 알림' 값이 남아야 한다")
        // 되돌린다.
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1)
    }

    // '내 데이터는 어디에' 를 누르면 설명 화면이 열리고 돌아올 수 있다.
    func test02_DataLocationOpensAndReturns() throws {
        openSettings()
        let r = row("내 데이터는 어디에")
        XCTAssertTrue(r.exists && r.isHittable, "설정에 '내 데이터는 어디에' 행이 있어야 한다")
        r.tap(); sleep(3)
        QA.dump(app, "DATA-LOCATION")
        QA.shot(self, "내데이터-화면")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.switches["즐겨찾기만 재생"].exists && r.isHittable && app.navigationBars["설정"].exists
                       && app.navigationBars.count == 1 && app.staticTexts.count < 1,
                       "새 화면이 열려야 한다")
        let texts = app.staticTexts.allElementsBoundByIndex.filter { $0.isHittable }.map(\.label).joined(separator: " ")
        XCTAssertTrue(texts.contains("기기") || texts.contains("iCloud") || texts.contains("저장"),
                      "데이터가 어디에 저장되는지 말하는 글이 보여야 한다: \(texts.prefix(300))")
        XCTAssertFalse(app.navigationBars["설정"].exists, "설정이 아닌 새 화면이어야 한다")
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.exists && back.isHittable { back.tap() } else if app.buttons["닫기"].exists { app.buttons["닫기"].tap() }
        else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "설정으로 돌아올 수 있어야 한다")
    }

    // '친구에게 소개하기' 를 누르면 공유 창이 뜬다(보내지는 않는다).
    func test03_ShareWithFriendsOpensShareSheet() throws {
        openSettings()
        let r = row("친구에게 소개하기")
        XCTAssertTrue(r.exists && r.isHittable, "설정에 '친구에게 소개하기' 가 있어야 한다")
        r.tap(); sleep(4)
        QA.dump(app, "SHARE")
        QA.shot(self, "친구에게소개-공유창")
        let sheet = app.otherElements["ActivityListView"].exists
            || app.navigationBars["UIActivityContentView"].exists
            || app.buttons["복사"].exists || app.cells["복사"].exists
            || app.staticTexts["복사"].exists
        XCTAssertTrue(sheet, "공유 창이 떠야 한다")
        // 닫는다(보내지 않음).
        let close = app.navigationBars["UIActivityContentView"].buttons.firstMatch
        if close.exists && close.isHittable { close.tap() } else { app.swipeDown(velocity: .fast) }
        sleep(2)
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "공유 창을 닫으면 설정으로 돌아와야 한다")
    }

    // 업데이트 소식이 이번 버전의 내용을 보여 준다.
    func test04_WhatsNewShowsThisRelease() throws {
        openSettings()
        let r = row("업데이트 소식")
        XCTAssertTrue(r.exists && r.isHittable)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2026.51.1'")).firstMatch.exists,
                      "업데이트 소식 행이 이번 버전(2026.51.1)을 가리켜야 한다")
        r.tap(); sleep(3)
        QA.dump(app, "WHATSNEW")
        QA.shot(self, "업데이트소식")
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
        print("QA-WHATSNEW-TEXTS \(texts)")
        XCTAssertTrue(texts.contains("2026.51.1"), "업데이트 소식이 이번 버전 번호를 보여 줘야 한다: \(texts.prefix(400))")
        // 릴리즈노트 2026.51.1 의 새 기능 셋: 위젯 · 잠잘 시간 알림 · 친구에게 소개
        for word in ["위젯", "잠잘 시간", "친구"] {
            XCTAssertTrue(texts.contains(word), "업데이트 소식에 '\(word)' 이야기가 있어야 한다: \(texts.prefix(400))")
        }
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.exists && back.isHittable { back.tap() } else if app.buttons["닫기"].exists { app.buttons["닫기"].tap() }
        else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "설정으로 돌아올 수 있어야 한다")
    }

    // 무료 상태의 설정에는 '내 회원 카드' 줄이 없어야 한다.
    func test05_FreeUserSeesNoMemberCard() throws {
        openSettings()
        var seen = Set<String>()
        for i in 0..<7 {
            for e in app.buttons.allElementsBoundByIndex + app.staticTexts.allElementsBoundByIndex where e.exists {
                seen.insert(e.label)
            }
            if i == 0 { QA.dump(app, "SETTINGS-TOP") }
            app.swipeUp(); sleep(1)
        }
        QA.dump(app, "SETTINGS-BOTTOM")
        print("QA-SETTINGS-LABELS \(seen.sorted().joined(separator: " | "))")
        XCTAssertTrue(seen.contains { $0.contains("업데이트 소식") }, "설정을 끝까지 훑었어야 한다")
        let cards = seen.filter { $0.contains("회원 카드") }
        XCTAssertTrue(cards.isEmpty, "무료 상태에서는 '내 회원 카드' 줄이 보이면 안 된다: \(cards)")
    }

    // 요금제 화면은 스토어 설명처럼 '모든 소리는 무료' 라고 말해야 한다(잠금 해제라고 하지 않는다).
    func test06_PlanScreenSaysAllSoundsFree() throws {
        openSettings()
        let plan = app.buttons["settings.plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5), "설정에 요금제 줄이 있어야 한다")
        print("QA-PLAN-ROW label=\(plan.label)")
        plan.tap(); sleep(4)
        QA.dump(app, "PLAN")
        QA.shot(self, "요금제-화면")
        let texts = (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex)
            .map(\.label).joined(separator: " | ")
        print("QA-PLAN-TEXTS \(texts)")
        XCTAssertTrue(texts.contains("모든 소리") && texts.contains("무료"), "요금제 화면에 '모든 소리는 무료' 가 보여야 한다: \(texts.prefix(500))")
        XCTAssertFalse(texts.contains("잠금 해제"), "요금제 화면이 소리를 '잠금 해제' 한다고 말하면 안 된다(모든 소리는 무료): \(texts.prefix(500))")
        let close = app.buttons["xmark.circle.fill"]
        XCTAssertTrue(close.exists && close.isHittable, "요금제 화면에 닫기 버튼이 있어야 한다")
        close.tap(); sleep(2)
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "닫으면 설정으로 돌아와야 한다")
    }
}
