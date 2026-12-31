#if os(iOS)
import SwiftUI
import UserNotifications

/// 정한 잠잘 시간에 다시 부르는 알림 — 기기 안에서만 예약한다(서버 없음). 무료 기능이라 요금제 게이트가 없다.
/// 본문은 예약할 때 마지막으로 들은 소리로 만들고, 앱이 뒤로 갈 때 · 설정이 바뀔 때 다시 예약한다.
/// 누르면 `link` 를 앱 스킴으로 연다 → CustomSoundViewModel.handoff 가 그 소리를 튼다.
/// 맥은 메뉴 막대에서 켜 두는 앱이라 넣지 않는다.
enum ComebackReminder {
    static let onKey = "comeback.on"
    /// 자정부터 센 분.
    static let timeKey = "comeback.minutes"
    static let defaultMinutes = 22 * 60 + 30
    private static let id = "comeback.daily"

    /// 다음에 울릴 시각.
    static func nextFire(after now: Date, minutes: Int, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: minutes / 60, minute: minutes % 60),
                          matchingPolicy: .nextTime)
    }

    /// 켜져 있으면 지금 소리로 다시 예약하고, 꺼져 있으면 지운다.
    @MainActor static func refresh() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: onKey) else { return }
        let minutes = defaults.object(forKey: timeKey) as? Int ?? defaultMinutes

        let content = UNMutableNotificationContent()
        content.title = L.Reminder.title.localized
        content.sound = .default
        let player = CustomSoundViewModel.shared
        if player.customSounds.isEmpty {
            content.body = L.Reminder.bodyGeneric.localized
        } else {
            let sound = player.selectedSound ?? player.lastSound
            content.body = String(format: L.Reminder.bodySound.localized, sound.title)
            content.userInfo = ["link": "com.leeo.lullabyrecipe://handoff/play"]
        }

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: minutes / 60, minute: minutes % 60), repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

/// 알림을 누르면 담아 둔 링크를 연다. 앱이 앞에 있어도 배너를 보인다.
final class ComebackReminderDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ComebackReminderDelegate()

    /// `@MainActor` 가 없으면 끝났다는 답이 메인 밖에서 나가 UIKit 이 앱을 멈춘다(알림을 누르면 꺼짐).
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["link"] as? String,
              let url = URL(string: link) else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// 설정의 스위치 하나 + 시각. 처음 켤 때 권한을 묻고, 막혀 있으면 설정 앱으로 가는 한 줄을 보인다.
/// 스위치 줄의 모양은 부르는 쪽이 정한다(`row`) — 목록에서는 기본 Toggle, 설정 판에서는 판의 줄 모양.
struct ComebackReminderRows<Row: View>: View {
    /// 시각 · 안내 줄의 안쪽 여백. 설정 판 안에서는 판의 다른 줄과 같게 준다.
    var inset = EdgeInsets()
    @ViewBuilder let row: (Binding<Bool>) -> Row
    @AppStorage(ComebackReminder.onKey) private var on = false
    @AppStorage(ComebackReminder.timeKey) private var minutes = ComebackReminder.defaultMinutes
    @State private var denied = false

    var body: some View {
        row($on)
            .onChange(of: on) { _, isOn in
                guard isOn else { return ComebackReminder.refresh() }
                Task {
                    let granted = (try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])) ?? false
                    denied = !granted
                    if !granted { on = false }
                    ComebackReminder.refresh()
                }
            }
            .task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                denied = on && status == .denied
            }
        if on {
            DatePicker(L.Reminder.time.localized, selection: time, displayedComponents: .hourAndMinute)
                .padding(inset)
        }
        if denied {
            Button(L.Reminder.denied.localized) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.body)
            .padding(inset)
        }
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            ComebackReminder.refresh()
        }
    }
}
extension ComebackReminderRows where Row == Toggle<Text> {
    /// 목록(List)에 그대로 넣는 기본 스위치 줄.
    init(title: LocalizedStringKey) {
        self.init { Toggle(title, isOn: $0) }
    }
}
#endif
