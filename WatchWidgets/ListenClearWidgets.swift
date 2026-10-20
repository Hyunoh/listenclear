import SwiftUI
import WidgetKit

/// Watch 빠른 실행 위젯 (2026-10-20)
/// - 시계 화면 컴플리케이션 (watchOS 10 이상): 누르면 앱을 열고 녹음 시작
/// - 제어 센터 버튼 (watchOS 26 이상): 측면 버튼 → 제어 센터 → ‘ListenClear 녹음’
@main
struct ListenClearWidgets: WidgetBundle {
    var body: some Widget {
        RecordComplication()
        if #available(watchOS 26.0, *) {
            RecordControl()
        }
    }
}

// MARK: - 컴플리케이션

struct RecordEntry: TimelineEntry {
    let date: Date
}

/// 내용이 바뀌지 않는 버튼이라 한 번만 그린다
struct RecordProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecordEntry { RecordEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (RecordEntry) -> Void) {
        completion(RecordEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RecordEntry>) -> Void) {
        completion(Timeline(entries: [RecordEntry(date: .now)], policy: .never))
    }
}

struct RecordComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: QuickStart.complicationKind, provider: RecordProvider()) { _ in
            RecordComplicationView()
        }
        .configurationDisplayName("ListenClear 녹음")
        .description("누르면 ListenClear를 열고 바로 녹음을 시작합니다.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}

struct RecordComplicationView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        // widgetURL은 watchOS에서 앱에 전달되지 않는 경우가 있어 쓰지 않는다(2026-10-20 실기기에서 녹음이 시작되지 않음).
        // 누르면 시스템이 kind 이름의 NSUserActivity로 앱을 연다 → QuickStart.matches(_: NSUserActivity)
        content
            .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCorner:
            Image(systemName: "mic.fill")
                .font(.title3)
                .widgetLabel("ListenClear")
        case .accessoryInline:
            Label("ListenClear 녹음", systemImage: "mic.fill")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "mic.circle.fill")
                    .font(.title)
                VStack(alignment: .leading, spacing: 0) {
                    Text("ListenClear").font(.headline)
                    Text("눌러서 녹음 시작").font(.caption)
                }
                Spacer(minLength: 0)
            }
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "mic.fill")
                    .font(.title2)
            }
            .accessibilityLabel("ListenClear 녹음 시작")
        }
    }
}

// MARK: - 제어 센터 버튼 (watchOS 26 이상)

@available(watchOS 26.0, *)
struct RecordControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ListenClearRecordControl") {
            ControlWidgetButton(action: StartRecordingIntent()) {
                Label("ListenClear 녹음", systemImage: "mic.fill")
            }
        }
        .displayName("ListenClear 녹음")
        .description("ListenClear를 열고 바로 녹음을 시작합니다.")
    }
}
