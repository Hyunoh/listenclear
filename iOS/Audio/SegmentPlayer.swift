import AVFoundation
import Combine

/// 문장(발화 단위) 구간 재생 (PRD F6).
/// 세션 오디오(m4a)와 발화 단위의 시작·끝 시각은 같은 시간축이라, 해당 구간만 잘라 재생하면 된다.
/// - 문장 앞뒤를 조금 넓혀 재생한다(단어 시각이 첫 소리·끝 소리를 살짝 자르는 경우 대비).
/// - 속도 0.75x / 1.0x, 구간 반복을 지원한다.
@MainActor
final class SegmentPlayer: NSObject, ObservableObject {
    struct Segment: Equatable {
        let url: URL
        let index: Int
        let start: Double
        let end: Double
    }

    /// 지금 재생 중이거나 일시정지된 구간
    @Published private(set) var current: Segment?
    @Published private(set) var isPlaying = false
    @Published var rate: Float = UserDefaults.standard.object(forKey: Key.rate) as? Float ?? 1.0 {
        didSet {
            player?.rate = rate
            UserDefaults.standard.set(rate, forKey: Key.rate)
        }
    }
    @Published var repeats = false
    @Published private(set) var errorText: String?

    /// true를 돌려주면 iPhone 오디오 세션(녹음 겸용)이 이미 켜져 있으므로 재생용으로 바꾸지 않는다 (Watch 대기 모드)
    var isAudioSessionShared: () -> Bool = { false }

    static let leadIn = 0.25
    static let tail = 0.35

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private enum Key { static let rate = "player.rate" }

    // MARK: - 제어

    /// 해당 구간을 처음부터 재생한다. 같은 구간을 재생 중에 다시 누르면 멈춘다.
    func toggle(url: URL, index: Int, start: Double, end: Double) {
        let segment = Segment(url: url, index: index, start: start, end: end)
        if current == segment, isPlaying {
            pause()
        } else {
            play(segment)
        }
    }

    func play(_ segment: Segment) {
        errorText = nil
        do {
            try prepareSession()
            if player?.url != segment.url {
                let newPlayer = try AVAudioPlayer(contentsOf: segment.url)
                newPlayer.enableRate = true
                newPlayer.prepareToPlay()
                player = newPlayer
            }
        } catch {
            errorText = "오디오를 재생하지 못했습니다: \(error.localizedDescription)"
            stop()
            return
        }
        guard let player else { return }
        current = segment
        player.rate = rate
        player.currentTime = playStart(segment)
        player.play()
        isPlaying = true
        startTimer()
    }

    /// 일시정지한 구간을 이어서 재생한다 (구간 끝에 닿아 멈췄으면 처음부터)
    func resume() {
        guard let current, let player else { return }
        let position = player.currentTime
        if position < playStart(current) || position >= playEnd(current, duration: player.duration) - 0.05 {
            play(current)
            return
        }
        player.rate = rate
        player.play()
        isPlaying = true
        startTimer()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        timer?.invalidate()
    }

    /// 재생을 끝내고 구간 선택도 지운다 (녹음 시작·화면 이탈 시)
    func stop() {
        player?.stop()
        player = nil
        timer?.invalidate()
        isPlaying = false
        current = nil
    }

    // MARK: - 내부

    private func playStart(_ segment: Segment) -> Double {
        max(0, segment.start - Self.leadIn)
    }

    private func playEnd(_ segment: Segment, duration: Double) -> Double {
        min(duration, segment.end + Self.tail)
    }

    private func prepareSession() throws {
        guard !isAudioSessionShared() else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio, options: [])
        try session.setActive(true)
    }

    /// 재생 위치를 확인해 구간 끝에서 멈추거나(반복이면) 처음으로 되돌린다
    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let player, let current, isPlaying else { return }
        let end = playEnd(current, duration: player.duration)
        guard player.currentTime >= end || !player.isPlaying else { return }
        if repeats {
            player.currentTime = playStart(current)
            player.play()
        } else {
            pause()
        }
    }
}
