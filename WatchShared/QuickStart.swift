import AppIntents
import Foundation

/// Watch 빠른 실행 (2026-10-20): 시계 화면 컴플리케이션·제어 센터 버튼으로 앱을 열면 바로 녹음을 시작한다.
/// Watch 앱과 위젯 확장 양쪽에 들어간다.
enum QuickStart {
    /// 컴플리케이션을 누르면 이 주소로 앱이 열린다 (`onOpenURL`)
    static let url = URL(string: "listenclear://record")!
    static let notification = Notification.Name("ListenClearQuickStart")

    /// 앱이 화면에 올라오면 녹음을 시작해야 하는지
    @MainActor static var pending = false

    @MainActor static func request() {
        pending = true
        NotificationCenter.default.post(name: notification, object: nil)
    }

    static func matches(_ url: URL) -> Bool {
        url.scheme == self.url.scheme && url.host == self.url.host
    }
}

/// 제어 센터 버튼(watchOS 26 이상)이 실행하는 동작: 앱을 열고 녹음 시작.
/// 앱을 여는 동작이라 시스템이 앱 안에서 `perform`을 실행한다(앱 타깃에도 포함되어 있어야 함).
struct StartRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "ListenClear 녹음 시작"
    static let description = IntentDescription("ListenClear를 열고 바로 녹음을 시작합니다.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickStart.request()
        return .result()
    }
}
