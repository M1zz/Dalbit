//
//  ClipInvite.swift
//  Dalbit · DalbitClip
//
//  친구에게 권하기 — 링크 하나로 앱 없이 달빛을 들어 본다.
//  링크는 Apple 이 앱 클립마다 주는 기본 주소다. 앱이 깔려 있으면 앱이, 없으면 앱 클립이 열린다.
//  링크에는 보낸 사람의 소리(겹친 소리 · 배경 · 이름)가 들어 있다. 앱 클립은 용량 때문에
//  작은 소리 몇 개(`kit`)만 담고 있어 그중 겹치는 것만 틀고, 앱을 받으면 전부가 그대로 나온다.
//

import Foundation

struct ClipInvite: Equatable {
    /// 겹친 소리 — "분류.소리" (예: "Bird.Owl"). 주소에 쓰는 이름이라 바꾸지 않는다.
    var layers: [String] = []
    /// 배경 소리 이름(`BackgroundSound` 의 저장값).
    var background: String?
    var title: String?

    /// 앱 클립에 담긴 소리 — 작아서 바로 열리는 것만. 앞의 둘은 끊기지 않고 깔리는 바탕 소리다.
    static let kit = ["Rain.RainMaker", "Ambient.Underwater", "Bird.Owl", "Bird.Bird",
                      "WaterDrop.WaterDrop", "WaterDrop.Cave", "SingingBowl.SingingBowl", "SingingBowl.TibetanBowl"]
    static let beds: Set<String> = ["Rain.RainMaker", "Ambient.Underwater"]

    private static let base = "https://appclip.apple.com/id?p=com.leeo.LullabyRecipe.Clip"
    private static let group = "group.com.leeo.LullabyRecipe"
    private static let handoffKey = "clipInvite"

    init(layers: [String] = [], background: String? = nil, title: String? = nil) {
        self.layers = layers
        self.background = background
        self.title = title
    }

    init?(url: URL?) {
        guard let url, url.host == "appclip.apple.com",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let safe: (String) -> Bool = { !$0.isEmpty && $0.count <= 80 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_") } }
        layers = (value("l") ?? "").split(separator: ",").map(String.init).filter(safe).prefix(8).map { $0 }
        background = value("b").flatMap { $0.count <= 40 ? $0 : nil }
        title = value("t").map { String($0.prefix(40)) }
    }

    var url: URL {
        var parts = URLComponents(string: Self.base)!
        var items = parts.queryItems ?? []
        if !layers.isEmpty { items.append(URLQueryItem(name: "l", value: layers.joined(separator: ","))) }
        if let background { items.append(URLQueryItem(name: "b", value: background)) }
        if let title, !title.isEmpty { items.append(URLQueryItem(name: "t", value: title)) }
        parts.queryItems = items
        return parts.url!
    }

    // MARK: 앱 클립 → 앱

    /// 앱 클립이 담아 둔다 — 앱을 받아 처음 열면 친구의 소리가 그대로 나온다.
    func keepForApp() {
        UserDefaults(suiteName: Self.group)?.set(url.absoluteString, forKey: Self.handoffKey)
    }

    /// 앱이 한 번 꺼내 간다.
    static func takeFromClip() -> ClipInvite? {
        guard let defaults = UserDefaults(suiteName: group), let text = defaults.string(forKey: handoffKey) else { return nil }
        defaults.removeObject(forKey: handoffKey)
        return ClipInvite(url: URL(string: text))
    }
}
