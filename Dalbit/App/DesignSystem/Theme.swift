//
//  Theme.swift
//  Dalbit
//
//  고요한 미니멀(Calm Minimal) 디자인 시스템의 기반 토큰.
//  색상 · 간격 · 라운드 · 그림자 · 타이포그래피를 한 곳에서 관리한다.
//  라이트/다크 모드에 모두 대응한다.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// MARK: - Design System Namespace

enum DS {

    // MARK: Spacing (8pt 그리드 기반)
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 40
        /// 화면 좌우 표준 여백 (넉넉하게)
        static let screen: CGFloat = 24
    }

    // MARK: Corner Radius (큰 둥근 모서리)
    enum Radius {
        static let sm: CGFloat = 12
        static let md: CGFloat = 18
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let pill: CGFloat = 999
    }

    // MARK: Colors (라이트/다크 적응형, 부드러운 파스텔)
    enum Colors {
        /// 화면 기본 배경
        static let background = Color(light: 0xF6F5FB, dark: 0x121019)
        /// 배경 위 살짝 변주된 그라데이션 끝색
        static let backgroundAlt = Color(light: 0xEFEDF8, dark: 0x171426)
        /// 카드/표면
        static let surface = Color(light: 0xFFFFFF, dark: 0x1E1B2C)
        /// 한 단계 더 올라온 표면
        static let surfaceElevated = Color(light: 0xFFFFFF, dark: 0x262236)
        /// 은은하게 눌린 표면 (입력창, 칩 비선택 등)
        static let surfaceSunken = Color(light: 0xEDEBF6, dark: 0x201D30)

        /// 포인트 컬러 '달빛' — 부드러운 라벤더/페리윙클.
        /// 에셋(Moonlight)이 라이트·다크·대비 증가 네 모양을 가진다. 배경·표면 위 글자 4.5:1, 대비 증가 7:1 이상.
        static let accent = Color("Moonlight")
        /// 포인트의 옅은 배경
        static let accentSoft = Color(light: 0xECEAFB, dark: 0x2B2742)
        /// 보조 포인트 '등불' — 따뜻한 살구빛(프리미엄 왕관 · 즐겨찾기). 에셋 Lamplight.
        static let warm = Color("Lamplight")

        /// **채워진 면 위에 흰 글씨를 올릴 때 쓰는 진한 포인트.**
        ///
        /// ⚠️ `accent` 를 그대로 채우면 안 된다 — 다크 모드의 accent(0xA8A4F2)는 밝은
        ///    라벤더라 흰 글씨와의 명도 대비가 2.2:1 밖에 안 나온다(WCAG AA 4.5:1 미달).
        ///    큰 파스텔 덩어리가 우주 배경 위에 얹히면 값싸 보이기도 한다.
        ///    아래 두 색은 흰 글씨 기준 4.8:1 이상을 확보한다.
        ///    대비 증가에서는 7:1 이상이 되도록 더 짙어진다(에셋 MoonFillTop · MoonFillBottom).
        static let accentFillTop = Color("MoonFillTop")
        static let accentFillBottom = Color("MoonFillBottom")

        /// 채워진 포인트 면. 위→아래로 살짝 어두워져 평평한 판때기로 보이지 않게 한다.
        static var accentFill: LinearGradient {
            LinearGradient(colors: [accentFillTop, accentFillBottom],
                           startPoint: .top, endPoint: .bottom)
        }

        /// 유리 표면 위에 얹는 머리카락 굵기 테두리.
        /// 위쪽이 밝고 아래쪽이 사라져 빛을 위에서 받는 것처럼 보인다.
        static var glassStroke: LinearGradient {
            LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.06)],
                           startPoint: .top, endPoint: .bottom)
        }

        /// 텍스트
        static let textPrimary = Color(light: 0x1B1A2E, dark: 0xF3F2FA)
        /// 보조·흐린 글씨는 '대비 증가'를 켜면 한 단계 진해진다 — 우주 배경 위 흐린 글씨가
        /// 저시력 사용자에게는 아예 안 읽히기 때문이다.
        static let textSecondary = Color(light: 0x6A6880, dark: 0xAFADC2,
                                         lightHighContrast: 0x45435A, darkHighContrast: 0xD6D4E6)
        /// 다크 값은 표면(surface) 위에서도 4.5:1 을 넘기도록 잡았다(예전 0x726F86 은 3.5:1).
        static let textTertiary = Color(light: 0x9B99AD, dark: 0x8E8BA3,
                                        lightHighContrast: 0x5E5C73, darkHighContrast: 0xB4B1C9)
        /// 포인트 위에 올라가는 텍스트
        static let onAccent = Color.white

        /// 구분선/테두리
        static let separator = Color(light: 0xE7E5F1, dark: 0x322E46,
                                     lightHighContrast: 0xA9A6BD, darkHighContrast: 0x6E6987)

        /// 상태색
        /// '새잎' — 잘 됐어요 · 새소리 · 명상. 에셋 Leaf.
        static let success = Color("Leaf")
        /// '불씨' — 지우기 · 오류. 에셋 Ember.
        static let danger = Color("Ember")
        /// '새벽안개' — 빗소리 카테고리. 에셋 Mist.
        static let mist = Color("Mist")
    }

    // MARK: Shadow
    struct Shadow {
        let color: Color
        let radius: CGFloat
        let y: CGFloat

        /// 카드용 부드러운 그림자
        static let card = Shadow(color: Color.black.opacity(0.06), radius: 18, y: 8)
        /// 떠 있는 버튼/플레이어용
        static let floating = Shadow(color: Color.black.opacity(0.10), radius: 24, y: 12)
    }

    // MARK: Typography (SF Rounded, Dynamic Type 대응)
    enum Font {
        static func largeTitle() -> SwiftUI.Font { .system(.largeTitle, design: .rounded).weight(.bold) }
        static func title() -> SwiftUI.Font { .system(.title2, design: .rounded).weight(.bold) }
        static func headline() -> SwiftUI.Font { .system(.headline, design: .rounded).weight(.semibold) }
        static func body() -> SwiftUI.Font { .system(.body, design: .rounded) }
        static func callout() -> SwiftUI.Font { .system(.callout, design: .rounded) }
        static func subhead() -> SwiftUI.Font { .system(.subheadline, design: .rounded) }
        static func caption() -> SwiftUI.Font { .system(.caption, design: .rounded) }
    }
}

// MARK: - Adaptive Color Helper

extension Color {
    /// 라이트/다크 모드용 16진수 색상으로 적응형 컬러 생성
    init(light: UInt, dark: UInt) {
        self.init(light: light, dark: dark, lightHighContrast: light, darkHighContrast: dark)
    }

    /// 손쉬운 사용 ▸ '대비 증가'(`accessibilityContrast == .high`)일 때 쓸 진한 색까지 받는 적응형 컬러.
    init(light: UInt, dark: UInt, lightHighContrast: UInt, darkHighContrast: UInt) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { trait in
            let high = trait.accessibilityContrast == .high
            if trait.userInterfaceStyle == .dark {
                return UIColor(rgb: high ? darkHighContrast : dark)
            }
            return UIColor(rgb: high ? lightHighContrast : light)
        })
        #else
        // 맥: 외관(다크·대비 증가)을 NSAppearance 가 알려 준다.
        self.init(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua,
                                                    .accessibilityHighContrastAqua,
                                                    .accessibilityHighContrastDarkAqua])
            switch match {
            case .darkAqua: return NSColor(rgb: dark)
            case .accessibilityHighContrastDarkAqua: return NSColor(rgb: darkHighContrast)
            case .accessibilityHighContrastAqua: return NSColor(rgb: lightHighContrast)
            default: return NSColor(rgb: light)
            }
        })
        #endif
    }
}

#if canImport(UIKit)
typealias PlatformColor = UIColor
#else
typealias PlatformColor = NSColor
#endif

extension PlatformColor {
    convenience init(rgb: UInt) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255.0,
            green: CGFloat((rgb >> 8) & 0xFF) / 255.0,
            blue: CGFloat(rgb & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}
