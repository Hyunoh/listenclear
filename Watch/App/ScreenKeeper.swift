import WatchKit
import HealthKit
import ListenCore

/// 녹음 중에는 화면이 어두워져도 앱이 계속 실행되고 iPhone과의 통신이 유지되게 한다.
///
/// 1순위: 운동 세션(HKWorkoutSession)
///   - 운동 앱과 같은 방식. 손목을 내려도 앱이 실행 상태로 남아 마이크·통신이 이어지고,
///     손목을 올리면 바로 앱 화면으로 돌아온다. 녹음을 멈추면 세션을 끝내 원래 상태로 돌아간다.
///   - 건강 데이터(운동 기록)는 저장하지 않는다.
/// 2순위: 확장 실행 세션(마인드풀니스) — 건강 권한이 없거나 운동 세션을 시작하지 못할 때.
///   (2026-10-14 실측: 마인드풀니스 세션만으로는 화면이 어두워지는 순간 iPhone 통신이 끊겼다)
final class ScreenKeeper: NSObject, WKExtendedRuntimeSessionDelegate, HKWorkoutSessionDelegate {
    private let healthStore = HKHealthStore()
    private var workout: HKWorkoutSession?
    private var runtimeSession: WKExtendedRuntimeSession?

    /// 사용자에게 보여 줄 안내 (메인 스레드에서 호출)
    var onNotice: ((String) -> Void)?
    /// 진단 기록용 사건 (메인 스레드에서 호출)
    var onEvent: ((String) -> Void)?
    /// 화면 유지 방식이 정해지거나 바뀌었을 때 (메인 스레드에서 호출): 운동 세션 / 대안 방식(이유)
    var onModeChange: ((WatchKeeperMode, String?) -> Void)?

    func begin() {
        guard workout == nil, runtimeSession == nil else { return }
        guard HKHealthStore.isHealthDataAvailable() else {
            startRuntimeSession(reason: "건강 기능 미지원")
            return
        }
        let workoutType = HKObjectType.workoutType()
        healthStore.requestAuthorization(toShare: [workoutType], read: []) { [weak self] granted, error in
            DispatchQueue.main.async {
                guard let self else { return }
                // granted는 ‘요청을 처리했다’는 뜻이라, 사용자가 운동 권한을 꺼 두었는지는 따로 확인한다
                if self.healthStore.authorizationStatus(for: workoutType) == .sharingDenied {
                    self.startRuntimeSession(reason: "운동 권한 꺼짐")
                } else if granted {
                    self.startWorkout()
                } else {
                    self.startRuntimeSession(reason: "운동 권한 없음\(error.map { ": \($0.localizedDescription)" } ?? "")")
                }
            }
        }
    }

    func end() {
        if let workout {
            workout.end()
            self.workout = nil
            emit("운동 세션 종료")
        }
        if let runtimeSession {
            runtimeSession.invalidate()
            self.runtimeSession = nil
        }
    }

    // MARK: - 운동 세션

    private func startWorkout() {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .mindAndBody
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            session.delegate = self
            session.startActivity(with: Date())
            workout = session
            emit("운동 세션 시작 (화면이 어두워져도 녹음 유지)")
            onModeChange?(.workout, nil)
        } catch {
            startRuntimeSession(reason: "운동 세션 시작 실패: \(error.localizedDescription)")
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession,
                        didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState,
                        date: Date) {
        emit("운동 세션 상태 \(fromState.rawValue)→\(toState.rawValue)")
        // 녹음 중에 시스템이 운동 세션을 끝내 버리면(우리가 끝낸 경우는 workout이 이미 nil) 대안 방식으로 이어간다
        guard toState == .ended || toState == .stopped else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.workout === workoutSession else { return }
            self.workout = nil
            self.startRuntimeSession(reason: "운동 세션이 중간에 끝남")
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        emit("운동 세션 오류: \(error.localizedDescription)")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.workout === workoutSession else { return }
            self.workout = nil
            self.startRuntimeSession(reason: "운동 세션 오류")
        }
    }

    // MARK: - 확장 실행 세션 (대안)

    private func startRuntimeSession(reason: String) {
        emit("대안 사용: 확장 실행 세션 (\(reason))")
        onModeChange?(.fallback, reason)
        let session = WKExtendedRuntimeSession()
        session.delegate = self
        session.start()
        runtimeSession = session
    }

    func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        emit("확장 실행 세션 시작")
    }

    func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        notify("화면 유지 시간(1시간)이 곧 끝납니다. 계속하려면 녹음을 다시 시작해 주세요.")
    }

    func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                error: Error?) {
        emit("확장 실행 세션 종료 (이유 코드 \(reason.rawValue))")
        DispatchQueue.main.async { [weak self] in
            if self?.runtimeSession === extendedRuntimeSession { self?.runtimeSession = nil }
        }
        if let error { notify("화면 유지 기능을 사용할 수 없습니다: \(error.localizedDescription)") }
    }

    // MARK: -

    private func emit(_ text: String) {
        DispatchQueue.main.async { [weak self] in self?.onEvent?(text) }
    }

    private func notify(_ text: String) {
        DispatchQueue.main.async { [weak self] in self?.onNotice?(text) }
    }
}
