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

extension Color {
    /// 화면 설계(시뮬레이션)의 강조색 #2457D6
    static let lcAccent = Color(red: 0x24 / 255, green: 0x57 / 255, blue: 0xD6 / 255)
}

/// 화면 설계(시뮬레이션) 구성: 실시간 · 기록 · 노트 · 퀴즈 · 설정
struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView {
            LiveTranscriptView(settings: model.settings, player: model.player)
                .tabItem { Label("실시간", systemImage: "waveform") }
            SessionsView()
                .tabItem { Label("기록", systemImage: "clock.arrow.circlepath") }
            ComingSoonView(
                title: "노트",
                systemImage: "book.closed",
                message: "사전에서 ‘저장’한 단어·표현이 날짜별로 모이는 곳입니다.\n사전 조회와 함께 Phase 3에서 제공됩니다."
            )
            .tabItem { Label("노트", systemImage: "book.closed") }
            ComingSoonView(
                title: "퀴즈",
                systemImage: "checklist",
                message: "노트에 저장한 표현을 20개씩 묶어 뜻·동의어·반의어 4지선다로 복습합니다.\nPhase 3에서 제공됩니다."
            )
            .tabItem { Label("퀴즈", systemImage: "checklist") }
            SettingsView(settings: model.settings)
                .tabItem { Label("설정", systemImage: "gearshape") }
        }
        .tint(.lcAccent)
    }
}

/// 아직 구현되지 않은 탭의 안내 화면
struct ComingSoonView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text(message)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(title)
        }
    }
}
