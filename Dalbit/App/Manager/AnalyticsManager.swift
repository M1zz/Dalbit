//
//  AnalyticsManager.swift
//  Dalbit
//
//  앱 전역 이벤트/화면/사용자 속성 로깅 래퍼.
//
//  NOTE: 과거에는 Firebase Analytics로 전송했으나, 외부 SDK 의존성과
//  개인정보 수집을 없애기 위해 제거했다(2026-08-19). 현재는 디버그 빌드에서
//  os_log로만 남기고 외부로 아무것도 보내지 않는다.
//  다시 분석 도구를 붙일 경우 이 파일의 3개 메서드 본문만 교체하면 되고,
//  호출부(ViewModel/Manager/View)는 손댈 필요가 없다.
//

import Foundation
import SwiftUI
import os

/// 앱에서 추적하는 커스텀 이벤트 정의.
/// 이벤트 이름은 영문 소문자+언더스코어, 40자 이내 규칙을 따른다.
enum AnalyticsEvent {
    case soundPlay(title: String, isLayered: Bool)
    case soundStop
    case soundSave(layerCount: Int, hasBackground: Bool)
    case soundDelete
    case timerStart(minutes: Int)
    case timerCancel
    case subscriptionView
    case subscriptionPurchase(productId: String)
    case promoRedeem

    var name: String {
        switch self {
        case .soundPlay: return "sound_play"
        case .soundStop: return "sound_stop"
        case .soundSave: return "sound_save"
        case .soundDelete: return "sound_delete"
        case .timerStart: return "timer_start"
        case .timerCancel: return "timer_cancel"
        case .subscriptionView: return "subscription_view"
        case .subscriptionPurchase: return "subscription_purchase"
        case .promoRedeem: return "promo_redeem"
        }
    }

    var parameters: [String: Any]? {
        switch self {
        case let .soundPlay(title, isLayered):
            return ["sound_title": title, "is_layered": isLayered]
        case let .soundSave(layerCount, hasBackground):
            return ["layer_count": layerCount, "has_background": hasBackground]
        case let .timerStart(minutes):
            return ["minutes": minutes]
        case let .subscriptionPurchase(productId):
            return ["product_id": productId]
        case .soundStop, .soundDelete, .timerCancel, .subscriptionView, .promoRedeem:
            return nil
        }
    }
}

/// 이벤트 로깅 싱글톤. 외부 전송 없음(로컬 로그 전용).
final class AnalyticsManager {
    static let shared = AnalyticsManager()

#if DEBUG
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Dalbit",
                                category: "Analytics")
#endif

    private init() {}

    /// 커스텀 이벤트 로깅
    func log(_ event: AnalyticsEvent) {
#if DEBUG
        logger.debug("event=\(event.name, privacy: .public) params=\(String(describing: event.parameters), privacy: .public)")
#endif
    }

    /// 화면 조회 로깅
    func logScreen(_ screenName: String, screenClass: String? = nil) {
#if DEBUG
        logger.debug("screen_view=\(screenName, privacy: .public) class=\(screenClass ?? screenName, privacy: .public)")
#endif
    }

    /// 사용자 속성 설정 (예: 구독 여부)
    func setUserProperty(_ value: String?, forName name: String) {
#if DEBUG
        logger.debug("user_property \(name, privacy: .public)=\(value ?? "nil", privacy: .public)")
#endif
    }
}

// MARK: - SwiftUI 화면 추적

private struct ScreenTrackingModifier: ViewModifier {
    let screenName: String

    func body(content: Content) -> some View {
        content.onAppear {
            AnalyticsManager.shared.logScreen(screenName)
        }
    }
}

extension View {
    /// 화면이 나타날 때 screen_view 이벤트를 로깅한다.
    func trackScreen(_ name: String) -> some View {
        modifier(ScreenTrackingModifier(screenName: name))
    }
}
