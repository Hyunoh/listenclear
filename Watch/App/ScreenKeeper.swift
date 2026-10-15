import WatchKit

/// 녹음 중에는 손목을 내려도 앱이 시계 화면으로 넘어가지 않게 한다.
///
/// - 확장 실행 세션(마인드풀니스 유형, 최대 1시간): 세션 동안 앱이 맨 앞에 유지되고,
///   손목을 내리면 화면만 어두워졌다가(Always On) 손목을 올리면 바로 앱이 보인다.
/// - 맨 앞 유지 시간 연장: 세션을 쓸 수 없을 때를 대비한 보조 수단.
///
/// watchOS는 앱이 화면을 항상 최대 밝기로 켜 두는 것을 허용하지 않는다.
final class ScreenKeeper: NSObject, WKExtendedRuntimeSessionDelegate {
    private var session: WKExtendedRuntimeSession?
    /// 세션이 끝나거나 시작하지 못했을 때 안내할 문구
    var onNotice: ((String) -> Void)?

    func begin() {
        WKApplication.shared().isFrontmostTimeoutExtended = true
        if let session, session.state == .running || session.state == .scheduled { return }
        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start()
        session = newSession
    }

    func end() {
        session?.invalidate()
        session = nil
        WKApplication.shared().isFrontmostTimeoutExtended = false
    }

    // MARK: - WKExtendedRuntimeSessionDelegate

    func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {}

    func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        onNotice?("화면 유지 시간(1시간)이 곧 끝납니다. 계속하려면 녹음을 다시 시작해 주세요.")
    }

    func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                error: Error?) {
        if extendedRuntimeSession === session { session = nil }
        if let error {
            onNotice?("화면 유지 기능을 사용할 수 없습니다: \(error.localizedDescription)")
        }
    }
}
