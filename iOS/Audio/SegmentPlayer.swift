import AVFoundation
import Combine
import ListenCore

/// 문장(발화 단위) 다시 듣기 (PRD F6).
/// 세션 오디오(m4a)와 발화 단위의 시작·끝 시각은 같은 시간축이라, 해당 구간만 읽어 재생하면 된다.
/// - 재생 범위: 구간(발화 단위 하나) 또는 문장(이어지는 단위를 문장 끝까지 묶음)
/// - 앞뒤로 여유를 두고 재생한다(단어 시각이 첫 소리·끝 소리를 자르는 경우 대비).
/// - 구간마다 음량을 맞춘다(Watch 마이크 녹음은 소리가 작다).
/// - 속도 0.75x / 1.0x. 기본은 한 번만 재생하고, ‘반복’을 켜면 같은 범위를 되풀이한다.
@MainActor
final class SegmentPlayer: ObservableObject {
    enum Scope: String, CaseIterable, Identifiable {
        case unit, sentence
        var id: String { rawValue }
        var label: String { self == .unit ? "구간" : "문장" }
    }

    struct Playing: Equatable {
        let url: URL
        /// 재생 목록에서의 위치 범위
        let positions: ClosedRange<Int>
        let start: Double
        let end: Double
    }

    /// 지금 재생 중이거나 일시정지된 범위
    @Published private(set) var playing: Playing?
    @Published private(set) var isPlaying = false
    @Published var rate: Float {
        didSet {
            timePitch.rate = rate
            UserDefaults.standard.set(rate, forKey: Key.rate)
        }
    }
    @Published var scope: Scope {
        didSet { UserDefaults.standard.set(scope.rawValue, forKey: Key.scope) }
    }
    /// 같은 범위 반복. 기본은 꺼짐이며, 화면을 떠나거나 다른 세션으로 바꾸면 다시 꺼진다.
    @Published var repeats = false
    @Published private(set) var errorText: String?

    /// true를 돌려주면 iPhone 오디오 세션(녹음 겸용)이 이미 켜져 있으므로 재생용으로 바꾸지 않는다 (Watch 대기 모드)
    var isAudioSessionShared: () -> Bool = { false }

    static let leadIn = 0.4
    static let tail = 0.8

    private(set) var sourceURL: URL?
    private var items: [PlaybackRange.Item] = []

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var connectedFormat: AVAudioFormat?
    private var file: AVAudioFile?
    private var buffer: AVAudioPCMBuffer?
    private var isPaused = false
    /// 멈추거나 새로 재생할 때마다 늘려, 이전 재생의 완료 알림을 무시한다
    private var generation = 0

    private enum Key {
        static let rate = "player.rate"
        static let scope = "player.scope"
    }

    init() {
        let defaults = UserDefaults.standard
        rate = defaults.object(forKey: Key.rate) as? Float ?? 1.0
        scope = Scope(rawValue: defaults.string(forKey: Key.scope) ?? "") ?? .unit
        engine.attach(node)
        engine.attach(timePitch)
        timePitch.rate = rate
    }

    // MARK: - 재생 목록

    /// 재생할 세션 오디오와 문장 목록. 다른 세션으로 바뀌면 재생을 멈춘다.
    func setSource(url: URL, items: [PlaybackRange.Item]) {
        if url != sourceURL {
            stop()
            sourceURL = url
        }
        self.items = items
    }

    /// 이 위치의 문장이 지금 재생(또는 일시정지) 범위에 들어 있는지
    func isActive(url: URL?, position: Int) -> Bool {
        guard let playing, playing.url == url else { return false }
        return playing.positions.contains(position)
    }

    func isOnSource(_ url: URL?) -> Bool { playing != nil && playing?.url == url }

    // MARK: - 제어

    /// 문장을 눌렀을 때: 그 문장(또는 문장 전체)을 처음부터 한 번 재생한다. 재생 중인 범위를 다시 누르면 멈춘다.
    func tap(position: Int) {
        guard items.indices.contains(position) else { return }
        if isActive(url: sourceURL, position: position), isPlaying {
            pause()
        } else {
            play(positions: range(for: position))
        }
    }

    func playPause() {
        if isPlaying {
            pause()
        } else if isPaused, isOnSource(sourceURL) {
            do {
                if !engine.isRunning { try engine.start() }
                node.play()
                isPlaying = true
                isPaused = false
            } catch {
                fail(error)
            }
        } else if let playing, playing.url == sourceURL {
            play(positions: playing.positions)
        } else if !items.isEmpty {
            play(positions: range(for: 0))
        }
    }

    /// 이전(-1)·다음(+1) 범위로 이동해 재생한다
    func step(_ delta: Int) {
        guard !items.isEmpty else { return }
        var target = 0
        if let playing, playing.url == sourceURL {
            target = delta > 0 ? playing.positions.upperBound + 1 : playing.positions.lowerBound - 1
        }
        play(positions: range(for: min(max(target, 0), items.count - 1)))
    }

    func pause() {
        guard isPlaying else { return }
        node.pause()
        isPlaying = false
        isPaused = true
    }

    /// 재생을 끝내고 선택·반복 설정을 지운다 (녹음 시작·화면 이탈·세션 변경 시)
    func stop() {
        generation += 1
        node.stop()
        engine.stop()
        isPlaying = false
        isPaused = false
        playing = nil
        buffer = nil
        repeats = false
    }

    // MARK: - 내부

    private func range(for position: Int) -> ClosedRange<Int> {
        scope == .sentence ? PlaybackRange.sentence(around: position, in: items) : position...position
    }

    private func play(positions: ClosedRange<Int>) {
        guard let url = sourceURL, items.indices.contains(positions.lowerBound),
              items.indices.contains(positions.upperBound) else { return }
        errorText = nil
        do {
            try prepareSession()
            let file = try openFile(url)
            let sampleRate = file.processingFormat.sampleRate
            let duration = Double(file.length) / sampleRate
            let span = PlaybackRange.padded(positions, in: items, leadIn: Self.leadIn, tail: Self.tail, duration: duration)
            let buffer = try read(file, from: span.start, to: span.end)
            if let channel = buffer.floatChannelData {
                PlaybackGain.normalize(UnsafeMutableBufferPointer(start: channel[0], count: Int(buffer.frameLength)))
            }
            connect(buffer.format)
            if !engine.isRunning { try engine.start() }

            generation += 1
            node.stop()
            self.buffer = buffer
            playing = Playing(url: url, positions: positions, start: span.start, end: span.end)
            schedule(buffer, generation: generation)
            node.play()
            isPlaying = true
            isPaused = false
        } catch {
            fail(error)
        }
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, generation: Int) {
        node.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.finished(generation) }
        }
    }

    /// 범위 끝까지 재생했을 때: 반복이면 다시, 아니면 멈춘다
    private func finished(_ finishedGeneration: Int) {
        guard finishedGeneration == generation, let buffer, isPlaying else { return }
        if repeats {
            schedule(buffer, generation: generation)
        } else {
            isPlaying = false
            isPaused = false
        }
    }

    private func fail(_ error: Error) {
        stop()
        errorText = "오디오를 재생하지 못했습니다: \(error.localizedDescription)"
    }

    private func prepareSession() throws {
        guard !isAudioSessionShared() else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio, options: [])
        try session.setActive(true)
    }

    private func openFile(_ url: URL) throws -> AVAudioFile {
        if let file, file.url == url { return file }
        let opened = try AVAudioFile(forReading: url)
        file = opened
        return opened
    }

    private func read(_ file: AVAudioFile, from start: Double, to end: Double) throws -> AVAudioPCMBuffer {
        let sampleRate = file.processingFormat.sampleRate
        let startFrame = AVAudioFramePosition(start * sampleRate)
        let count = AVAudioFrameCount(max(1, min(Double(file.length - startFrame), (end - start) * sampleRate)))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count) else {
            throw PlayerError.buffer
        }
        file.framePosition = startFrame
        try file.read(into: buffer, frameCount: count)
        return buffer
    }

    private func connect(_ format: AVAudioFormat) {
        guard connectedFormat != format else { return }
        engine.disconnectNodeOutput(node)
        engine.disconnectNodeOutput(timePitch)
        engine.connect(node, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        connectedFormat = format
    }

    private enum PlayerError: LocalizedError {
        case buffer
        var errorDescription: String? { "재생 버퍼를 만들지 못했습니다." }
    }
}
