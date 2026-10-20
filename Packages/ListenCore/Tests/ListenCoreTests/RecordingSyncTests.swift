import XCTest
@testable import ListenCore

final class RecordingSyncTests: XCTestCase {
    func testStopsWhenPhoneStoppedThisRecording() {
        XCTAssertTrue(RecordingSync.shouldStopWatch(stateIsRecording: false, stateStartID: "B", currentStartID: "B"))
    }

    func testIgnoresStateSavedBeforeThisRecording() {
        // 지난번 녹음을 멈출 때 저장된 상태 (앱을 켜자마자 도착)
        XCTAssertFalse(RecordingSync.shouldStopWatch(stateIsRecording: false, stateStartID: "A", currentStartID: "B"))
    }

    func testIgnoresStateSentBeforePhoneHandledStart() {
        // iPhone이 아직 아무 시작 요청도 처리하지 않았을 때 (iPhone 앱을 새로 실행한 직후 등)
        XCTAssertFalse(RecordingSync.shouldStopWatch(stateIsRecording: false, stateStartID: nil, currentStartID: "B"))
    }

    func testNeverStopsWhilePhoneIsRecording() {
        XCTAssertFalse(RecordingSync.shouldStopWatch(stateIsRecording: true, stateStartID: "B", currentStartID: "B"))
    }

    func testNothingToStopWithoutCurrentRecording() {
        XCTAssertFalse(RecordingSync.shouldStopWatch(stateIsRecording: false, stateStartID: nil, currentStartID: nil))
    }
}
