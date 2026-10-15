import SwiftUI

@main
struct ListenClearWatchApp: App {
    @StateObject private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            RecordView()
                .environmentObject(model)
        }
    }
}
