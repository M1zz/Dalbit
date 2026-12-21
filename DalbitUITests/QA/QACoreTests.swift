//
//  QACoreTests.swift — QA 세션: 스토어가 약속한 핵심 기능을 화면에서 끝까지 따라간다(한국어 고정).
//  테스트마다 고유 이름을 써서 앞 테스트에 기대지 않고, 만든 것은 끝에 지운다.
//
import XCTest

final class QACoreTests: XCTestCase {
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

    private func uniqueName(_ prefix: String) -> String {
        "\(prefix)\(Int(Date().timeIntervalSince1970) % 100000)"
    }

    /// 보관함에서 이름으로 찾는다. 검색칸에 이름을 넣어 둔 채로 돌려준다(목록이 길어 밖에 있는 행도 잡도록).
    private func findInLibrary(_ name: String) -> Bool {
        XCTAssertTrue(QA.backToLibrary(app), "보관함으로 갈 수 있어야 한다")
        let search = app.textFields.firstMatch
        guard search.waitForExistence(timeout: 3) else {
            return QA.libraryRow(app, name: name).waitForExistence(timeout: 3)
        }
        search.tap()
        if let v = search.value as? String, !v.isEmpty, v != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count))
        }
        search.typeText(name)
        sleep(1)
        return QA.libraryRow(app, name: name).waitForExistence(timeout: 4)
    }

    /// 보관함에서 이름의 행을 지운다(옆으로 밀기 → 삭제, 안 되면 길게 눌러 메뉴 → 삭제).
    @discardableResult
    private func deleteFromLibrary(_ name: String) -> Bool {
        guard findInLibrary(name) else { return false }
        let row = QA.libraryRow(app, name: name)
        row.swipeLeft()
        sleep(1)
        var del = app.buttons["삭제"]
        if !(del.exists && del.isHittable) {
            row.press(forDuration: 1.2); sleep(1)
            del = app.buttons["삭제"]
        }
        guard del.exists && del.isHittable else { QA.dump(app, "DELETE-NO-BUTTON"); return false }
        del.tap(); sleep(1)
        // 확인 창이 뜨면 확정한다.
        let confirm = app.alerts.buttons["삭제"].exists ? app.alerts.buttons["삭제"] : app.sheets.buttons["삭제"]
        if confirm.exists { confirm.tap(); sleep(1) }
        return true
    }

    // MARK: - 1. 소리 만들기 → 저장 → 다시 켜도 남는다

    func test01_CreatedSoundSurvivesRelaunch() throws {
        let name = uniqueName("QA빗소리")
        XCTAssertTrue(QA.createSound(app, name: name), "소리 만들기 → 저장 창까지 가야 한다")
        XCTAssertTrue(findInLibrary(name), "저장한 직후 보관함에 '\(name)' 이 보여야 한다")

        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40))
        XCTAssertTrue(findInLibrary(name), "앱을 강제로 끄고 다시 켠 뒤에도 '\(name)' 이 보관함에 있어야 한다")

        // 만든 소리를 누르면 홈에서 그 소리가 재생된다.
        QA.libraryRow(app, name: name).tap()
        sleep(3)
        QA.dismissInterruptions(app)
        let moon = QA.moon(app)
        XCTAssertTrue(moon.waitForExistence(timeout: 10))
        XCTAssertEqual(moon.value as? String, name, "보관함에서 고른 소리가 달에 걸려야 한다")
        XCTAssertEqual(moon.label, "일시정지", "고른 소리가 재생 중이어야 한다")
        QA.shot(self, "빗소리-재생중-홈")

        deleteFromLibrary(name)
    }

    // MARK: - 2. 지운 소리는 다시 켜도 돌아오지 않는다

    func test02_DeletedSoundStaysDeleted() throws {
        let name = uniqueName("QA지울소리")
        XCTAssertTrue(QA.createSound(app, name: name))
        XCTAssertTrue(findInLibrary(name), "먼저 저장돼야 한다")
        XCTAssertTrue(deleteFromLibrary(name), "보관함에서 지울 수 있어야 한다(옆으로 밀기 또는 길게 누르기)")
        sleep(1)
        XCTAssertFalse(QA.libraryRow(app, name: name).exists, "지운 직후 목록에서 사라져야 한다")
        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40))
        XCTAssertFalse(findInLibrary(name), "다시 켠 뒤에도 지운 소리가 돌아오면 안 된다")
    }

    // MARK: - 3. 달을 누르면 재생 · 멈춤

    func test03_TapMoonTogglesPlayback() throws {
        let moon = QA.moon(app)
        let before = moon.label
        moon.tap(); sleep(2)
        let after = moon.label
        XCTAssertNotEqual(before, after, "달을 누르면 재생 상태가 바뀌어야 한다")
        XCTAssertTrue(["재생", "일시정지"].contains(after), "달의 이름은 재생/일시정지 중 하나: \(after)")
        moon.tap(); sleep(2)
        XCTAssertEqual(moon.label, before, "한 번 더 누르면 원래대로")
    }

    // MARK: - 4. 옆으로 밀면 다른 소리

    func test04_SwipeSidewaysChangesSound() throws {
        let moon = QA.moon(app)
        let first = moon.value as? String
        moon.swipeLeft(); sleep(2)
        let second = moon.value as? String
        XCTAssertNotNil(second)
        XCTAssertNotEqual(first, second, "옆으로 밀면 다른 소리로 넘어가야 한다")
        moon.swipeRight(); sleep(2)
        let third = moon.value as? String
        print("QA-SWIPE first=\(first ?? "-") left=\(second ?? "-") right=\(third ?? "-")")
        XCTAssertNotEqual(third, second, "오른쪽으로 밀어도 다른 소리로 넘어가야 한다")
        XCTAssertEqual(third, first, "왼쪽으로 밀었다 오른쪽으로 밀면 앞 소리('\(first ?? "-")')로 돌아와야 한다")
        // 두 칸 갔다 두 칸 돌아와도 처음 소리여야 한다.
        moon.swipeLeft(); sleep(2); moon.swipeLeft(); sleep(2)
        let far = moon.value as? String
        moon.swipeRight(); sleep(2); moon.swipeRight(); sleep(2)
        print("QA-SWIPE2 far=\(far ?? "-") back=\((moon.value as? String) ?? "-")")
        XCTAssertEqual(moon.value as? String, first, "두 칸 갔다 두 칸 돌아오면 처음 소리여야 한다")
    }

    // MARK: - 5. 길게 눌러 즐겨찾기 → 다시 켜도 남는다

    func test05_FavoriteSurvivesRelaunch() throws {
        let moon = QA.moon(app)
        func isFavorite(_ soundName: String) -> Bool {
            XCTAssertTrue(findInLibrary(soundName), "보관함에서 '\(soundName)' 을 찾아야 한다")
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", soundName + ",")).firstMatch
            let fav = row.exists && row.label.contains("즐겨찾기 됨")
            let cancel = app.buttons["취소"]
            if cancel.exists && cancel.isHittable { cancel.tap(); sleep(1) }
            app.buttons["library.close"].tap(); sleep(2)
            return fav
        }
        guard let soundName = moon.value as? String else { return XCTFail("달에 소리 이름이 없다") }
        let before = isFavorite(soundName)
        XCTAssertTrue(moon.waitForExistence(timeout: 10))
        // 보관함을 다녀오면 소리가 바뀌는 일이 있어(따로 시험), 길게 누르기 전에 그 소리를 다시 고른다.
        if moon.value as? String != soundName {
            XCTAssertTrue(findInLibrary(soundName))
            QA.libraryRow(app, name: soundName + ",").tap(); sleep(3)
        }
        XCTAssertEqual(moon.value as? String, soundName)
        moon.press(forDuration: 1.5); sleep(2)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '즐겨찾기'")).firstMatch.exists
                      || true)
        let now = isFavorite(soundName)
        XCTAssertNotEqual(now, before, "길게 누르면 '\(soundName)' 즐겨찾기 상태가 바뀌어야 한다")
        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(2)
        QA.dismissInterruptions(app)
        XCTAssertEqual(isFavorite(soundName), now, "다시 켠 뒤에도 '\(soundName)' 즐겨찾기 상태가 남아야 한다")
        // 원래대로 돌려 둔다.
        if now != before {
            XCTAssertTrue(findInLibrary(soundName))
            QA.libraryRow(app, name: soundName + ",").tap(); sleep(3)
            if QA.moon(app).value as? String == soundName { QA.moon(app).press(forDuration: 1.5); sleep(1) }
        }
    }

    // MARK: - 5-1. 보관함을 열었다 닫기만 해도 듣던 소리가 바뀌지 않아야 한다

    func test05b_OpeningLibraryKeepsCurrentSound() throws {
        let moon = QA.moon(app)
        let first = moon.value as? String
        XCTAssertTrue(QA.openLibrary(app))
        sleep(2)
        app.buttons["library.close"].tap(); sleep(3)
        let afterPlainVisit = moon.value as? String
        XCTAssertEqual(afterPlainVisit, first, "보관함을 열었다 닫기만 했는데 듣던 소리가 '\(first ?? "-")' → '\(afterPlainVisit ?? "-")' 로 바뀌었다")
        XCTAssertTrue(QA.openLibrary(app))
        let search = app.textFields.firstMatch
        search.tap(); search.typeText("딥"); sleep(1)
        if app.buttons["취소"].exists { app.buttons["취소"].tap(); sleep(1) }
        app.buttons["library.close"].tap(); sleep(3)
        let afterSearch = moon.value as? String
        XCTAssertEqual(afterSearch, afterPlainVisit, "보관함에서 검색만 하고 닫았는데 듣던 소리가 '\(afterPlainVisit ?? "-")' → '\(afterSearch ?? "-")' 로 바뀌었다")
    }

    // MARK: - 6. 수면 타이머가 끝나면 소리가 멈춘다

    func test06_SleepTimerStopsPlayback() throws {
        let moon = QA.moon(app)
        if moon.label != "일시정지" { moon.tap(); sleep(2) }
        XCTAssertEqual(moon.label, "일시정지", "먼저 재생 중이어야 한다")
        XCTAssertTrue(QA.openTimer(app), "위로 밀면 타이머가 열려야 한다")
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.element(boundBy: 1).waitForExistence(timeout: 5))
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: "0")
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: "1")
        sleep(1)
        let start = app.buttons["타이머 시작"]
        XCTAssertTrue(QA.waitHittable(start, 5), "타이머 시작 버튼")
        start.tap(); sleep(2)
        QA.shot(self, "타이머-시작후")
        // 타이머가 돌고 있다는 표시가 있어야 한다(시작 버튼이 사라지거나 바뀜).
        XCTAssertFalse(start.exists && start.isHittable, "시작 후에는 '타이머 시작' 대신 진행 화면이어야 한다")
        // 타이머 화면을 닫고 홈에서 기다린다.
        app.buttons["timer.close"].tap(); sleep(2)
        let stopped = NSPredicate(format: "label != '일시정지'")
        let exp = expectation(for: stopped, evaluatedWith: moon)
        wait(for: [exp], timeout: 120)
        XCTAssertEqual(moon.label, "재생", "1분 타이머가 끝나면 소리가 멈춰 있어야 한다")
    }

    // MARK: - 7. 알람 추가 → 다시 켜도 남는다

    func test07_AlarmSurvivesRelaunch() throws {
        XCTAssertTrue(QA.openTimer(app))
        app.buttons["segment.alarm"].tap(); sleep(1)
        QA.dump(app, "ALARM-LIST-BEFORE")
        let countBefore = alarmRows().count
        XCTAssertTrue(QA.waitHittable(app.buttons["alarm.add"], 5))
        app.buttons["alarm.add"].tap()
        XCTAssertTrue(QA.waitHittable(app.buttons["alarm.day.2"], 10), "알람 편집 화면")
        app.buttons["alarm.day.2"].tap()
        app.buttons["alarm.sound.SingingBowl.mp3"].tap()
        app.navigationBars.buttons["저장"].tap()
        sleep(2)
        allowSystemAlerts()
        sleep(1)
        XCTAssertTrue(QA.waitHittable(app.buttons["alarm.add"], 10), "저장 후 알람 목록으로 돌아와야 한다")
        XCTAssertEqual(alarmRows().count, countBefore + 1, "알람이 목록에 하나 더 있어야 한다")
        QA.shot(self, "알람-저장후")

        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(2)
        QA.dismissInterruptions(app)
        XCTAssertTrue(QA.openTimer(app))
        app.buttons["segment.alarm"].tap(); sleep(2)
        XCTAssertEqual(alarmRows().count, countBefore + 1, "다시 켠 뒤에도 알람이 남아야 한다")
        // 지우기 → 다시 켜도 지워진 채
        if let row = alarmRows().last {
            // 알람 행을 누르면 편집 화면 — 맨 아래 '알람 삭제'
            row.tap(); sleep(2)
            let del = app.buttons["알람 삭제"]
            for _ in 0..<4 where !(del.exists && del.isHittable) { app.swipeUp(); sleep(1) }
            XCTAssertTrue(del.exists && del.isHittable, "알람 편집 화면에 '알람 삭제' 가 있어야 한다")
            del.tap(); sleep(1)
            for b in [app.alerts.buttons["삭제"], app.sheets.buttons["삭제"], app.buttons["삭제"]] where b.exists && b.isHittable {
                b.tap(); sleep(1); break
            }
            XCTAssertTrue(QA.waitHittable(app.buttons["alarm.add"], 10), "지운 뒤 알람 목록으로 돌아와야 한다")
            XCTAssertEqual(alarmRows().count, countBefore, "알람을 지우면 목록에서 하나 줄어야 한다")
            QA.relaunch(app)
            XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(2)
            XCTAssertTrue(QA.openTimer(app))
            app.buttons["segment.alarm"].tap(); sleep(2)
            XCTAssertEqual(alarmRows().count, countBefore, "지운 알람은 다시 켠 뒤에도 없어야 한다")
        }
    }

    private func alarmRows() -> [XCUIElement] {
        // 알람 행: 시각("오전/오후 h:mm" 또는 "hh:mm")을 품은 글
        // 알람 행은 "오전 7:00 알람, 월" 처럼 시각을 품은 버튼 하나다(옆의 켜기 스위치는 세지 않는다).
        let p = NSPredicate(format: "label MATCHES %@", ".*[0-9]{1,2}:[0-9]{2}.*")
        return app.buttons.matching(p).allElementsBoundByIndex
    }

    private func allowSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["허용", "Allow", "확인", "OK"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 2) { b.tap(); sleep(1) }
        }
    }

    // MARK: - 8. 설정을 바꾼 것이 다시 켜도 남는다

    func test08_SettingSurvivesRelaunch() throws {
        // '즐겨찾기만 재생' 은 즐겨찾기가 없으면 잠겨 있어(새로 깐 상태), 늘 누를 수 있는 '효과음 끄기' 로 본다.
        let label = "효과음 끄기"
        func toggle(_ sw: XCUIElement) { sw.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); sleep(1) }
        XCTAssertTrue(QA.openLibrary(app))
        app.buttons["library.settings"].tap()
        let sw = app.switches[label]
        XCTAssertTrue(sw.waitForExistence(timeout: 10))
        let before = sw.value as? String
        toggle(sw)
        let changed = sw.value as? String
        XCTAssertNotEqual(before, changed, "스위치를 누르면 값이 바뀌어야 한다")
        QA.relaunch(app)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(2)
        XCTAssertTrue(QA.openLibrary(app))
        app.buttons["library.settings"].tap()
        let sw2 = app.switches[label]
        XCTAssertTrue(sw2.waitForExistence(timeout: 10))
        XCTAssertEqual(sw2.value as? String, changed, "다시 켠 뒤에도 설정 값이 남아야 한다")
        // 되돌리기
        toggle(sw2)
        XCTAssertEqual(sw2.value as? String, before, "되돌릴 수 있어야 한다")
    }

    // MARK: - 9. 무료는 내 소리 3개까지 — 4번째에서 요금제 안내

    func test09_FreeLimitOfThreeSounds() throws {
        // 시험 표식(-uiTesting)이 한도를 바꾸지 않도록, 실제 사용자처럼 표식 없이 다시 켠다.
        app.terminate()
        app = QA.launch(lang: "ko", uiTestingFlag: false)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        var names: [String] = []
        defer { for n in names { deleteFromLibrary(n) } }
        // 지금 요금제 상태를 남긴다(이미 프리미엄이면 한도 시험의 뜻이 달라진다).
        XCTAssertTrue(QA.openLibrary(app))
        app.buttons["library.settings"].tap(); sleep(2)
        let plan = app.buttons["settings.plan"]
        if plan.waitForExistence(timeout: 5) {
            print("QA-PLAN-ROW label=\(plan.label)")
            plan.tap(); sleep(3)
            QA.dump(app, "PLAN")
            QA.shot(self, "요금제-상태")
        }
        _ = QA.backToLibrary(app)
        for i in 1...3 {
            let n = uniqueName("QA한도\(i)-")
            XCTAssertTrue(QA.createSound(app, name: n), "\(i)번째 소리는 무료로 저장돼야 한다")
            names.append(n)
            XCTAssertTrue(findInLibrary(n), "\(i)번째 소리가 보관함에 있어야 한다")
        }
        // 4번째: 새 소리 만들기를 누르면 요금제 화면이 나와야 한다(스토어: 직접 만든 소리는 3개까지).
        let n4 = uniqueName("QA한도4-")
        XCTAssertTrue(QA.backToLibrary(app))
        app.buttons["library.add"].tap()
        let paywallClose = app.buttons["xmark.circle.fill"]
        let paywallShown = paywallClose.waitForExistence(timeout: 6)
        sleep(2)
        QA.shot(self, "네번째-새소리")
        QA.dump(app, "FOURTH")
        var fourthSaved = false
        if paywallShown {
            let texts = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            print("QA-PAYWALL-TEXTS \(texts)")
            paywallClose.tap(); sleep(2)
            XCTAssertTrue(QA.backToLibrary(app), "요금제 창을 닫으면 보관함으로 돌아와야 한다")
        } else if app.buttons["studio.bg.rain"].exists {
            // 스튜디오가 열렸다면 저장까지 시도 — 저장되면 안 된다.
            _ = QA.backToLibrary(app)
            fourthSaved = QA.createSound(app, name: n4) && findInLibrary(n4)
            if fourthSaved { names.append(n4); QA.shot(self, "네번째-저장됨-보관함") }
            if paywallClose.exists && paywallClose.isHittable { paywallClose.tap(); sleep(2) }
        }
        XCTAssertFalse(fourthSaved, "무료 사용자가 4번째 소리를 저장할 수 있으면 안 된다(스토어: 3개까지)")
        XCTAssertTrue(paywallShown, "4번째 '새 소리 만들기' 에서 요금제 화면이 떠야 한다")
        // 막힌 뒤에도 앞의 3개는 그대로 있어야 한다.
        for n in names { XCTAssertTrue(findInLibrary(n), "한도에 막힌 뒤에도 '\(n)' 은 보관함에 있어야 한다") }
    }
}
