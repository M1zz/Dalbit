//
//  QALocalizationTests.swift — QA 세션: 언어마다 주요 화면을 돌며 번역 안 된 글 · 키 노출을 잡는다.
//  문구가 아니라 접근성 식별자로 길을 찾는다. 화면마다 스크린샷을 남긴다(보고서용).
//
import XCTest

class QALocalizationBase: XCTestCase {
    var lang: String { "ko" }

    /// 화면 계층 글에서 '화면 안' 요소의 label/value/placeholder 를 뽑는다.
    private func visibleTexts(_ app: XCUIApplication) -> [String] {
        let desc = app.debugDescription
        var out: [String] = []
        let frame = try! NSRegularExpression(pattern: #"\{\{(-?[0-9.]+), (-?[0-9.]+)\}, \{([0-9.]+), ([0-9.]+)\}\}"#)
        let text = try! NSRegularExpression(pattern: #"(label|value|placeholderValue): '?([^,']+(?:, [^,']+)*)'?"#)
        for line in desc.split(separator: "\n") {
            let s = String(line)
            let ns = s as NSString
            guard let f = frame.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { continue }
            let y = Double(ns.substring(with: f.range(at: 2))) ?? -1
            let h = Double(ns.substring(with: f.range(at: 4))) ?? 0
            let x = Double(ns.substring(with: f.range(at: 1))) ?? -1
            guard y >= 0, y < 932, x >= -1, x < 430, h < 900 else { continue }
            for m in text.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                out.append(ns.substring(with: m.range(at: 2)))
            }
        }
        return out
    }

    private func problems(in texts: [String]) -> [String] {
        var bad: [String] = []
        let hangul = try! NSRegularExpression(pattern: "[가-힣ㄱ-ㅎ]")
        let key = try! NSRegularExpression(pattern: #"^[a-z][A-Za-z0-9]*(\.[A-Za-z0-9_]+)+$|^[a-z]+_[a-z_]+$"#)
        let ignore: Set<String> = ["leeo@kakao.com", "한국어"] // "한국어": 폰 키보드 스페이스바 이름(시스템 글)
        for t in Set(texts) where !ignore.contains(t) {
            let r = NSRange(location: 0, length: (t as NSString).length)
            if lang != "ko", hangul.firstMatch(in: t, range: r) != nil { bad.append("한글: \(t)") }
            if key.firstMatch(in: t, range: r) != nil { bad.append("키 노출: \(t)") }
        }
        return bad.sorted()
    }

    func check(_ app: XCUIApplication, screen: String, into report: inout [String]) {
        sleep(2)
        QA.dismissInterruptions(app)
        QA.shot(self, "\(lang)-\(screen)")
        let p = problems(in: visibleTexts(app))
        if !p.isEmpty {
            report.append("[\(lang)] \(screen): " + p.joined(separator: " | "))
            QA.dump(app, "L10N \(lang) \(screen)")
        }
    }

    func walk() throws {
        continueAfterFailure = true
        let app = QA.launch(lang: lang)
        XCTAssertTrue(QA.moon(app).waitForExistence(timeout: 40), "[\(lang)] 홈이 떠야 한다")
        var report: [String] = []
        check(app, screen: "01-home", into: &report)

        XCTAssertTrue(QA.openLibrary(app), "[\(lang)] 보관함")
        check(app, screen: "02-library", into: &report)

        app.buttons["library.add"].tap()
        XCTAssertTrue(QA.waitHittable(app.buttons["studio.bg.rain"], 15), "[\(lang)] 소리 만들기")
        check(app, screen: "03-studio", into: &report)
        app.buttons["studio.bg.rain"].tap(); sleep(1)
        QA.dismissInterruptions(app)
        if QA.waitHittable(app.buttons["studio.effect.SoftRain"], 10) { app.buttons["studio.effect.SoftRain"].tap() }
        check(app, screen: "04-studio-layer", into: &report)
        let done = app.navigationBars.buttons.element(boundBy: app.navigationBars.buttons.count - 1)
        if done.isHittable { done.tap(); sleep(2); check(app, screen: "05-save-alert", into: &report)
            if app.alerts.firstMatch.exists { app.alerts.buttons.element(boundBy: 0).tap(); sleep(1) } }
        XCTAssertTrue(QA.backToLibrary(app))

        app.buttons["library.settings"].tap(); sleep(2)
        check(app, screen: "06-settings", into: &report)
        app.swipeUp(); check(app, screen: "07-settings-2", into: &report)
        app.swipeUp(); check(app, screen: "08-settings-3", into: &report)
        app.swipeDown(); app.swipeDown()
        XCTAssertTrue(QA.backToLibrary(app))
        app.buttons["library.close"].tap(); sleep(2)

        XCTAssertTrue(QA.openTimer(app), "[\(lang)] 타이머")
        check(app, screen: "09-timer", into: &report)
        app.buttons["segment.alarm"].tap()
        check(app, screen: "10-alarm", into: &report)
        app.buttons["alarm.add"].tap()
        check(app, screen: "11-alarm-edit", into: &report)

        let summary = report.joined(separator: "\n")
        let a = XCTAttachment(string: summary.isEmpty ? "문제 없음" : summary)
        a.name = "l10n-\(lang)"; a.lifetime = .keepAlways; add(a)
        print("=====L10N-REPORT \(lang)=====\n\(summary)\n=====END=====")
        XCTAssertTrue(report.isEmpty, "[\(lang)] 번역 문제:\n\(summary)")
    }
}

final class QALocalizationKoTests: QALocalizationBase {
    override var lang: String { "ko" }
    func testWalkKorean() throws { try walk() }
}

final class QALocalizationEnTests: QALocalizationBase {
    override var lang: String { "en-US" }
    func testWalkEnglish() throws { try walk() }
}
