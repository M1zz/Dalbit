//
//  DalbitApp.swift
//  Dalbit
//
//  Created by hyunho lee on 2022/05/22.
//

import SwiftUI
import TipKit
import LeeoKit
import UserNotifications

@main
struct DalbitApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor var delegate: AppDelegate
    @StateObject private var appState = AppState()
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = CustomSoundViewModel.shared
    @StateObject private var subscriptionManager = SubscriptionManager()

    init() {
        // 백업 금고: 예약된 복원 · 업데이트 직전 백업을 저장소가 열리기 전에 한다
        LeeoVault.start(DalbitSpec.self)

        // 크래시 루프 가드 — 직전 실행들이 연달아 죽었으면 이번엔 세이프 모드(2D 달)로 연다.
        // 무엇보다 먼저 판단해야 화면이 그려지기 전에 무거운 경로를 피할 수 있다.
        LaunchSafety.begin()

        #if DEBUG
        // 출시 전 점검 — 계약(DalbitSpec)이 출시할 수 없는 상태면 개발 중에 바로 알아챈다.
        // (부트스트랩을 쓰지 않고 각 장치를 손으로 켜는 앱이라 감사도 여기서 직접 부른다.)
        Self.auditContract()
        #endif

        // UI 시험은 팁 말풍선이 화면을 가리지 않은 상태에서 흐름을 확인한다.
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            Tips.hideAllTipsForTesting()
        }

        // TipKit 초기화 (효과음 끄기 안내 등)
        try? Tips.configure([
            .displayFrequency(.immediate),
            .datastoreLocation(.applicationDefault)
        ])

        // ⚠️ 청취 세션 원장을 실행 아주 이른 시점에 깨운다 — 지난 실행이 재생 중에 끝났다면
        //    (사람이 잠들면 앱을 끄지 않으므로 흔한 일이다) 여기서 그 세션이 마감된다.
        _ = ListeningTracker.shared

        // 원격 킬스위치를 먼저 새로 받는다 — 이번 실행에 바로 반영되진 않지만(캐시가
        // 채워지는 건 응답 뒤다) 다음 경로부터는 대시보드에서 내린 값이 적용된다.
        UsageReportingService.refreshRemoteFlags()

        // 크래시·멈춤 진단(MetricKit) 구독. 구독만 하고 즉시 반환하므로 런치 비용이 없다.
        // ⚠️ 페이로드는 iOS 가 하루 한 번꼴로 묶어서 준다 — 방금 난 크래시는 바로 안 올라온다.
        LeeoDiagnostics.shared.start(spec: DalbitSpec.self) {
            LeeoRemoteFlags.isEnabled(DalbitFlag.diagnosticsEnabled)
        }

        // 설치 스냅샷 갱신. "사람이 앱을 열었다"는 신호는 여기 두지 않는다 —
        // 알람·백그라운드 오디오로 깨어난 경우에도 이 경로는 돌기 때문이다.
        UsageReportingService.reportProcessStart()

        #if os(iOS)
        // 정한 잠잘 시간 알림을 누르면 마지막 소리를 튼다 (→ ComebackReminder.swift).
        UNUserNotificationCenter.current().delegate = ComebackReminderDelegate.shared
        // 위젯의 달을 누르면 앱에서 달을 누른 것과 같다 (→ MoonState.swift).
        TapMoonIntent.tap = {
            let player = CustomSoundViewModel.shared
            if player.isPlaying { player.stopSound() } else { DalbitPlayback.play(player.selectedSound ?? player.lastSound, minutes: nil) }
        }
        CustomSoundViewModel.shared.refreshWidget()
        #endif

        #if os(macOS)
        // 맥은 메뉴 막대가 먼저 열린다 — 아이폰 홈 화면이 하던 소리 목록 준비를 여기서 한다.
        CustomSoundViewModel.shared.loadPresetSounds()
        CustomSoundViewModel.shared.loadSound()
        #endif
    }

    var body: some Scene {
        #if os(macOS)
        macScenes
        #else
        phoneScene
        #endif
    }

    #if os(macOS)
    /// 맥: 메뉴 막대가 주인공이다. 일하면서 저장해 둔 소리를 골라 켜고 끄고 음량을 맞춘다.
    /// 큰 창은 소리를 새로 만들거나 둘러볼 때 연다(앱을 켤 때도 한 번 뜬다).
    @SceneBuilder private var macScenes: some Scene {
        // 큰 창을 맨 앞에 둔다 — 독 아이콘이 있는 앱이라, 켜거나 독을 눌렀을 때 아무것도 안 뜨면 고장 난 것처럼 보였다.
        // 앞의 창 장면은 SwiftUI 가 켤 때 열고, 창이 없을 때 독을 누르면 다시 연다.
        Window(L.App.name.localized, id: MacMainWindow.id) {
            MacMainWindow()
                .environmentObject(viewModel)
                .environmentObject(subscriptionManager)
                .leeoSatisfactionCheck(DalbitSpec.self)
                .leeoFeedbackReplyNotice(DalbitSpec.self)
                .leeoPaywallLink { SubscriptionView(entry: .link).environmentObject(subscriptionManager) }
                .leeoCelebrations(appName: Bundle.main.localizedInfoDictionary?["CFBundleDisplayName"] as? String
                                  ?? DalbitSpec.appName)
        }
        .defaultSize(width: 900, height: 620)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { UsageReportingService.reportForegroundOpen() }
            if phase == .active || phase == .background { Task { await DalbitSoundEntity.reindex() } }
        }

        MenuBarExtra {
            MacMenuBarView()
                .environmentObject(viewModel)
                .environmentObject(subscriptionManager)
        } label: {
            Image(systemName: viewModel.isPlaying ? "moon.stars.fill" : "moon.stars")
                #if DEBUG
                .modifier(MacShotScene())
                #endif
        }
        .menuBarExtraStyle(.window)

        #if DEBUG
        // 스크린샷 장면에서 메뉴 막대 판을 보통 창에 띄워 찍는다 (→ scripts/capture_mac_screenshots.sh)
        Window(L.App.name.localized, id: MacShotScene.panelID) {
            MacMenuBarView()
                .environmentObject(viewModel)
                .environmentObject(subscriptionManager)
        }
        .windowResizability(.contentSize)
        #endif

    }
    #else
    private var phoneScene: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(appState)
                .environmentObject(viewModel)
                .environmentObject(subscriptionManager)
                // 사용량이 쌓이면 "즐겁게 쓰고 계신가요?" → 만족 시 리뷰 / 아쉬움 시 피드백
                .leeoSatisfactionCheck(DalbitSpec.self)
                // 개발자가 보낸 의견에 답장하면, 앱이 앞으로 올 때 답장을 시트로 보여 준다 (LeeoKit).
                .leeoFeedbackReplyNotice(DalbitSpec.self)
                // App Store 이벤트 링크(<번들 ID>://paywall)로 열리면 요금제를 띄운다 (LeeoKit).
                .leeoPaywallLink { SubscriptionView(entry: .link).environmentObject(subscriptionManager) }
                // 다른 앱(걱정주차장 · 불타는내인생)이 잠들기 직전에 넘기면 소리를 튼다.
                .onOpenURL { viewModel.handoff($0) }
                // 친구가 보낸 링크 — 앱이 깔려 있으면 앱 클립 대신 여기로 온다 (→ ClipInvite.swift).
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { viewModel.open(ClipInvite(url: $0.webpageURL)) }
                // 아이폰 듀오: 접힘을 재서 아래로 흘리고, 시트 · 알림창이 접힌 선을 비킨다 (LeeoKit Fold)
                .foldAware()
                // 유료가 되면 축하, 모든 사용자에게 한 번 감사 (LeeoKit). 이름은 그 언어의 홈 화면 이름.
                .leeoCelebrations(appName: Bundle.main.localizedInfoDictionary?["CFBundleDisplayName"] as? String
                                  ?? DalbitSpec.appName)
        }
        .onChange(of: scenePhase) { _, phase in
            // 사람이 실제로 앞으로 가져온 순간만 활동으로 센다(콜드 런치 + 백그라운드 복귀).
            // 실행 횟수는 프로세스당 1회로 UsageReportingService 가 눌러 준다.
            if phase == .active { UsageReportingService.reportForegroundOpen() }
            // Siri · Spotlight 가 내가 만든 소리를 이름으로 찾게 다시 색인한다.
            if phase == .active || phase == .background { Task { await DalbitSoundEntity.reindex() } }
            // 잠잘 시간 알림의 본문을 마지막으로 들은 소리로 다시 쓴다.
            if phase == .background { ComebackReminder.refresh() }
        }
    }
    #endif

    #if DEBUG
    /// 계약 감사. 오류(출시 불가)는 개발 중 즉시 멈춰 세우고, 경고는 로그로 남긴다.
    /// 같은 감사를 DalbitTests 의 `testContractIsReleasable` 이 시험에서도 지킨다.
    private static func auditContract() {
        let issues = LeeoPreflight.audit(DalbitSpec.self)
        for issue in issues where issue.severity != .info {
            Log.launch.caution("[LeeoPreflight] \(issue.code) — \(issue.message)")
        }
        assert(issues.isReleasable,
               "DalbitSpec 이 출시 전 점검을 통과하지 못했다: \(issues.errors.map(\.code))")
    }
    #endif
}
