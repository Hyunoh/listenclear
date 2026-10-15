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

    /// 오디오 청크 전송. 실패 횟수는 지연·유실 진단용으로 센다.
    func sendAudio(_ chunk: AudioChunk, onError: @escaping () -> Void) {
        guard isReachable else { onError(); return }
        session.sendMessageData(chunk.encoded(), replyHandler: nil) { _ in onError() }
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
