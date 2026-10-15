import SwiftUI

@main
struct ListenClearApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView {
            LiveTranscriptView(settings: model.settings)
                .tabItem { Label("실시간", systemImage: "waveform") }
            SettingsView(settings: model.settings)
                .tabItem { Label("설정", systemImage: "gearshape") }
        }
    }
}
