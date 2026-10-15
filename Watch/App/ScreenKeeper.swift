import WatchKit

/// 녹음 중에는 손목을 내려도 앱이 시계 화면으로 넘어가지 않게 한다.
///
/// 확장 실행 세션(마인드풀니스 유형, 최대 1시간): 세션 동안 앱이 맨 앞에 유지되고,
/// 손목을 내리면 화면만 어두워졌다가(Always On) 손목을 올리면 바로 앱이 보인다.
///
/// watchOS는 앱이 화면을 항상 최대 밝기로 켜 두는 것을 허용하지 않는다.
final class ScreenKeeper: NSObject, WKExtendedRuntimeSessionDelegate {
    private var session: WKExtendedRuntimeSession?
    /// 세션이 끝나거나 시작하지 못했을 때 안내할 문구
    var onNotice: ((String) -> Void)?
    /// 진단 기록용 사건 (임의 스레드에서 호출될 수 있음)
    var onEvent: ((String) -> Void)?

    func begin() {
        if let session, session.state == .running || session.state == .scheduled { return }
        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start()
        session = newSession
    }

    func end() {
        session?.invalidate()
        session = nil
    }

    // MARK: - WKExtendedRuntimeSessionDelegate

    func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        onEvent?("화면 유지 세션 시작")
    }

    func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        onNotice?("화면 유지 시간(1시간)이 곧 끝납니다. 계속하려면 녹음을 다시 시작해 주세요.")
    }

    func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                error: Error?) {
        if extendedRuntimeSession === session { session = nil }
        onEvent?("화면 유지 세션 종료 (이유 코드 \(reason.rawValue))")
        if let error {
            onNotice?("화면 유지 기능을 사용할 수 없습니다: \(error.localizedDescription)")
        }
    }
}
