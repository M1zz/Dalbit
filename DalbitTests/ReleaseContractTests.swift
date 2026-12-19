//
//  ReleaseContractTests.swift
//  DalbitTests
//
//  출시를 막아야 하는 것들 — 계약(DalbitSpec) 감사, 무료 문턱, 업데이트 소식을 누구에게 띄우는가.
//
//  ⚠️ 앱도 DEBUG 로 켤 때마다 같은 감사를 돌린다(DalbitApp.auditContract). 여기 시험은
//     앱을 켜지 않고도, CI 에서도 같은 기준을 지키게 한다.
//

import XCTest
import LeeoKit
@testable import Dalbit

final class ReleaseContractTests: XCTestCase {

    // MARK: - 출시 전 점검

    func testContractIsReleasable() {
        let issues = LeeoPreflight.audit(DalbitSpec.self)
        XCTAssertTrue(issues.isReleasable, "출시 불가 항목: \(issues.errors.map(\.code))")
    }

    /// 무료 사용자가 페이월에 닿을 길(무료 문턱)이 계약에 선언돼 있어야 한다 — 없으면 팔 물건만 있고 살 이유가 없다.
    func testFreeGateIsDeclared() {
        let issues = LeeoPreflight.audit(DalbitSpec.self)
        XCTAssertFalse(issues.contains { $0.code == "gate.noPath" })
        XCTAssertEqual(DalbitSpec.monetization.gate, DalbitSpec.gatePolicy)
        XCTAssertEqual(DalbitSpec.paywall?.gate, DalbitSpec.gatePolicy)
    }

    func testLegalLinksPointToPagesThatExist() {
        // App Store 에 등록한 지원 URL 과 같아야 한다(APPSTORE.md · docs/support.html).
        XCTAssertEqual(DalbitSpec.legal.supportURL.absoluteString, "https://m1zz.github.io/Dalbit/support.html")
        XCTAssertEqual(DalbitSpec.legal.privacyURL.scheme, "https")
        XCTAssertNotNil(DalbitSpec.appStoreID)
    }

    // MARK: - 파는 것 (월 · 연 · 평생)

    /// 월 구독("month")은 기존 구독자와의 계약이라 그대로 남고, 연 · 평생이 같은 프리미엄을 연다.
    func testEveryPlanOpensPremium() throws {
        let paywall = try XCTUnwrap(DalbitSpec.paywall)
        XCTAssertEqual(paywall.productIDs, ["month", "com.leeo.LullabyRecipe.pro.yearly", "com.leeo.LullabyRecipe.pro.lifetime"])
        for id in paywall.productIDs {
            XCTAssertTrue(paywall.entitlementIDs.contains(id), "\(id) 를 사도 프리미엄이 안 열린다")
        }
    }

    /// 팁은 응원일 뿐 — 권한에 섞이면 팁을 낸 사람이 프리미엄이 된다.
    func testTipsNeverOpenPremium() throws {
        let paywall = try XCTUnwrap(DalbitSpec.paywall)
        for tip in DalbitSpec.tipJar.productIDs {
            XCTAssertFalse(paywall.entitlementIDs.contains(tip), "\(tip) 가 권한에 들어 있다")
            XCTAssertFalse(paywall.productIDs.contains(tip))
        }
    }

    /// 새 줄 문구가 모든 언어에 있다 — 빠지면 그 나라에서 키가 그대로 보인다.
    func testPlanStringsAreTranslated() {
        for key in [L.Subscription.monthlyTitle, L.Subscription.buyLifetime] {
            XCTAssertNotEqual(key.localized, key, "\(key) 번역 없음")
        }
    }

    // MARK: - 프리미엄을 여는 것은 App Store 뿐 (지침 3.1.1)

    /// 앱이 받는 코드 입력칸은 없다 — 그 칸의 글이 카탈로그에 남아 있으면 칸도 되살아난 것이다.
    func testNoInAppCodeFieldStringsRemain() {
        let bundle = Bundle(for: CustomSoundViewModel.self)
        let removed = ["subscription.promo_title", "subscription.promo_placeholder", "subscription.promo_apply",
                       "subscription.promo_success", "subscription.promo_invalid"]
        let languages = bundle.localizations.filter { $0 != "Base" }
        XCTAssertGreaterThanOrEqual(languages.count, 24)
        for lang in languages {
            guard let path = bundle.path(forResource: lang, ofType: "lproj"),
                  let lproj = Bundle(path: path) else { continue }
            for key in removed {
                XCTAssertEqual(lproj.localizedString(forKey: key, value: "⛔️", table: nil), "⛔️",
                               "\(lang): 자체 코드 입력칸의 글 \(key) 가 남아 있다")
            }
        }
    }

    /// 예전 고정 코드를 어디에 적어 두어도 프리미엄은 열리지 않는다 — 읽는 것은 날짜뿐이다.
    func testOldCodeStringNeverOpensPremium() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        XCTAssertFalse(SubscriptionManager.hasActiveLegacyPromo(defaults: defaults))
        defaults.set("DALBIT-MOON", forKey: SubscriptionManager.legacyPromoExpiryKey)
        XCTAssertFalse(SubscriptionManager.hasActiveLegacyPromo(defaults: defaults))
    }

    /// 이미 코드를 쓴 사람은 저장된 만료일까지 그대로 프리미엄이고, 그날이 지나면 끝난다.
    func testLegacyPromoExpiryIsHonoredUntilItPasses() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        defaults.set(now.addingTimeInterval(86_400), forKey: SubscriptionManager.legacyPromoExpiryKey)
        XCTAssertTrue(SubscriptionManager.hasActiveLegacyPromo(defaults: defaults, now: now))
        XCTAssertFalse(SubscriptionManager.hasActiveLegacyPromo(defaults: defaults,
                                                                now: now.addingTimeInterval(2 * 86_400)))
    }

    // MARK: - 무료 문턱 (내가 만든 소리 3개)

    func testFreeUserCanCreateUpToThreeSounds() {
        let gate = LeeoGate(policy: DalbitSpec.gatePolicy, hasPro: false, isTrialActive: false)
        let key = DalbitSpec.GateKey.customSound
        XCTAssertTrue(gate.evaluate(key, current: 0).isAllowed)
        XCTAssertTrue(gate.evaluate(key, current: 2).isAllowed)
        guard case .blocked(let reason) = gate.evaluate(key, current: 3) else {
            return XCTFail("4번째 소리는 페이월로 가야 한다")
        }
        XCTAssertEqual(reason.kind, .limitReached(limit: 3))
    }

    func testPremiumIsNeverBlocked() {
        let gate = LeeoGate(policy: DalbitSpec.gatePolicy, hasPro: true, isTrialActive: false)
        XCTAssertTrue(gate.evaluate(DalbitSpec.GateKey.customSound, current: 50).isAllowed)
    }

    @MainActor
    func testFreeLimitMatchesWhatTheLibraryCounterShows() {
        XCTAssertEqual(SubscriptionManager.freeMaxCustomSounds, 3)
    }

    // MARK: - 업데이트 소식

    func testNewcomerNeverSeesWhatsNewButIsMarked() {
        XCTAssertEqual(WhatsNewGate.decide(hasCompletedOnboarding: false, lastSeenVersion: ""),
                       .markSeenSilently)
    }

    func testReturningUserSeesWhatsNewOnce() {
        XCTAssertEqual(WhatsNewGate.decide(hasCompletedOnboarding: true, lastSeenVersion: "4.1.0",
                                           currentVersion: "4.1.1"), .show)
        XCTAssertEqual(WhatsNewGate.decide(hasCompletedOnboarding: true, lastSeenVersion: "4.1.1",
                                           currentVersion: "4.1.1"), .nothing)
    }

    func testWhatsNewItemsAreTranslatedInEveryLanguage() {
        let bundle = Bundle(for: CustomSoundViewModel.self)
        for lang in ["ko", "en", "ja"] {
            guard let path = bundle.path(forResource: lang, ofType: "lproj"),
                  let lproj = Bundle(path: path) else {
                return XCTFail("\(lang).lproj 가 번들에 없다")
            }
            for item in WhatsNewContent.items {
                for key in [item.titleKey, item.detailKey] {
                    let value = lproj.localizedString(forKey: key, value: "⛔️", table: nil)
                    XCTAssertNotEqual(value, "⛔️", "\(lang): \(key) 번역 없음")
                    XCTAssertNotEqual(value, key, "\(lang): \(key) 번역 없음")
                }
            }
        }
    }

    /// 소리 만들기의 배경 칸은 세 줄 · 글자 70% 까지 줄인다. 가장 좁은 아이폰(375pt)에서도 이름이 잘리면 안 된다 —
    /// 'Space Cinematic I · II · III' 가 모두 'Space Cine…' 로 보여 구분되지 않았다(QA 2026-12-16).
    func testBackgroundNamesFitTheStudioTile() throws {
        let tile = (375 - DS.Spacing.screen * 2 - DS.Spacing.sm) / 2
        let width = tile - DS.Spacing.sm * 2 - 40 - DS.Spacing.sm
        let base = UIFont.systemFont(ofSize: 17 * 0.7, weight: .semibold)
        let font = UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 0)
        let bundle = Bundle(for: CustomSoundViewModel.self)
        let keys = [L.PresetSpace.Cinematic.name, L.PresetSpace.Cinematic2.name, L.PresetSpace.Cinematic3.name,
                    L.PresetSpace.Ambient1.name, L.PresetSpace.Ambient2.name, L.PresetSpace.Ambient3.name,
                    L.PresetSpace.Drift.name, L.PresetSpace.Shuttle.name, L.Background.meditation]
        for lang in bundle.localizations where lang != "Base" {
            let lproj = try XCTUnwrap(bundle.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)))
            for key in keys {
                let name = lproj.localizedString(forKey: key, value: nil, table: nil)
                let height = (name as NSString).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil).height
                XCTAssertLessThanOrEqual(height, font.lineHeight * 3 + 1, "\(lang): '\(name)' 이 세 줄을 넘는다")
            }
        }
    }

    // MARK: - 지역 맞춤 표기

    func testAlarmTimeFollowsLocaleClock() {
        let alarm = AlarmItem(hour: 7, minute: 5)
        XCTAssertTrue(alarm.timeText.contains("05"), "분은 두 자리: \(alarm.timeText)")
        XCTAssertTrue(alarm.timeText.contains("7"), alarm.timeText)
    }
}

// MARK: - Siri

/// Siri 가 이름으로 부르는 소리 · 수면 타이머 분
final class SiriSoundTests: XCTestCase {

    /// Siri 가 고를 수 있는 기본 소리는 모두 실제로 틀 수 있는 소리로 바뀐다 (아니면 "그 소리를 찾지 못했어요")
    func testEveryPresetEntityIsPlayable() {
        let presets = DalbitSoundEntity.all().filter { $0.id.hasPrefix("preset:") }
        XCTAssertEqual(presets.count, PresetSound.allPresets.count)
        for entity in presets {
            XCTAssertNotNil(entity.sound(), entity.id)
            XCTAssertFalse(entity.title.isEmpty, entity.id)
        }
    }

    /// Siri 로 건 분은 타이머 화면의 시 · 분 칸에 그대로 들어간다 (90분 = 1시간 30분)
    @MainActor
    func testTimerMinutesSplitIntoHoursAndMinutes() {
        let timer = TimerManager(viewModel: CustomSoundViewModel())
        timer.start(minutes: 90)
        defer { timer.textTimer?.invalidate() }
        XCTAssertEqual(timer.selectedTimeIndexHours, 1)
        XCTAssertEqual(timer.selectedTimeIndexMinutes, 30)
        XCTAssertEqual(timer.remainingSeconds, 90 * 60)
        XCTAssertTrue(DalbitPlayback.minutes.contains(720))
        XCTAssertFalse(DalbitPlayback.minutes.contains(0))
    }
}
