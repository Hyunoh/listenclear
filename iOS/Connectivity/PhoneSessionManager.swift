import Foundation
import WatchConnectivity
import ListenCore

/// iPhone 쪽 WatchConnectivity. 오디오 청크(바이너리)와 제어 메시지를 받고, 화면 업데이트를 보낸다.
/// 델리게이트 콜백은 백그라운드 큐에서 오므로 메인 액터로 넘긴다.
final class PhoneSessionManager: NSObject, WCSessionDelegate {
    var onMessage: ((WCMessage) -> Void)?
    var onAudio: ((AudioChunk, Double) -> Void)?
    var onReachabilityChange: ((Bool) -> Void)?
    /// 연결 상태 진단 문구 (설정 화면 표시용)
    var onStatusChange: ((String) -> Void)?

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

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // 활성화 직후의 상태도 반영한다 (상태가 "바뀔 때"만 갱신하면 처음부터 연결된 경우를 놓친다)
        publishStatus(session, error: error)
    }
    func sessionDidBecomeInactive(_ session: WCSession) { publishStatus(session) }
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func sessionReachabilityDidChange(_ session: WCSession) { publishStatus(session) }
    func sessionWatchStateDidChange(_ session: WCSession) { publishStatus(session) }

    private func publishStatus(_ session: WCSession, error: Error? = nil) {
        let reachable = session.activationState == .activated && session.isReachable
        var parts: [String] = []
        switch session.activationState {
        case .activated: break
        case .inactive: parts.append("세션 비활성")
        default: parts.append("세션 미활성화")
        }
        parts.append(session.isPaired ? "페어링됨" : "페어링 안 됨")
        parts.append(session.isWatchAppInstalled ? "Watch 앱 인식됨" : "Watch 앱 인식 안 됨")
        parts.append(reachable ? "통신 가능" : "통신 불가")
        if let error { parts.append("오류: \(error.localizedDescription)") }
        let text = parts.joined(separator: " · ")
        DispatchQueue.main.async {
            self.onReachabilityChange?(reachable)
            self.onStatusChange?(text)
        }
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
