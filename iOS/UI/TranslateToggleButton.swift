import SwiftUI

/// 번역 켜짐/꺼짐 작은 버튼 (실시간·기록 상세 공용, Watch 번역과 연동)
/// 켜져 있으면 파란 바탕, 꺼져 있으면 흰 바탕에 테두리.
struct TranslateToggleButton: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(isOn ? "번역 켜짐" : "번역 꺼짐")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 11)
                .frame(height: 28)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(Capsule().fill(isOn ? Color.lcAccent : Color(.systemBackground)))
                .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color(.separator)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "번역 끄기" : "번역 켜기")
        .accessibilityHint("iPhone과 Watch의 번역이 함께 켜지고 꺼집니다. 켜 두면 끌 때까지 모든 문장을 번역합니다.")
    }
}
