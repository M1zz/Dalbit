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

    // MARK: - 무료 문턱 (내가 만든 소리 10개)

    func testFreeUserCanCreateUpToTenSounds() {
        let gate = LeeoGate(policy: DalbitSpec.gatePolicy, hasPro: false, isTrialActive: false)
        let key = DalbitSpec.GateKey.customSound
        XCTAssertTrue(gate.evaluate(key, current: 0).isAllowed)
        // 예전 한도(3개)에서 막히던 사람이 이제는 막히지 않는다 — 한도는 풀기만 한다.
        XCTAssertTrue(gate.evaluate(key, current: 3).isAllowed)
        XCTAssertTrue(gate.evaluate(key, current: 9).isAllowed)
        guard case .blocked(let reason) = gate.evaluate(key, current: 10) else {
            return XCTFail("11번째 소리는 페이월로 가야 한다")
        }
        XCTAssertEqual(reason.kind, .limitReached(limit: 10))
    }

    func testPremiumIsNeverBlocked() {
        let gate = LeeoGate(policy: DalbitSpec.gatePolicy, hasPro: true, isTrialActive: false)
        XCTAssertTrue(gate.evaluate(DalbitSpec.GateKey.customSound, current: 50).isAllowed)
    }

    @MainActor
    func testFreeLimitMatchesWhatTheLibraryCounterShows() {
        XCTAssertEqual(SubscriptionManager.freeMaxCustomSounds, 10)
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

// MARK: - 찾고 · 고치고 · 꺼내 쓰기

/// 이 앱이 하는 일 — 나에게 맞는 소리를 찾아 저장하고 쉽게 꺼내 쓴다 — 가 지켜지는지.
@MainActor final class LibraryTests: XCTestCase {
    private var savedSounds: [CustomSound] = []
    private var savedLast = CustomSound()

    override func setUp() async throws {
        savedSounds = UserDefaultsManager.shared.customSounds
        savedLast = UserDefaultsManager.shared.lastPlayedSound
    }

    override func tearDown() async throws {
        UserDefaultsManager.shared.customSounds = savedSounds
        UserDefaultsManager.shared.lastPlayedSound = savedLast
    }

    /// 보관함은 꺼내 쓸 것이 위에 온다: 즐겨찾기 → 내가 만든 소리 → 최근 들은 기본 소리 → 나머지. 한 소리는 한 번만.
    func testLibraryPutsWhatIUseOnTop() {
        let player = CustomSoundViewModel()
        let presetOld = CustomSound(title: "기본 가", isPreset: true)
        let presetHeard = CustomSound(title: "기본 나", isPreset: true, lastPlayed: Date())
        let mine = CustomSound(title: "내 소리")
        let favorite = CustomSound(title: "아끼는 기본 소리", isFavorite: true, isPreset: true)
        player.customSounds = [presetOld, presetHeard, mine, favorite]

        let sections = player.librarySections
        XCTAssertEqual(Array(sections.map(\.id).prefix(3)), ["favorites", LibrarySection.mineID, "recent"])
        XCTAssertEqual(sections[0].sounds.map(\.id), [favorite.id])
        XCTAssertEqual(sections[1].sounds.map(\.id), [mine.id])
        XCTAssertEqual(sections[2].sounds.map(\.id), [presetHeard.id])
        let all = sections.flatMap(\.sounds).map(\.id)
        XCTAssertEqual(all.count, 4)
        XCTAssertEqual(Set(all).count, 4)
        // 달을 굴리는 순서도 내 것이 먼저다.
        XCTAssertEqual(Array(player.playOrder.map(\.id).prefix(2)), [favorite.id, mine.id])
    }

    /// 저장한 소리를 고치면 같은 소리가 바뀐다 — 겹친 소리와 배경까지. 즐겨찾기는 그대로다.
    func testEditingKeepsTheSameSoundAndItsLayers() {
        let player = CustomSoundViewModel()
        let original = CustomSound(title: "비 오는 밤", category: .Rain, filter: .SoftRain, isFavorite: true)
        player.customSounds = [original]
        player.selectedSound = original

        let layers = [CustomSound.SoundLayer(category: .Rain, filter: .SoftRain),
                      CustomSound.SoundLayer(category: .Bird, filter: .Owl)]
        let edited = CustomSound(title: "비와 부엉이", category: .Rain, filter: .SoftRain,
                                 backgroundSound: BackgroundSound.piano.rawValue, backgroundVolume: 0.3,
                                 soundLayers: layers)
        player.replace(original, with: edited)

        XCTAssertEqual(player.customSounds.count, 1)
        let saved = player.customSounds[0]
        XCTAssertEqual(saved.id, original.id)
        XCTAssertTrue(saved.isFavorite)
        XCTAssertEqual(saved.title, "비와 부엉이")
        XCTAssertEqual(saved.soundLayers?.map(\.filter), [.SoftRain, .Owl])
        XCTAssertEqual(saved.backgroundSound, BackgroundSound.piano.rawValue)
        // 달이 쥔 복사본도 새 내용이어야 고친 소리가 나온다.
        XCTAssertEqual(player.selectedSound?.soundLayers?.count, 2)
        XCTAssertEqual(UserDefaultsManager.shared.customSounds.first?.title, "비와 부엉이")
    }

    /// 들은 소리가 "마지막에 듣던 소리"로 남아 다음에 켤 때 그 소리로 시작한다. 저장 전 미리듣기는 남지 않는다.
    func testLastHeardSoundIsWhereTheAppStartsNextTime() {
        let player = CustomSoundViewModel()
        let first = CustomSound(title: "첫 소리", backgroundSound: BackgroundSound.space.rawValue, backgroundVolume: 0.1)
        let mine = CustomSound(title: "내 소리", backgroundSound: BackgroundSound.rain.rawValue, backgroundVolume: 0.1)
        player.customSounds = [first, mine]

        player.play(with: mine)
        player.play(with: CustomSound(title: "Preview", backgroundSound: BackgroundSound.rain.rawValue,
                                      backgroundVolume: 0.1))
        player.stopSound()

        XCTAssertEqual(player.lastSound.id, mine.id)
        XCTAssertEqual(CustomSoundViewModel().lastSound.id, mine.id)
    }

    /// 배경음만 듣다가 같은 배경 위에 효과음을 둘 이상 겹쳐도 앱이 죽지 않는다 — 소리 만들기의 가장 흔한 순서다.
    /// (엔진이 켜질 때 입력 없는 환경 노드의 출력을 빼 버려서, 거기 레이어를 붙여 틀면 예외로 죽었다.)
    func testLayeringOverAPlayingBackgroundDoesNotCrash() {
        let audio = AudioEngineManager.shared
        // '효과음 끄기' 는 기기에 남는 설정이다 — 앞선 화면 시험이 켜 두었으면 효과음이 아예 안 겹친다.
        let wasMuted = audio.effectsMuted
        audio.effectsMuted = false
        defer {
            audio.stopAll()
            audio.effectsMuted = wasMuted
        }
        let rain = BackgroundSound.rain.rawValue
        audio.play(with: CustomSound(title: "Preview", backgroundSound: rain, backgroundVolume: 0.1))
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        audio.play(with: CustomSound(title: "Preview", category: .Rain, filter: .SoftRain,
                                     backgroundSound: rain, backgroundVolume: 0.1,
                                     soundLayers: [.init(category: .Rain, filter: .SoftRain),
                                                   .init(category: .Bird, filter: .Owl)]))
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(audio.getLayerCount(), 2)
    }
}

// MARK: - 친구에게 권하기 · 한 번에 만들기

@MainActor
final class InviteAndMoodTests: XCTestCase {

    /// 보낸 소리가 링크를 거쳐 그대로 돌아온다 — 겹친 소리 · 배경 · 이름.
    func testInviteLinkCarriesTheMix() throws {
        let viewModel = CustomSoundViewModel()
        let mine = CustomSound(title: "비와 부엉이", category: .Bird, backgroundSound: BackgroundSound.rain.rawValue,
                               backgroundVolume: 0.4,
                               soundLayers: [.init(category: .Bird, filter: .Owl), .init(category: .WaterDrop, filter: .Cave)])
        let url = viewModel.invite(for: mine).url
        XCTAssertEqual(url.host, "appclip.apple.com")

        let received = try XCTUnwrap(ClipInvite(url: url).flatMap(viewModel.customSound(from:)))
        XCTAssertEqual(received.title, "비와 부엉이")
        XCTAssertEqual(received.backgroundSound, BackgroundSound.rain.rawValue)
        XCTAssertEqual(received.soundLayers?.map(\.filter), [.Owl, .Cave])
    }

    /// 모르는 소리 이름 · 남의 주소는 버린다.
    func testInviteIgnoresWhatItDoesNotKnow() {
        let viewModel = CustomSoundViewModel()
        XCTAssertNil(ClipInvite(url: URL(string: "https://example.com/id?p=x&l=Bird.Owl")))
        let odd = ClipInvite(url: URL(string: "https://appclip.apple.com/id?p=com.leeo.LullabyRecipe.Clip&l=Nope.Nothing,Bird.Owl"))
        XCTAssertEqual(odd.flatMap(viewModel.customSound(from:))?.soundLayers?.map(\.filter), [.Owl])
        let empty = ClipInvite(url: URL(string: "https://appclip.apple.com/id?p=com.leeo.LullabyRecipe.Clip"))
        XCTAssertNil(empty.flatMap(viewModel.customSound(from:)))
    }

    /// 앱 클립에 담는 소리는 모두 앱이 아는 소리이고 파일이 있다.
    func testClipKitSoundsExist() {
        for name in ClipInvite.kit {
            let parts = name.split(separator: ".").map(String.init)
            XCTAssertNotNil(SoundCategory(rawValue: parts[0]), name)
            XCTAssertNotNil(AudioFilter(rawValue: parts[1]), name)
            XCTAssertNotNil(Bundle.main.url(forResource: parts[1], withExtension: "mp3"), name)
        }
    }

    /// 한 번에 만들기: 어느 분위기를 눌러도 틀 것이 나오고, 그 소리는 모두 실제로 있다.
    func testEveryMoodRollsAPlayableMix() {
        let viewModel = CustomSoundViewModel()
        for mood in StudioMood.all {
            for filter in mood.base + mood.extras {
                XCTAssertTrue(viewModel.filterDictionary.values.contains { $0.contains(filter) }, "\(mood.id) \(filter)")
                XCTAssertNotNil(Bundle.main.url(forResource: filter.rawValue, withExtension: "mp3"), "\(mood.id) \(filter)")
            }
            for _ in 0..<20 {
                let pick = mood.roll()
                XCTAssertFalse(pick.filters.isEmpty, mood.id)
                XCTAssertEqual(Set(pick.filters).count, pick.filters.count, mood.id)
                XCTAssertEqual(pick.background == nil, mood.backgrounds.isEmpty, mood.id)
            }
        }
    }
}

// MARK: - 귀에 거슬릴 때

final class StudioFixTests: XCTestCase {
    private func layer(_ filter: AudioFilter, volume: Float = 0.7) -> StudioLayer {
        StudioLayer(filter: filter, category: .Bird, variation: AudioVariation(volume: volume, interval: 1.0))
    }

    func testLoosenMakesItLessRegularButStaysInRange() {
        var layers = [layer(.Owl)]
        XCTAssertEqual(layers[0].variation.intervalVariation, 0)
        for _ in 0..<10 { layers = StudioFix.loosen(layers) }
        XCTAssertEqual(layers[0].variation.intervalVariation, 0.9, accuracy: 0.001)
        XCTAssertLessThanOrEqual(layers[0].variation.volumeVariation, 0.3)
        XCTAssertLessThanOrEqual(layers[0].variation.pitchVariation, 1.2)
    }

    func testTameTurnsDownOnlyTheLoudest() {
        let quiet = StudioFix.tame([layer(.Owl, volume: 0.9), layer(.Cuckoo, volume: 0.4)], background: 0.3)
        XCTAssertEqual(quiet.layers[0].variation.volume, 0.675, accuracy: 0.001)
        XCTAssertEqual(quiet.layers[1].variation.volume, 0.4)
        XCTAssertEqual(quiet.background, 0.3)

        let loudBackground = StudioFix.tame([layer(.Owl, volume: 0.5)], background: 0.8)
        XCTAssertEqual(loudBackground.background ?? 0, 0.6, accuracy: 0.001)
        XCTAssertEqual(loudBackground.layers[0].variation.volume, 0.5)
    }

    func testShiftStopsAtAnOctave() {
        var layers = [layer(.Owl)]
        for _ in 0..<10 { layers = StudioFix.shift(layers, by: -2) }
        XCTAssertEqual(layers[0].variation.pitch, -12)
    }

    func testSwapPicksASiblingNotAlreadyUsedAndKeepsMySettings() {
        let mine = [layer(.Owl, volume: 0.33), layer(.Cuckoo)]
        let swapped = StudioFix.swap(mine, at: 0, siblings: [.Bird, .Owl, .Cuckoo, .Woodpecker])
        XCTAssertEqual(swapped?.map(\.filter), [.Woodpecker, .Cuckoo])
        XCTAssertEqual(swapped?[0].variation.volume, 0.33)
        XCTAssertNil(StudioFix.swap(mine, at: 0, siblings: [.Owl, .Cuckoo]))
    }
}
