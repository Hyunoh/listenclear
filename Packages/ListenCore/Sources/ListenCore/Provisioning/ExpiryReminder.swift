import Foundation

/// 무료 계정 설치 만료 알림 일정 (PRD F9-2)
/// 만료 24시간 전·2시간 전에 알린다. 유료 계정이거나 이미 지난 시각은 알리지 않는다.
public struct ExpiryReminder: Equatable, Sendable {
    public static let idPrefix = "expiry."
    public static let offsets: [(hours: Int, label: String)] = [(24, "24시간"), (2, "2시간")]

    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String

    public init(id: String, fireDate: Date, title: String, body: String) {
        self.id = id
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }

    public static func plan(for info: ProvisioningInfo?, now: Date = Date()) -> [ExpiryReminder] {
        guard let info, info.isFreeAccount else { return [] }
        return offsets.compactMap { offset in
            let fire = info.expirationDate.addingTimeInterval(-Double(offset.hours) * 3600)
            guard fire > now else { return nil }
            return ExpiryReminder(
                id: "\(idPrefix)\(offset.hours)h",
                fireDate: fire,
                title: "ListenClear 설치가 \(offset.label) 뒤 만료됩니다",
                body: "Mac 자동 재설치를 켜 두었다면 Mac이 알아서 다시 설치합니다(Mac 켜 둠, 같은 Wi-Fi). "
                    + "켜지 않았다면 Mac에서 ./tools/setup-mac.sh --skip-tests --renew 를 실행해 주세요. 노트·기록을 유지한 채 7일 연장됩니다."
            )
        }
    }
}
