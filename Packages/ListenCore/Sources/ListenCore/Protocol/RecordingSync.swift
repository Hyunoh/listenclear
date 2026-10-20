import Foundation

/// Watch 녹음과 iPhone 세션 상태 맞추기 (2026-10-20).
///
/// Watch는 iPhone 상태가 ‘녹음 중 아님’이면 Watch 녹음도 끈다. 그런데 앱이 켜지자마자 녹음을 시작하면
/// (컴플리케이션·제어 센터 빠른 실행) 지난번에 저장된 상태나, iPhone이 시작 요청을 처리하기 전에 보낸 상태가
/// 곧바로 도착해 막 시작한 녹음이 1초 만에 꺼졌다. 그래서 iPhone이 **지금 녹음의 시작 요청을 처리한 뒤**
/// 보낸 ‘녹음 중 아님’일 때만 끈다.
public enum RecordingSync {
    /// - Parameters:
    ///   - stateIsRecording: iPhone 상태 메시지의 녹음 중 여부
    ///   - stateStartID: 그 메시지에 실린, iPhone이 마지막으로 처리한 시작 요청 번호
    ///   - currentStartID: Watch가 지금 녹음을 시작할 때 보낸 요청 번호
    public static func shouldStopWatch(stateIsRecording: Bool, stateStartID: String?, currentStartID: String?) -> Bool {
        guard !stateIsRecording, let currentStartID else { return false }
        return stateStartID == currentStartID
    }
}
