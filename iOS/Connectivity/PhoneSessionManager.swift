import Foundation
import WatchConnectivity
import ListenCore

/// iPhone 쪽 WatchConnectivity. 오디오 청크(바이너리)와 제어 메시지를 받고, 화면 업데이트를 보낸다.
/// 델리게이트 콜백은 백그라운드 큐에서 오므로 메인 액터로 넘긴다.
final class PhoneSessionManager: NSObject, WCSessionDelegate {
    var onMessage: ((WCMessage) -> Void)?
    var onAudio: ((AudioChunk, Double) -> Void)?
    var onReachabilityChange: ((Bool) -> Void)?

    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        guard let session else { return }
        session.delegate = self
        session.activate()
    }

    var isReachable: Bool { session?.isReachable ?? false }
    var isWatchAppInstalled: Bool { session?.isWatchAppInstalled ?? false }

    func send(_ message: WCMessage) {
        guard let session, session.activationState == .activated, session.isReachable else { return }
        session.sendMessage(message.dictionary(), replyHandler: nil, errorHandler: nil)
    }

    /// Watch 앱이 실행될 때 최근 상태를 바로 복원할 수 있도록 남겨 둔다
    func updateContext(_ message: WCMessage) {
        guard let session, session.activationState == .activated else { return }
        try? session.updateApplicationContext(message.dictionary())
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        DispatchQueue.main.async { self.onReachabilityChange?(reachable) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        deliver(message)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        deliver(message)
        replyHandler([:])
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        deliverAudio(messageData)
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data, replyHandler: @escaping (Data) -> Void) {
        deliverAudio(messageData)
        replyHandler(Data())
    }

    private func deliver(_ dictionary: [String: Any]) {
        guard let message = WCMessage(dictionary: dictionary) else { return }
        if case .ping(let p) = message {
            send(.pong(p))   // 왕복 지연 측정용: 즉시 응답
            return
        }
        DispatchQueue.main.async { self.onMessage?(message) }
    }

    private func deliverAudio(_ data: Data) {
        guard let chunk = AudioChunk.decode(data) else { return }
        let receivedAt = ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.async { self.onAudio?(chunk, receivedAt) }
    }
}
