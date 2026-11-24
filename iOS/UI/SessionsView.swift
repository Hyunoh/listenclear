import SwiftUI
import AVFoundation
import ListenCore

/// 기록 탭: 저장된 세션을 날짜별로 보여 준다. 세션을 누르면 상세 화면에서 문장별로 다시 들을 수 있다.
struct SessionsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sessions: [SessionFile] = []
    /// 길게 눌러 텍스트 내보내기 (PRD F6-6)
    @State private var exportSession: SessionFile?

    var body: some View {
        NavigationStack {
            List {
                if sessions.isEmpty {
                    Text("아직 저장된 세션이 없습니다. 실시간 탭에서 녹음하면 여기에 쌓입니다.")
                        .foregroundStyle(.secondary)
                }
                ForEach(groupedDays, id: \.self) { day in
                    Section(day) {
                        ForEach(sessions.filter { $0.dayLabel == day }) { session in
                            NavigationLink {
                                SessionDetailView(player: model.player, session: session)
                            } label: {
                                SessionRow(session: session)
                            }
                            .contextMenu {
                                if session.csvURL != nil {
                                    Button { exportSession = session } label: {
                                        Label("텍스트 내보내기", systemImage: "doc.text")
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in delete(day: day, offsets: offsets) }
                    }
                }
                if !sessions.isEmpty {
                    Section {
                        Text("세션을 누르면 문장별로 그 구간만 다시 들을 수 있습니다. 길게 누르면 텍스트 내보내기, 왼쪽으로 밀면 삭제합니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("기록")
            .onAppear(perform: reload)
            .onChange(of: model.isFinishing) { _, finishing in if !finishing { reload() } }
            .refreshable { reload() }
            .sheet(item: $exportSession) { session in
                TranscriptExportSheet(session: session)
            }
        }
    }

    private var groupedDays: [String] {
        var seen = Set<String>()
        return sessions.map(\.dayLabel).filter { seen.insert($0).inserted }
    }

    private func reload() {
        sessions = SessionFile.loadAll()
    }

    private func delete(day: String, offsets: IndexSet) {
        let items = sessions.filter { $0.dayLabel == day }
        for index in offsets {
            let item = items[index]
            try? FileManager.default.removeItem(at: item.audioURL)
            if let csv = item.csvURL { try? FileManager.default.removeItem(at: csv) }
            try? FileManager.default.removeItem(at: SessionArchive.translationURL(for: item.id))
            try? FileManager.default.removeItem(at: SessionArchive.metaURL(for: item.id))
        }
        reload()
    }
}

private struct SessionRow: View {
    let session: SessionFile

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.timeLabel).font(.headline)
                Spacer()
                Text(session.durationLabel).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            if let preview = session.firstSentence {
                Text(preview)
                    .font(.system(.body, design: .serif))
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Documents/Sessions 아래의 `<id>.m4a` + `<id>-segments.csv`
struct SessionFile: Identifiable {
    let id: String
    let date: Date
    let audioURL: URL
    let csvURL: URL?
    let duration: Double
    let firstSentence: String?

    var dayLabel: String { Self.dayFormatter.string(from: date) }
    var timeLabel: String { Self.timeFormatter.string(from: date) }
    var durationLabel: String {
        let s = Int(duration)
        return String(format: "%d분 %02d초", s / 60, s % 60)
    }

    static func loadAll() -> [SessionFile] {
        let root = SessionArchive.root
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyyMMdd-HHmmss"
        return files
            .filter { $0.pathExtension == "m4a" }
            .compactMap { audio -> SessionFile? in
                let id = audio.deletingPathExtension().lastPathComponent
                guard let date = parser.date(from: id) else { return nil }
                let csv = SessionArchive.csvURL(for: id)
                let csvExists = FileManager.default.fileExists(atPath: csv.path)
                return SessionFile(
                    id: id,
                    date: date,
                    audioURL: audio,
                    csvURL: csvExists ? csv : nil,
                    duration: audioDuration(audio),
                    firstSentence: csvExists ? firstText(in: csv) : nil
                )
            }
            .sorted { $0.date > $1.date }
    }

    private static func audioDuration(_ url: URL) -> Double {
        guard let file = try? AVAudioFile(forReading: url) else { return 0 }
        return Double(file.length) / file.fileFormat.sampleRate
    }

    /// CSV의 첫 문장
    private static func firstText(in csv: URL) -> String? {
        guard let content = try? String(contentsOf: csv, encoding: .utf8) else { return nil }
        return SegmentLogCSV.parse(content).first?.text
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "yyyy년 M월 d일 (E)"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "a h:mm"
        return f
    }()
}
