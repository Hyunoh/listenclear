import SwiftUI
import WatchKit

@main
struct ListenClearWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RecordView()
                .environmentObject(model)
                .onAppear { model.viewAppeared() }
                // 시계 화면 컴플리케이션: kind 이름의 활동 또는 listenclear://record → 바로 녹음 시작
                .onContinueUserActivity(QuickStart.complicationKind) { model.continueActivity($0) }
                .onOpenURL { model.openURL($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(phase)
        }
    }
}

/// 컴플리케이션으로 열린 활동이 SwiftUI 대신 앱 대리자로 오는 경우에 대비한다 (QuickStart)
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ userActivity: NSUserActivity) {
        if QuickStart.matches(userActivity) { QuickStart.signal("컴플리케이션(대리자)") }
    }

    func handleUserActivity(_ userInfo: [AnyHashable: Any]?) {
        if QuickStart.userInfoMatches(userInfo) { QuickStart.signal("컴플리케이션(정보)") }
    }
}
