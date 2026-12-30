//
//  MoonWidget.swift
//
//  홈 · 잠금 화면: 달을 누르면 마지막에 들은 소리가 바로 나오고, 다시 누르면 꺼진다. 앱은 열리지 않는다. 무료.
//  앱이 앱 그룹에 적어 둔 MoonState 만 읽는다.
//

import AppIntents
import SwiftUI
import WidgetKit

struct MoonEntry: TimelineEntry {
    let date = Date.now
    let moon: MoonState?
}

struct MoonProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoonEntry { MoonEntry(moon: MoonState.load()) }
    func getSnapshot(in context: Context, completion: @escaping (MoonEntry) -> Void) { completion(placeholder(in: context)) }
    /// 앱이 상태를 바꿀 때마다 직접 다시 그리게 하므로 정해진 때가 없다.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoonEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

struct MoonWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let moon: MoonState?

    private var isPlaying: Bool { moon?.isPlaying == true }
    private var symbol: String { isPlaying ? "pause.fill" : "play.fill" }

    var body: some View {
        Button(intent: TapMoonIntent()) {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: isPlaying ? "pause.fill" : "moon.fill").font(.title2).widgetAccentable()
                }
            } else {
                VStack(spacing: 10) {
                    Circle()
                        .fill(LinearGradient(colors: [Color(red: 0.416, green: 0.373, blue: 0.878), Color(red: 0.357, green: 0.31, blue: 0.816)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay { Image(systemName: symbol).font(.title).foregroundStyle(.white) }
                        .shadow(color: Color(red: 0.659, green: 0.643, blue: 0.949).opacity(isPlaying ? 0.7 : 0.25), radius: isPlaying ? 14 : 8)
                        .frame(maxWidth: 80, maxHeight: 80)
                        .widgetAccentable()
                    if let title = moon?.title, !title.isEmpty {
                        // 긴 이름은 줄이지 않고 두 줄로 접는다. 그만큼 달이 작아진다
                        Text(title).font(.body.weight(.medium)).foregroundStyle(.white)
                            .multilineTextAlignment(.center).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .dynamicTypeSize(.large)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(isPlaying ? "소리 끄기" : "소리 틀기"))
        .accessibilityValue(moon?.title ?? "")
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.118, green: 0.106, blue: 0.173), Color(red: 0.071, green: 0.063, blue: 0.098)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

@main
struct MoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MoonWidget", provider: MoonProvider()) { MoonWidgetView(moon: $0.moon) }
            .configurationDisplayName("소리 틀기")
            .description("roadmap.widgets.detail")
            .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}
