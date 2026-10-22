import SwiftUI
import ListenCore

/// 무료 Apple 계정으로 설치한 경우, 앱 만료까지 남은 기간을 보여 준다 (PRD F9).
/// 유료 계정이거나 서명 정보가 없으면(시뮬레이터 등) 표시하지 않는다.
/// 설정 탭에 표시하고, 만료 24시간 이내이면 실시간 화면 위에도 표시한다.
struct ExpiryBanner: View {
    private let info = ProvisioningProfileReader.current()

    var body: some View {
        if let info, info.isFreeAccount {
            let remaining = info.remaining()
            let urgent = remaining < 24 * 3600
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "clock.badge.exclamationmark")
                Text("무료 계정 · 설치 만료까지 **\(info.remainingText())**. 만료 전에 Mac에서 `./tools/setup-mac.sh --skip-tests --renew`를 실행하면 기록을 유지한 채 7일 연장됩니다.")
            }
            .font(.footnote)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(urgent ? Color.red.opacity(0.15) : Color.orange.opacity(0.18))
            )
            .foregroundStyle(urgent ? Color.red : Color.brown)
        }
    }
}
