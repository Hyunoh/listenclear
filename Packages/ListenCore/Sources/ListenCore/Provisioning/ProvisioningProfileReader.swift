import Foundation

/// 앱 서명 정보(embedded.mobileprovision)의 만료일 (PRD F9, TRD 11.1)
public struct ProvisioningInfo: Equatable, Sendable {
    public var creationDate: Date
    public var expirationDate: Date

    public init(creationDate: Date, expirationDate: Date) {
        self.creationDate = creationDate
        self.expirationDate = expirationDate
    }

    /// 무료 Apple 계정은 유효기간이 7일이다 (유료 계정은 1년)
    public var isFreeAccount: Bool {
        expirationDate.timeIntervalSince(creationDate) <= 8 * 24 * 3600
    }

    public func remaining(from now: Date = Date()) -> TimeInterval {
        expirationDate.timeIntervalSince(now)
    }

    /// 남은 기간 문구: "2일 5시간", "3시간", "만료됨"
    public func remainingText(from now: Date = Date()) -> String {
        let seconds = remaining(from: now)
        guard seconds > 0 else { return "만료됨" }
        let hours = Int(seconds / 3600)
        if hours >= 24 { return "\(hours / 24)일 \(hours % 24)시간" }
        return hours > 0 ? "\(hours)시간" : "1시간 미만"
    }
}

public enum ProvisioningProfileReader {
    /// CMS 서명 데이터 안에 들어 있는 plist(XML)를 잘라 내 날짜를 읽는다.
    public static func parse(_ data: Data) -> ProvisioningInfo? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let created = plist["CreationDate"] as? Date,
              let expires = plist["ExpirationDate"] as? Date else { return nil }
        return ProvisioningInfo(creationDate: created, expirationDate: expires)
    }

    /// 현재 앱 번들의 서명 정보. 시뮬레이터·App Store 설치본에는 없으므로 nil.
    public static func current(bundle: Bundle = .main) -> ProvisioningInfo? {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parse(data)
    }
}
