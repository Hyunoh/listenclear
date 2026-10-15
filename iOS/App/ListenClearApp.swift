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

/// 화면 구성: 실시간 · 기록 · 노트 · 퀴즈 · 설정
/// 기본 탭 막대(TabView)는 높이를 줄일 수 없어, 받아쓴 글을 넓게 보이도록 높이가 낮은 탭 막대를 직접 그린다.
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: AppTab = .live

    var body: some View {
        // 탭 막대를 화면 내용 아래에 따로 쌓는다. (safeAreaInset으로 붙이면 기록 상세처럼
        // 다른 화면으로 들어간 뒤 아래쪽 재생 막대가 탭 막대에 가려지는 경우가 있었다)
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            CompactTabBar(selection: $tab)
        }
        .tint(.lcAccent)
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .live:
            LiveTranscriptView(settings: model.settings, player: model.player)
        case .sessions:
            SessionsView()
        case .notes:
            ComingSoonView(
                title: "노트",
                systemImage: "book.closed",
                message: "사전에서 ‘저장’한 단어·표현이 날짜별로 모이는 곳입니다.\n사전 조회와 함께 Phase 3에서 제공됩니다."
            )
        case .quiz:
            ComingSoonView(
                title: "퀴즈",
                systemImage: "checklist",
                message: "노트에 저장한 표현을 20개씩 묶어 뜻·동의어·반의어 4지선다로 복습합니다.\nPhase 3에서 제공됩니다."
            )
        case .settings:
            SettingsView(settings: model.settings)
        }
    }
}

enum AppTab: CaseIterable {
    case live, sessions, notes, quiz, settings

    var title: String {
        switch self {
        case .live: return "실시간"
        case .sessions: return "기록"
        case .notes: return "노트"
        case .quiz: return "퀴즈"
        case .settings: return "설정"
        }
    }

    var systemImage: String {
        switch self {
        case .live: return "waveform"
        case .sessions: return "clock.arrow.circlepath"
        case .notes: return "book.closed"
        case .quiz: return "checklist"
        case .settings: return "gearshape"
        }
    }
}

/// 높이가 낮은 탭 막대 (아이콘 + 작은 글씨, 다시 듣기 막대와 비슷한 크기)
struct CompactTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 15, weight: .semibold))
                            .frame(height: 18)
                        Text(tab.title)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .foregroundStyle(selection == tab ? Color.lcAccent : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .background(.bar, ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) { Divider() }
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
