import SwiftUI

/// 다시 듣기 조작 막대 (기록 상세·실시간 화면 공용)
/// - 윗줄: 재생 범위(구간/문장) · 속도(0.75x/1.0x)
/// - 아랫줄: 이전 · 재생/일시정지 · 다음 · 반복
struct PlaybackControls: View {
    @ObservedObject var player: SegmentPlayer
    /// 이 화면이 재생하는 세션 오디오
    let url: URL?
    var disabled = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Picker("재생 범위", selection: $player.scope) {
                    ForEach(SegmentPlayer.Scope.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("속도", selection: $player.rate) {
                    Text("0.75x").tag(Float(0.75))
                    Text("1.0x").tag(Float(1.0))
                }
                .pickerStyle(.segmented)
            }

            HStack(spacing: 0) {
                Button { player.step(-1) } label: {
                    Image(systemName: "backward.end.fill").frame(maxWidth: .infinity)
                }
                .accessibilityLabel("이전 문장")

                Button(action: player.playPause) {
                    Image(systemName: isPlayingHere ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 40))
                        .frame(maxWidth: .infinity)
                }
                .accessibilityLabel(isPlayingHere ? "일시정지" : "재생")

                Button { player.step(1) } label: {
                    Image(systemName: "forward.end.fill").frame(maxWidth: .infinity)
                }
                .accessibilityLabel("다음 문장")

                Toggle(isOn: $player.repeats) {
                    Label("반복", systemImage: "repeat")
                        .font(.subheadline.weight(.semibold))
                }
                .toggleStyle(.button)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(player.repeats ? "반복 끄기" : "지금 범위 반복하기")
            }
            .font(.title3)
        }
        .disabled(disabled)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var isPlayingHere: Bool { player.isPlaying && player.isOnSource(url) }
}
