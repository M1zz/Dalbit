//
//  QAButtonsTests.swift — QA 세션: 설정 · 보관함 · 타이머의 누를 것을 하나씩 눌러
//  반응 없음 · 죽음 · 막다른 화면을 잡는다. 결제 확정 · 바깥 링크 · 메일은 누르지 않는다.
//
import XCTest

final class QAButtonsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = QA.launch(lang: "ko")
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40))
        sleep(2)
        QA.dismissInterruptions(app)
    }

    private func openSettings() -> Bool {
        guard QA.backToLibrary(app) else { return false }
        app.buttons["library.settings"].tap()
        return app.navigationBars["설정"].waitForExistence(timeout: 10)
    }

    /// 설정의 행을 눌러 새 화면이 열리는지, 그리고 돌아올 수 있는지 본다.
    func testSettingsRowsOpenAndReturn() throws {
        let rows = ["프리미엄", "달빛 이야기", "나의 기록", "개발자에게 의견 보내기", "앞으로 만들 기능",
                    "업데이트 소식", "개발자 응원하기", "백업 및 복원", "Siri와 단축어"]
        var dead: [String] = []
        for row in rows {
            XCTAssertTrue(openSettings(), "설정 열기 (\(row) 앞)")
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR identifier == %@", row,
                                                          row == "프리미엄" ? "settings.plan" : "-")).firstMatch
            for _ in 0..<4 where !(button.exists && button.isHittable) { app.swipeUp(); sleep(1) }
            guard button.exists && button.isHittable else { dead.append("\(row): 행을 못 찾음"); continue }
            let before = app.debugDescription.count
            button.tap(); sleep(3)
            XCTAssertEqual(app.state, .runningForeground, "\(row) 를 누른 뒤 앱이 살아 있어야 한다")
            let stillSettings = app.navigationBars["설정"].exists && app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch.isHittable
            if stillSettings && abs(app.debugDescription.count - before) < 200 {
                dead.append("\(row): 눌러도 아무 화면도 안 열림")
                QA.shot(self, "반응없음-\(row)")
            }
            QA.shot(self, "열림-\(row)")
            // 돌아가기: 뒤로 · 닫기 · 아래로 쓸기
            var back = false
            for _ in 0..<3 {
                if app.navigationBars["설정"].exists && app.buttons["library.settings"].exists == false
                    && app.navigationBars["설정"].isHittable { back = true; break }
                if QA.waitHittable(app.buttons["library.add"], 1) { back = true; break }
                let candidates = [app.navigationBars.buttons.element(boundBy: 0),
                                  app.buttons["닫기"], app.buttons["Close"], app.buttons["완료"]]
                if let c = candidates.first(where: { $0.exists && $0.isHittable }) { c.tap() }
                else { app.swipeDown(velocity: .fast) }
                sleep(2)
            }
            if !back && !QA.backToLibrary(app) {
                dead.append("\(row): 돌아올 길이 없음")
                QA.shot(self, "막다른-\(row)")
                QA.dump(app, "DEADEND \(row)")
                app.terminate(); app = QA.launch(lang: "ko"); _ = QA.moon(app).waitForExistence(timeout: 40)
            }
        }
        print("=====BUTTONS-REPORT=====\n\(dead.joined(separator: "\n"))\n=====END=====")
        XCTAssertTrue(dead.isEmpty, dead.joined(separator: "\n"))
    }

    /// 타이머: 닫기 버튼으로 홈에 돌아오고, 시작한 타이머를 끝낼 수 있다.
    func testTimerStartAndCancel() throws {
        XCTAssertTrue(QA.openTimer(app))
        let start = app.buttons["타이머 시작"]
        XCTAssertTrue(QA.waitHittable(start, 5))
        start.tap(); sleep(2)
        QA.dump(app, "TIMER_RUNNING")
        QA.shot(self, "타이머-진행")
        // 진행 중 화면에 끌 수단이 있어야 한다.
        let cancel = app.buttons.matching(NSPredicate(format: "label CONTAINS '취소' OR label CONTAINS '중지' OR label CONTAINS '끄기' OR label CONTAINS '멈춤'")).firstMatch
        XCTAssertTrue(cancel.exists, "돌고 있는 타이머를 끌 버튼이 있어야 한다")
        if cancel.exists { cancel.tap(); sleep(2) }
        XCTAssertTrue(QA.waitHittable(app.buttons["타이머 시작"], 5), "끈 뒤에는 다시 시작할 수 있어야 한다")
        app.buttons["timer.close"].tap(); sleep(2)
        XCTAssertTrue(QA.moon(app).isHittable, "닫기로 홈에 돌아와야 한다")
    }

    /// 보관함 닫기 · 검색칸.
    func testLibraryCloseAndSearch() throws {
        XCTAssertTrue(QA.openLibrary(app))
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.exists, "검색칸")
        search.tap(); search.typeText("딥")
        sleep(1)
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS ', '")).allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertFalse(rows.isEmpty, "'딥' 검색 결과가 보여야 한다")
        XCTAssertTrue(rows.allSatisfy { $0.label.contains("딥") }, "검색 결과는 '딥' 을 품어야 한다: \(rows.map(\.label))")
        app.buttons["library.close"].tap(); sleep(2)
        XCTAssertTrue(QA.moon(app).isHittable, "닫기로 홈에 돌아와야 한다")
    }
}
