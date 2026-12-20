import AppIntents
import WidgetKit

/// 홈 · 잠금 화면 위젯의 달 하나가 알아야 할 것: 누르면 나올 소리 이름과 지금 나오는 중인지.
/// 앱이 앱 그룹에 적어 두고 위젯은 읽기만 한다.
struct MoonState: Codable, Equatable {
    var title: String
    var isPlaying: Bool

    static let group = "group.com.leeo.LullabyRecipe"
    private static let key = "widget.moon"

    static func load() -> MoonState? {
        UserDefaults(suiteName: group)?.data(forKey: key).flatMap { try? JSONDecoder().decode(MoonState.self, from: $0) }
    }

    /// 바뀌었을 때만 적고 위젯을 다시 그리게 한다.
    static func save(_ state: MoonState) {
        guard state != load() else { return }
        UserDefaults(suiteName: group)?.set(try? JSONEncoder().encode(state), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// 위젯의 달을 누른다 — 앱에서 달을 누른 것과 같다. 나오고 있으면 끄고, 아니면 마지막 소리를 튼다.
/// 소리를 내는 동작이라 시스템이 앱 쪽에서 돌린다. 앱 화면은 열리지 않는다.
struct TapMoonIntent: AudioPlaybackIntent {
    static let title = LocalizedStringResource("소리 틀기")
    static let isDiscoverable = false
    /// 앱이 켜질 때 채운다 (→ DalbitApp). 위젯 쪽에서는 비어 있다.
    @MainActor static var tap: () -> Void = {}

    func perform() async throws -> some IntentResult {
        await Self.tap()
        return .result()
    }
}
