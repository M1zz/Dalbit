//
//  QASupport.swift — QA 세션 공용 도우미.
//
import XCTest

enum QA {
    static let regions = ["ko": "ko_KR", "en-US": "en_US", "en": "en_US"]

    /// 앱을 켠다. reset 이면 앱을 지웠다 깐 것처럼 시작하진 못하므로, 테스트는 자기 데이터에 고유 이름을 붙여 격리한다.
    @discardableResult
    static func launch(lang: String, reset: Bool = false, extra: [String] = [], uiTestingFlag: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        if uiTestingFlag { app.launchArguments.append("-uiTesting") }
        app.launchArguments += [
            "-didShowOnboarding", "YES",
            "-didShowGestureCoach", "YES",
            "-didShowSwipeHint", "YES",
            "-whatsNew.lastSeenVersion", "2026.51.1",
            "-idleDimmingEnabled", "NO",
            "-AppleLanguages", "(\(lang))",
            "-AppleLocale", regions[lang] ?? "en_US"
        ] + extra
        app.launch()
        return app
    }

    /// 팁 · 후원 안내처럼 시험을 가리는 창이 떠 있으면 '다음에' 로 닫는다. 닫았으면 true.
    @discardableResult
    static func dismissInterruptions(_ app: XCUIApplication) -> Bool {
        for label in ["다음에", "Not Now", "Maybe Later", "Later"] {
            let b = app.buttons[label]
            if b.exists && b.isHittable { b.tap(); sleep(1); return true }
        }
        return false
    }

    static func moon(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["home.moon"]
    }

    /// 굴러 들어오는 판은 isHittable 이 늦게 켜져서, 화면 위쪽에 자리 잡았는지로 본다.
    static func onScreen(_ e: XCUIElement, _ timeout: TimeInterval = 10) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if e.exists, e.frame.minY >= 0, e.frame.minY < 300 { sleep(1); return true }
            usleep(300_000)
        }
        return false
    }

    static func waitHittable(_ e: XCUIElement, _ timeout: TimeInterval = 15) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if e.exists && e.isHittable { return true }
            usleep(300_000)
        }
        return false
    }

    /// 보관함이 화면에 자리 잡았는지. 막 열린 보관함의 버튼은 isHittable 이 한동안 false 라서 자리로 본다.
    static func libraryIsOpen(_ app: XCUIApplication) -> Bool {
        let close = app.buttons["library.close"]
        return close.exists && close.frame.minY >= 0 && close.frame.minY < 300
    }

    /// 홈에서 아래로 굴려 보관함을 연다.
    /// 이미 열렸는데 달을 또 밀면 안 된다 — 달은 화면 아래로 밀려나 있어, 그 밀기가 목록 맨 아래 줄을 눌러 소리를 바꾼다.
    static func openLibrary(_ app: XCUIApplication) -> Bool {
        if libraryIsOpen(app) { return true }
        let moon = moon(app)
        guard moon.waitForExistence(timeout: 30) else { return false }
        for _ in 0..<4 {
            dismissInterruptions(app)
            if !libraryIsOpen(app) && moon.frame.minY < 300 { moon.swipeDown() }
            let end = Date().addingTimeInterval(6)
            while Date() < end {
                if libraryIsOpen(app) { sleep(1); return true }
                usleep(300_000)
            }
        }
        return false
    }

    /// 홈에서 위로 굴려 타이머 · 알람 화면을 연다.
    static func openTimer(_ app: XCUIApplication) -> Bool {
        let moon = moon(app)
        guard moon.waitForExistence(timeout: 30) else { return false }
        for _ in 0..<4 {
            dismissInterruptions(app)
            moon.swipeUp()
            if onScreen(app.buttons["timer.close"], 6) { return true }
        }
        return false
    }

    /// 보관함에서 새 소리를 만든다: 비 배경 + 부드러운 빗소리 → 완료 → 이름 → 저장.
    /// 저장 창까지 갔으면 true (저장 결과는 부르는 쪽이 목록으로 단언한다).
    static func createSound(_ app: XCUIApplication, name: String) -> Bool {
        guard openLibrary(app) else { return false }
        app.buttons["library.add"].tap()
        dismissInterruptions(app)
        let rain = app.buttons["studio.bg.rain"]
        guard waitHittable(rain, 15) else { return false }
        rain.tap(); sleep(1)
        dismissInterruptions(app)
        let soft = app.buttons["studio.effect.SoftRain"]
        guard waitHittable(soft, 10) else { return false }
        soft.tap(); sleep(1)
        dismissInterruptions(app)
        let done = app.navigationBars.buttons["완료"]
        guard waitHittable(done, 10) else { return false }
        done.tap()
        let alert = app.alerts.firstMatch
        if !alert.waitForExistence(timeout: 8) {
            dismissInterruptions(app)
            if done.exists && done.isHittable { done.tap() }
            guard alert.waitForExistence(timeout: 8) else { return false }
        }
        let field = alert.textFields.firstMatch
        guard field.waitForExistence(timeout: 5) else { return false }
        field.tap()
        // 이름 칸은 고른 소리로 미리 채워져 있다(2026.52.1). 비우고 쓴다.
        if let v = field.value as? String, !v.isEmpty, v != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count))
        }
        field.typeText(name)
        alert.buttons["저장"].tap()
        sleep(2)
        dismissInterruptions(app)
        return true
    }

    /// 보관함으로 가서 검색칸에 이름을 넣고, 그 이름으로 시작하는 행을 돌려준다.
    static func libraryRow(_ app: XCUIApplication, name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// 지금 화면이 어디든 보관함으로 돌아온다(소리 만들기 · 설정이면 뒤로).
    static func backToLibrary(_ app: XCUIApplication) -> Bool {
        for _ in 0..<6 {
            dismissInterruptions(app)
            let paywallClose = app.buttons["xmark.circle.fill"]
            if paywallClose.exists && paywallClose.isHittable { paywallClose.tap(); sleep(2); continue }
            if waitHittable(app.buttons["library.add"], 2) { return true }
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists && back.isHittable { back.tap(); sleep(1); continue }
            if moon(app).exists { return openLibrary(app) }
        }
        return waitHittable(app.buttons["library.add"], 3)
    }

    static func relaunch(_ app: XCUIApplication) {
        app.terminate()
        sleep(2)
        app.launch()
    }

    /// 화면의 글을 한 번에 찍어서 읽는다. `allElementsBoundByIndex.map(\.label)` 처럼 하나씩 다시 찾으면
    /// 그 사이에 사라지는 글(토스트)에서 "No matches found for Element at index N" 으로 시험이 터진다.
    static func labels(_ app: XCUIApplication, _ types: Set<XCUIElement.ElementType> = [.staticText], onScreenOnly: Bool = false) -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        let screen = root.frame
        var out: [String] = []
        func visit(_ s: XCUIElementSnapshot) {
            if types.contains(s.elementType), !s.label.isEmpty,
               !onScreenOnly || (!s.frame.isEmpty && screen.intersects(s.frame)) { out.append(s.label) }
            s.children.forEach(visit)
        }
        visit(root)
        return out
    }

    static func dump(_ app: XCUIApplication, _ tag: String) {
        print("=====QA-DUMP-BEGIN \(tag)=====")
        print(app.debugDescription)
        print("=====QA-DUMP-END \(tag)=====")
    }

    static func shot(_ tc: XCTestCase, _ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        tc.add(a)
    }
}
