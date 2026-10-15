import Foundation
import UserNotifications
import ListenCore

/// 무료 계정 설치 만료 알림 (PRD F9-2)
/// 앱을 열 때마다 서명 정보의 만료일을 읽어 24시간 전·2시간 전 알림을 다시 예약한다.
/// 유료 계정으로 설치하면 예약할 알림이 없으므로 저절로 꺼진다(F9-3).
/// iPhone이 잠겨 있고 Watch를 차고 있으면 iOS가 같은 알림을 Watch로 전달한다.
final class ExpiryNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ExpiryNotifier()
    private let center = UNUserNotificationCenter.current()

    func start() {
        center.delegate = self
        let plan = ExpiryReminder.plan(for: ProvisioningProfileReader.current())
        // 이전에 예약한 만료 알림은 지우고 새로 예약한다 (재설치하면 만료일이 바뀌므로)
        center.getPendingNotificationRequests { [center] requests in
            let old = requests.map(\.identifier).filter { $0.hasPrefix(ExpiryReminder.idPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !plan.isEmpty else { return }
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                guard granted else { return }
                for reminder in plan { self.add(reminder, at: reminder.fireDate) }
            }
        }
    }

    /// 설정 화면의 ‘알림 미리 보기’: 5초 뒤에 같은 내용의 알림을 한 번 보낸다
    func preview() {
        let info = ProvisioningProfileReader.current()
        let sample = ExpiryReminder.plan(for: info).first ?? ExpiryReminder(
            id: "\(ExpiryReminder.idPrefix)preview", fireDate: Date(),
            title: "ListenClear 설치가 24시간 뒤 만료됩니다",
            body: "알림 미리 보기입니다. 실제 알림은 무료 계정으로 설치했을 때 만료 24시간 전·2시간 전에 옵니다.")
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            var preview = sample
            preview.id = "\(ExpiryReminder.idPrefix)preview"
            self.add(preview, at: Date().addingTimeInterval(5))
        }
    }

    /// 예약된 만료 알림 시각 (설정 화면 표시용)
    func pendingDates(_ completion: @escaping ([Date]) -> Void) {
        center.getPendingNotificationRequests { requests in
            let dates = requests
                .filter { $0.identifier.hasPrefix(ExpiryReminder.idPrefix) && !$0.identifier.hasSuffix("preview") }
                .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
                .sorted()
            DispatchQueue.main.async { completion(dates) }
        }
    }

    private func add(_ reminder: ExpiryReminder, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
    }

    /// 앱을 보고 있을 때도 배너로 보여 준다
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}
