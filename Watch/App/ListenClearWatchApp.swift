import SwiftUI

@main
struct ListenClearWatchApp: App {
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RecordView()
                .environmentObject(model)
                // 시계 화면 컴플리케이션: listenclear://record → 바로 녹음 시작
                .onOpenURL { model.openURL($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(phase)
        }
    }
}
