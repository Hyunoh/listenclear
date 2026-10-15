import Foundation
import WatchConnectivity
import ListenCore

/// Watch 쪽 WatchConnectivity: 오디오 청크·명령을 보내고, 받아쓰기 스냅샷과 상태를 받는다.
final class WatchSessionManager: NSObject, WCSessionDelegate {
    var onMessage: ((WCMessage) -> Void)?
    var onReachabilityChange: ((Bool) -> Void)?

    private var session: WCSession { WCSession.default }

    func activate() {
        guard WCSession.isSupported() else { return }
        session.delegate = self
        session.activate()
    }

    var isReachable: Bool { session.activationState == .activated && session.isReachable }

    // MARK: - 오디오 전송 (끊긴 동안 보관했다가 다시 연결되면 순서대로 보냄)

    private let audioQueue = DispatchQueue(label: "listenclear.watch.audio-send")
    private var audioBacklog: [AudioChunk] = []
    /// 100ms × 600 = 최대 60초 보관
    private let maxBacklog = 600
    /// 전송 실패 (임의 스레드에서 호출)
    var onAudioSendError: (() -> Void)?
    /// 보관 한도를 넘어 버린 청크 수 (임의 스레드에서 호출)
    var onAudioDropped: ((Int) -> Void)?
    /// 보관했던 청크를 보낸 개수 (임의 스레드에서 호출)
    var onBacklogFlushed: ((Int) -> Void)?

    /// 오디오 스레드에서 호출된다. 통신할 수 없으면 보관하고, 보관분이 있으면 순서를 지키기 위해 뒤에 붙인다.
    func enqueueAudio(_ chunk: AudioChunk) {
        audioQueue.async {
            if self.isReachable && self.audioBacklog.isEmpty {
                self.transmit(chunk)
            } else {
                self.audioBacklog.append(chunk)
                if self.audioBacklog.count > self.maxBacklog {
                    let overflow = self.audioBacklog.count - self.maxBacklog
                    self.audioBacklog.removeFirst(overflow)
                    self.onAudioDropped?(overflow)
                }
                if self.isReachable { self.flushLocked() }
            }
        }
    }

    /// 다시 연결되었을 때 보관분을 보낸다
    func flushAudio() {
        audioQueue.async { self.flushLocked() }
    }

    func clearAudioBacklog() {
        audioQueue.async { self.audioBacklog.removeAll() }
    }

    private func flushLocked() {
        guard isReachable, !audioBacklog.isEmpty else { return }
        let items = audioBacklog
        audioBacklog.removeAll()
        items.forEach(transmit)
        onBacklogFlushed?(items.count)
    }

    private func transmit(_ chunk: AudioChunk) {
        session.sendMessageData(chunk.encoded(), replyHandler: nil) { [weak self] _ in
            self?.onAudioSendError?()
        }
    }

    func send(_ message: WCMessage) {
        guard isReachable else { return }
        session.sendMessage(message.dictionary(), replyHandler: nil, errorHandler: nil)
    }

    /// iPhone이 받았는지 확인이 필요한 명령(녹음 시작 등). 실패하면 원인 문구를 돌려준다.
    func sendConfirmed(_ message: WCMessage, completion: @escaping (String?) -> Void) {
        guard session.activationState == .activated else {
            completion("Watch 연결 세션이 아직 준비되지 않았습니다. 잠시 후 다시 시도해 주세요.")
            return
        }
        session.sendMessage(message.dictionary(), replyHandler: { _ in
            DispatchQueue.main.async { completion(nil) }
        }, errorHandler: { error in
            DispatchQueue.main.async { completion("iPhone 응답 없음: \(error.localizedDescription)") }
        })
    }

    /// 화면 표시용 연결 진단
    var statusText: String {
        guard WCSession.isSupported() else { return "WatchConnectivity 미지원" }
        var parts: [String] = []
        parts.append(session.activationState == .activated ? "세션 활성" : "세션 미활성")
        parts.append(session.isCompanionAppInstalled ? "iPhone 앱 인식됨" : "iPhone 앱 인식 안 됨")
        parts.append(session.isReachable ? "통신 가능" : "통신 불가")
        return parts.joined(separator: " · ")
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        if let message = WCMessage(dictionary: context) {
            DispatchQueue.main.async { self.onMessage?(message) }
        }
        let reachable = session.isReachable
        DispatchQueue.main.async { self.onReachabilityChange?(reachable) }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        DispatchQueue.main.async { self.onReachabilityChange?(reachable) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let decoded = WCMessage(dictionary: message) else { return }
        DispatchQueue.main.async { self.onMessage?(decoded) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let decoded = WCMessage(dictionary: applicationContext) else { return }
        DispatchQueue.main.async { self.onMessage?(decoded) }
    }
}
