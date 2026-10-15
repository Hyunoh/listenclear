import SwiftUI
import ListenCore

/// 세션 상세 (화면 설계 P3): 문장을 누르면 그 구간만 다시 듣는다 (PRD F6).
/// - 위: 날짜·길이·문장 수
/// - 가운데: 문장 카드 (구간 시각, 원문, 확정 이유 배지). 재생 중인 문장은 강조한다.
/// - 아래: 속도(0.75x/1.0x) · 이전/재생/다음 · 구간 반복
struct SessionDetailView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var player: SegmentPlayer
    @ObservedObject var settings: AppSettings
    let session: SessionFile

    @State private var rows: [SegmentLogCSV.Row] = []

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    Section {
                        summary
                    }
                    if let error = player.errorText {
                        Section { Text(error).font(.footnote).foregroundStyle(.red) }
                    }
                    if model.isRecording || model.isFinishing {
                        Section {
                            Text("녹음 중에는 다시 듣기를 할 수 없습니다. 녹음을 마친 뒤 이용해 주세요.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        if rows.isEmpty {
                            Text("이 세션에는 문장 기록이 없습니다.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(rows) { row in
                            SegmentCard(
                                row: row,
                                showReason: settings.showCommitReason,
                                isCurrent: isCurrent(row),
                                isPlaying: isCurrent(row) && player.isPlaying
                            )
                            .contentShape(Rectangle())
                            .onTapGesture { tap(row) }
                            .id(row.index)
                            .listRowBackground(isCurrent(row) ? Color.lcAccent.opacity(0.10) : Color(.secondarySystemGroupedBackground))
                        }
                    } footer: {
                        if !rows.isEmpty {
                            Text("문장을 누르면 그 구간만 재생합니다. 재생 중인 문장을 다시 누르면 멈춥니다.")
                        }
                    }
                }
                .onChange(of: player.current) { _, current in
                    guard let current, current.url == session.audioURL else { return }
                    withAnimation { proxy.scrollTo(current.index, anchor: .center) }
                }
            }
            controlBar
        }
        .navigationTitle(session.timeLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: session.audioURL) { Label("오디오 내보내기", systemImage: "waveform") }
                    if let csv = session.csvURL {
                        ShareLink(item: csv) { Label("로그 CSV 내보내기", systemImage: "tablecells") }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("내보내기")
            }
        }
        .onAppear(perform: load)
        .onDisappear { player.stop() }
    }

    // MARK: - 위

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.dayLabel + " " + session.timeLabel).font(.headline)
            Text("길이 \(session.durationLabel) · 문장 \(rows.count)개")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 아래

    private var controlBar: some View {
        HStack(spacing: 12) {
            Picker("속도", selection: $player.rate) {
                Text("0.75x").tag(Float(0.75))
                Text("1.0x").tag(Float(1.0))
            }
            .pickerStyle(.segmented)
            .frame(width: 120)

            Spacer(minLength: 0)

            Button { step(-1) } label: { Image(systemName: "backward.end.fill") }
                .accessibilityLabel("이전 문장")
            Button(action: playPause) {
                Image(systemName: player.isPlaying && isThisSession ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 40))
            }
            .accessibilityLabel(player.isPlaying ? "일시정지" : "재생")
            Button { step(1) } label: { Image(systemName: "forward.end.fill") }
                .accessibilityLabel("다음 문장")

            Spacer(minLength: 0)

            Toggle(isOn: $player.repeats) {
                Image(systemName: "repeat")
            }
            .toggleStyle(.button)
            .accessibilityLabel("구간 반복")
        }
        .font(.title3)
        .disabled(rows.isEmpty || model.isRecording || model.isFinishing)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - 동작

    private var isThisSession: Bool { player.current?.url == session.audioURL }

    private func isCurrent(_ row: SegmentLogCSV.Row) -> Bool {
        isThisSession && player.current?.index == row.index
    }

    private func load() {
        guard let csv = session.csvURL,
              let content = try? String(contentsOf: csv, encoding: .utf8) else { return }
        rows = SegmentLogCSV.parse(content)
    }

    private func tap(_ row: SegmentLogCSV.Row) {
        guard !model.isRecording, !model.isFinishing else { return }
        player.toggle(url: session.audioURL, index: row.index, start: row.start, end: row.end)
    }

    private func playPause() {
        if player.isPlaying && isThisSession {
            player.pause()
        } else if isThisSession {
            player.resume()
        } else if let first = rows.first {
            tap(first)
        }
    }

    /// 이전(-1)·다음(+1) 문장으로 이동해 재생한다
    private func step(_ delta: Int) {
        guard !rows.isEmpty else { return }
        let position = rows.firstIndex { isCurrent($0) }
        let target = position.map { min(max($0 + delta, 0), rows.count - 1) } ?? 0
        let row = rows[target]
        guard !model.isRecording, !model.isFinishing else { return }
        player.play(.init(url: session.audioURL, index: row.index, start: row.start, end: row.end))
    }
}

/// 문장 카드: 구간 시각 · 원문 · (설정 시) 확정 이유
private struct SegmentCard: View {
    let row: SegmentLogCSV.Row
    let showReason: Bool
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.fill")
                    .font(.caption)
                    .foregroundStyle(isCurrent ? Color.lcAccent : Color.secondary)
                Text("\(Self.clock(row.start))–\(Self.clock(row.end))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if showReason, let reason = row.reason {
                    Text(reason.label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(reason.isForcedSplit ? Color.orange.opacity(0.18) : Color(.tertiarySystemFill))
                        )
                        .foregroundStyle(reason.isForcedSplit ? Color.brown : Color.secondary)
                }
            }
            (Text(row.text) + Text(row.continues ? " …" : "").foregroundColor(.orange))
                .font(.system(.title3, design: .serif))
                .foregroundStyle(isCurrent ? Color.lcAccent : Color.primary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityHint("눌러서 이 문장 구간 재생")
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
