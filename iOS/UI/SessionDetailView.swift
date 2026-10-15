import SwiftUI
import ListenCore

/// 세션 상세 (화면 설계 P3): 문장을 누르면 그 구간만 다시 듣는다 (PRD F6).
/// - 위: 날짜·길이·문장 수
/// - 가운데: 문장 카드 (구간 시각, 원문, 확정 이유 배지). 재생 중인 문장은 강조한다.
/// - 아래: 재생 범위(구간/문장) · 속도 · 이전/재생/다음 · 반복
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
                    if isBusy {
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
                        ForEach(Array(rows.enumerated()), id: \.offset) { position, row in
                            let active = player.isActive(url: session.audioURL, position: position)
                            SegmentCard(
                                row: row,
                                showReason: settings.showCommitReason,
                                isCurrent: active,
                                isPlaying: active && player.isPlaying
                            )
                            .contentShape(Rectangle())
                            .onTapGesture { tap(position) }
                            .id(position)
                            .listRowBackground(active ? Color.lcAccent.opacity(0.10) : Color(.secondarySystemGroupedBackground))
                        }
                    } footer: {
                        if !rows.isEmpty {
                            Text("문장을 누르면 한 번 재생합니다. 재생 범위를 ‘문장’으로 바꾸면 이어지는 조각을 문장 끝까지 묶어 재생하고, ‘반복’을 켜면 같은 범위를 되풀이합니다.")
                        }
                    }
                }
                .onChange(of: player.playing) { _, playing in
                    guard let playing, playing.url == session.audioURL else { return }
                    withAnimation { proxy.scrollTo(playing.positions.lowerBound, anchor: .center) }
                }
            }
            PlaybackControls(player: player, url: session.audioURL, disabled: rows.isEmpty || isBusy)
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

    // MARK: - 동작

    private var isBusy: Bool { model.isRecording || model.isFinishing }

    private func load() {
        guard let csv = session.csvURL,
              let content = try? String(contentsOf: csv, encoding: .utf8) else { return }
        rows = SegmentLogCSV.parse(content)
        player.setSource(url: session.audioURL, items: rows.map {
            PlaybackRange.Item(index: $0.index, start: $0.start, end: $0.end, endsSentence: $0.endsSentence)
        })
    }

    private func tap(_ position: Int) {
        guard !isBusy else { return }
        player.tap(position: position)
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
