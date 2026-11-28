//
//  Haptics.swift
//  Dalbit
//
//  가벼운 촉각 피드백 모음. 세기별로 이름을 붙여 호출부에서 의도가 드러나게 한다.
//

#if canImport(UIKit)
import UIKit

enum Haptics {
    static func soft()      { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func light()     { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success()   { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
#else
/// 맥에는 손에 쥔 기기가 없다 — 부르는 쪽을 그대로 두도록 아무것도 하지 않는다.
enum Haptics {
    static func soft() {}
    static func light() {}
    static func selection() {}
    static func success() {}
}
#endif
