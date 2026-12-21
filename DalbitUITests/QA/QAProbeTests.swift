//
//  QAProbeTests.swift — QA 세션: 실패한 시험이 앱 탓인지 시험 탓인지 가르려고 단계마다 상태를 로그로 남긴다.
//  단언은 거의 없다(기록용). 보고서의 근거는 QACoreTests 쪽 시험이다.
//
import XCTest

final class QAProbeTests: XCTestCase {
    private func v(_ app: XCUIApplication) -> String { "\((QA.moon(app).value as? String) ?? "-")/\(QA.moon(app).label)" }

    /// 보관함을 열고 닫는 각 단계에서 달에 걸린 소리가 언제 바뀌는지.
    func testProbeLibraryVisit() throws {
        let app = QA.launch(lang: "ko")
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        print("QA-PROBE start \(v(app))")
        for i in 1...4 {
            QA.moon(app).swipeDown(); sleep(3)
            print("QA-PROBE \(i) after-swipeDown \(v(app)) addHittable=\(app.buttons["library.add"].isHittable)")
            if i == 1 { QA.dump(app, "PROBE-LIBRARY-OPEN") }
            if i % 2 == 1 {
                app.buttons["library.close"].tap(); sleep(3)
                print("QA-PROBE \(i) after-closeButton \(v(app))")
            } else {
                // 닫기 버튼 대신 위로 밀어 닫는다.
                app.swipeUp(); sleep(3)
                print("QA-PROBE \(i) after-swipeUp \(v(app)) moonHittable=\(QA.moon(app).isHittable)")
                if !QA.moon(app).isHittable, app.buttons["library.close"].isHittable {
                    app.buttons["library.close"].tap(); sleep(3)
                    print("QA-PROBE \(i) after-closeButton2 \(v(app))")
                }
            }
            sleep(4)
            print("QA-PROBE \(i) settled \(v(app))")
        }
    }

    /// 달을 길게 누르면 즐겨찾기가 되는지 — 누른 뒤 화면과 보관함 행 이름을 남긴다.
    func testProbeFavoriteLongPress() throws {
        let app = QA.launch(lang: "ko")
        let moon = QA.moon(app)
        XCTAssertTrue(moon.waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        print("QA-PROBE fav start \(v(app))")
        for d in [1.5, 3.0] {
            moon.press(forDuration: d); sleep(1)
            QA.shot(self, "probe-길게누름-\(d)")
            let texts = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            print("QA-PROBE fav after-press(\(d)) \(v(app)) texts=\(texts.prefix(300))")
            sleep(2)
            moon.swipeDown(); sleep(3)
            let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS ', '")).allElementsBoundByIndex.map(\.label)
            print("QA-PROBE fav rows(\(d)) \(rows)")
            QA.shot(self, "probe-보관함-\(d)")
            app.buttons["library.close"].tap(); sleep(3)
            print("QA-PROBE fav after-close \(v(app))")
        }
    }

    /// 보관함에서 검색 → 취소 → 닫기의 어느 단계에서 소리가 바뀌는지.
    func testProbeLibrarySearch() throws {
        let app = QA.launch(lang: "ko")
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        print("QA-PROBE2 start \(v(app))")
        for i in 1...3 {
            XCTAssertTrue(QA.openLibrary(app))
            print("QA-PROBE2 \(i) opened \(v(app))")
            let search = app.textFields.firstMatch
            search.tap(); sleep(1)
            print("QA-PROBE2 \(i) search-focused \(v(app))")
            search.typeText("딥"); sleep(1)
            print("QA-PROBE2 \(i) typed \(v(app))")
            if i != 2, app.buttons["취소"].exists {
                let c = app.buttons["취소"]
                print("QA-PROBE2 \(i) cancel frame=\(c.frame) hittable=\(c.isHittable)")
                c.tap(); sleep(2)
                print("QA-PROBE2 \(i) cancelled \(v(app))")
            }
            let close = app.buttons["library.close"]
            print("QA-PROBE2 \(i) close frame=\(close.frame) hittable=\(close.isHittable)")
            close.tap(); sleep(3)
            print("QA-PROBE2 \(i) closed \(v(app))")
            sleep(4)
            print("QA-PROBE2 \(i) settled \(v(app)) moonHittable=\(QA.moon(app).isHittable)")
        }
    }

    /// 즐겨찾기를 담은 상태에서 보관함 행 이름이 어떻게 바뀌는지, 그리고 그 상태로 보관함을 다녀오면 소리가 바뀌는지.
    func testProbeFavoriteThenLibrary() throws {
        let app = QA.launch(lang: "ko")
        let moon = QA.moon(app)
        XCTAssertTrue(moon.waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        func toast() -> String {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '즐겨찾기에'")).allElementsBoundByIndex.map(\.label).joined(separator: "|")
        }
        func rows(_ q: String) -> [String] {
            XCTAssertTrue(QA.openLibrary(app))
            let search = app.textFields.firstMatch
            search.tap(); search.typeText(q); sleep(1)
            let r = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", q)).allElementsBoundByIndex.map { "\($0.label)#\(($0.value as? String) ?? "")" }
            if app.buttons["취소"].exists { app.buttons["취소"].tap(); sleep(1) }
            app.buttons["library.close"].tap(); sleep(3)
            return r
        }
        print("QA-PROBE3 start \(v(app)) rows=\(rows("우주"))")
        print("QA-PROBE3 after-first-visit \(v(app))")
        moon.press(forDuration: 1.5); sleep(1)
        print("QA-PROBE3 pressed toast=\(toast()) \(v(app))")
        QA.shot(self, "probe3-길게누름")
        sleep(3)
        for i in 1...3 {
            print("QA-PROBE3 fav-on visit \(i) rows=\(rows("우주"))")
            print("QA-PROBE3 fav-on visit \(i) closed \(v(app))")
            sleep(4)
            print("QA-PROBE3 fav-on visit \(i) settled \(v(app))")
        }
        QA.shot(self, "probe3-끝")
        // 원래대로: 지금 걸린 소리가 '우주' 면 다시 길게 눌러 뺀다.
        if (moon.value as? String) == "우주" {
            moon.press(forDuration: 1.5); sleep(1)
            print("QA-PROBE3 restore toast=\(toast())")
        } else { print("QA-PROBE3 restore-skipped \(v(app))") }
    }

    /// 새로 켠 직후 보관함을 한 번 다녀올 때 어느 순간에 소리가 바뀌는지(반복해서 돌린다).
    /// 이어서 지금 소리를 즐겨찾기에 담고 보관함 행 이름이 어떻게 보이는지 남긴 뒤 원래대로 뺀다.
    func testProbeFirstVisitTimeline() throws {
        let app = QA.launch(lang: "ko")
        let moon = QA.moon(app)
        XCTAssertTrue(moon.waitForExistence(timeout: 40))
        print("QA-PROBE4 t0 \(v(app))")
        sleep(3)
        QA.dismissInterruptions(app)
        print("QA-PROBE4 t3 \(v(app))")
        moon.swipeDown()
        for k in 0..<6 { print("QA-PROBE4 open+\(k)s \(v(app)) add=\(app.buttons["library.add"].isHittable)"); sleep(1) }
        app.buttons["library.close"].tap()
        for k in 0..<6 { print("QA-PROBE4 close+\(k)s \(v(app))"); sleep(1) }
        let name = (moon.value as? String) ?? ""
        moon.press(forDuration: 1.5); sleep(1)
        let t1 = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '즐겨찾기에'")).allElementsBoundByIndex.map(\.label)
        print("QA-PROBE4 fav '\(name)' toast=\(t1) \(v(app))")
        sleep(3)
        moon.swipeDown(); sleep(4)
        let search = app.textFields.firstMatch
        search.tap(); search.typeText(name); sleep(1)
        QA.shot(self, "probe4-즐겨찾기-행")
        let r = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).allElementsBoundByIndex.map { "\($0.label)#\(($0.value as? String) ?? "")#\($0.identifier)" }
        print("QA-PROBE4 fav rows=\(r)")
        if app.buttons["취소"].exists { app.buttons["취소"].tap(); sleep(1) }
        app.buttons["library.close"].tap(); sleep(4)
        print("QA-PROBE4 after-fav-visit \(v(app))")
        if (moon.value as? String) == name {
            moon.press(forDuration: 1.5); sleep(1)
            let t2 = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '즐겨찾기에'")).allElementsBoundByIndex.map(\.label)
            print("QA-PROBE4 restore toast=\(t2)")
        } else { print("QA-PROBE4 restore-skipped") }
    }

    /// 보관함이 열린 채로 목록을 아래로 당기면(맨 위에서 더 당김) 듣던 소리가 바뀌는지.
    func testProbePullDownInsideLibrary() throws {
        let app = QA.launch(lang: "ko")
        let moon = QA.moon(app)
        XCTAssertTrue(moon.waitForExistence(timeout: 40)); sleep(3)
        QA.dismissInterruptions(app)
        print("QA-PROBE5 start \(v(app))")
        moon.swipeDown(); sleep(4)
        print("QA-PROBE5 opened \(v(app)) moonFrame=\(moon.frame) closeFrame=\(app.buttons["library.close"].frame)")
        QA.shot(self, "probe5-보관함-열림")
        for i in 1...3 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.1, thenDragTo: to); sleep(3)
            print("QA-PROBE5 pull \(i) \(v(app)) closeHittable=\(app.buttons["library.close"].isHittable) closeFrame=\(app.buttons["library.close"].frame)")
            QA.shot(self, "probe5-당긴뒤-\(i)")
        }
        if app.buttons["library.close"].isHittable { app.buttons["library.close"].tap(); sleep(3) }
        print("QA-PROBE5 end \(v(app))")
        QA.shot(self, "probe5-끝")
    }
}
