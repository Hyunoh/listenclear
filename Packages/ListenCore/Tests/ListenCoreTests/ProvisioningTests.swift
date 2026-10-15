import XCTest
@testable import ListenCore

final class ProvisioningTests: XCTestCase {
    /// 실제 파일처럼 앞뒤에 서명 바이너리가 붙은 프로필을 흉내 낸다
    private func profile(created: String, expires: String) -> Data {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CreationDate</key><date>\(created)</date>
        <key>ExpirationDate</key><date>\(expires)</date>
        <key>Name</key><string>iOS Team Provisioning Profile</string>
        </dict></plist>
        """
        return Data([0x30, 0x82, 0x01, 0x00]) + Data(xml.utf8) + Data([0xA0, 0x00, 0xFF])
    }

    func testFreeAccountProfile() throws {
        let info = try XCTUnwrap(ProvisioningProfileReader.parse(profile(created: "2026-10-14T01:00:00Z", expires: "2026-10-21T01:00:00Z")))
        XCTAssertTrue(info.isFreeAccount)
        let now = ISO8601DateFormatter().date(from: "2026-10-19T00:00:00Z")!
        XCTAssertEqual(info.remainingText(from: now), "2일 1시간")
    }

    func testPaidAccountProfile() throws {
        let info = try XCTUnwrap(ProvisioningProfileReader.parse(profile(created: "2026-10-14T01:00:00Z", expires: "2027-10-14T01:00:00Z")))
        XCTAssertFalse(info.isFreeAccount)
    }

    func testExpiredText() throws {
        let info = try XCTUnwrap(ProvisioningProfileReader.parse(profile(created: "2026-10-01T00:00:00Z", expires: "2026-10-08T00:00:00Z")))
        XCTAssertEqual(info.remainingText(from: ISO8601DateFormatter().date(from: "2026-10-09T00:00:00Z")!), "만료됨")
    }

    func testGarbageReturnsNil() {
        XCTAssertNil(ProvisioningProfileReader.parse(Data("not a profile".utf8)))
    }
}
