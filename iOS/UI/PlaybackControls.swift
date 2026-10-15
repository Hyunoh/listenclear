import SwiftUI

/// 다시 듣기 조작 막대 (기록 상세·실시간 화면 공용)
/// - 기본: 윗줄 재생 범위(구간/문장)·속도(0.75x/1.0x), 아랫줄 이전·재생/일시정지·다음·반복
/// - compact(실시간 화면): 같은 기능을 한 줄에 작게 배치해 받아쓴 글을 넓게 보이게 한다
struct PlaybackControls: View {
    @ObservedObject var player: SegmentPlayer
    /// 이 화면이 재생하는 세션 오디오
    let url: URL?
    var disabled = false
    var compact = false

    var body: some View {
        if compact { compactBar } else { fullBar }
    }

    /// 한 줄: [구간/문장] [속도] · 이전 · 재생 · 다음 · 반복
    private var compactBar: some View {
        HStack(spacing: 0) {
            Button {
                player.scope = player.scope == .unit ? .sentence : .unit
            } label: {
                Text(player.scope.label).font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().strokeBorder(Color(.separator)))
            }
            .accessibilityLabel("재생 범위: \(player.scope.label). 눌러서 바꾸기")
            .padding(.trailing, 6)

            Button {
                player.rate = player.rate < 1 ? 1.0 : 0.75
            } label: {
                Text(player.rate < 1 ? "0.75x" : "1.0x").font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().strokeBorder(Color(.separator)))
            }
            .accessibilityLabel("재생 속도 \(player.rate < 1 ? "0.75배" : "1배"). 눌러서 바꾸기")

            Spacer(minLength: 8)

            Button { player.step(-1) } label: { Image(systemName: "backward.end.fill").frame(width: 36) }
                .accessibilityLabel("이전 문장")
            Button(action: player.playPause) {
                Image(systemName: isPlayingHere ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 30))
                    .frame(width: 44)
            }
            .accessibilityLabel(isPlayingHere ? "일시정지" : "재생")
            Button { player.step(1) } label: { Image(systemName: "forward.end.fill").frame(width: 36) }
                .accessibilityLabel("다음 문장")

            Spacer(minLength: 8)

            Toggle(isOn: $player.repeats) {
                Label("반복", systemImage: "repeat").font(.caption.weight(.semibold))
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .accessibilityLabel(player.repeats ? "반복 끄기" : "지금 범위 반복하기")
        }
        .font(.body)
        .disabled(disabled)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private var fullBar: some View {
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
