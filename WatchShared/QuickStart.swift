import AppIntents
import Foundation

/// Watch 빠른 실행 (2026-10-20): 시계 화면 컴플리케이션·제어 센터 버튼으로 앱을 열면 바로 녹음을 시작한다.
/// Watch 앱과 위젯 확장 양쪽에 들어간다.
///
/// watchOS는 ‘무엇을 눌러 앱이 열렸는지’를 경우에 따라 다른 길로 알려 주므로(또는 알려 주지 않으므로)
/// 여러 경로를 모두 받아 같은 알림(`notification`)으로 모은다. 앱은 이 알림을 받으면 녹음을 시작한다.
/// - 컴플리케이션: 위젯 kind 이름의 NSUserActivity (`onContinueUserActivity`, 앱 대리자 `handle(_:)`), 또는 URL
/// - 제어 센터: `StartRecordingIntent.perform` — 앱 안에서 돌면 바로, 위젯 확장에서 돌면 Darwin 알림으로 앱에 전달
enum QuickStart {
    /// 예전 방식(URL로 열기)에 대비해 남겨 둔 주소
    static let url = URL(string: "listenclear://record")!
    /// 컴플리케이션 위젯 kind. 누르면 이 이름의 NSUserActivity로 앱이 열린다.
    static let complicationKind = "ListenClearRecord"
    static let notification = Notification.Name("ListenClearQuickStart")
    private static let darwinName = "com.listenclear.quickstart" as CFString
    private static let observerToken = NSObject()

    /// 같은 프로세스 안에 알린다. `source`는 어느 경로로 왔는지(진단 기록용)
    static func signal(_ source: String) {
        NotificationCenter.default.post(name: notification, object: nil, userInfo: ["source": source])
    }

    /// 다른 프로세스(위젯 확장 → 앱)에 알린다. 권한이 필요 없는 시스템 알림을 쓴다.
    static func postDarwin() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(darwinName), nil, nil, true)
    }

    /// 앱에서 한 번 호출: 위젯 확장이 보낸 알림을 같은 프로세스 알림으로 바꿔 전달한다
    static func observeDarwin() {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        Unmanaged.passUnretained(observerToken).toOpaque(),
                                        { _, _, _, _, _ in
                                            DispatchQueue.main.async { QuickStart.signal("제어 센터(확장)") }
                                        },
                                        darwinName, nil, .deliverImmediately)
    }

    static func matches(_ url: URL) -> Bool {
        url.scheme == self.url.scheme && url.host == self.url.host
    }

    /// 컴플리케이션을 눌러 열렸을 때 받는 활동인지
    static func matches(_ activity: NSUserActivity) -> Bool {
        if activity.activityType == complicationKind { return true }
        if let url = activity.webpageURL, matches(url) { return true }
        return userInfoMatches(activity.userInfo)
    }

    /// 위젯을 눌러 열 때 시스템이 넣어 주는 정보(`WidgetCenter.UserInfoKey.kind`)에 이 컴플리케이션이 있는지
    static func userInfoMatches(_ userInfo: [AnyHashable: Any]?) -> Bool {
        (userInfo?["WGWidgetUserInfoKeyKind"] as? String) == complicationKind
    }
}

/// 제어 센터 버튼(watchOS 26 이상)이 실행하는 동작: 앱을 열고 녹음 시작.
/// 앱을 여는 동작(`openAppWhenRun`)이라 앱 타깃에도 포함되어 있어야 한다. `perform`이 어느 쪽에서 돌든 앱에 알린다.
struct StartRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "ListenClear 녹음 시작"
    static let description = IntentDescription("ListenClear를 열고 바로 녹음을 시작합니다.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        // 위젯 확장에서 실행되면 앱에 따로 알려야 한다
        if Bundle.main.bundleURL.pathExtension == "appex" {
            QuickStart.postDarwin()
        } else {
            QuickStart.signal("제어 센터")
        }
        return .result()
    }
}
