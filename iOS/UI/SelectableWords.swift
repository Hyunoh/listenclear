import SwiftUI
import UIKit

/// 받아쓴 문장을 단어 단위로 배치해 보여 준다 (PRD F3, 2026-10-20 개편).
/// - 단어를 **길게 누르면**(0.35초) 그 단어를, 누른 채 옆으로 끌면 처음 단어부터 손가락이 있는 단어까지를
///   손을 뗄 때 바로 조회한다. 별도의 ‘범위 선택’ 모드는 없다.
/// - 짧게 누르기: `onTapWord`가 있으면 누른 단어 번호를 알려 주고(기록 문단에서 그 문장 다시 듣기),
///   없으면 이 뷰가 받지 않으므로 부모가 다시 듣기 등에 쓴다.
/// - 끄는 동안에는 화면 스크롤을 잠시 멈춘다 → onSelectingChange
struct SelectableWords: View {
    let words: [String]
    var font: Font = .system(.title3, design: .serif)
    /// 단어 사이 간격 (중국어는 띄어쓰기가 없으므로 0)
    var wordSpacing: CGFloat = 5
    var color: Color = .primary
    /// 이 범위의 단어만 강조색으로 그린다 (문단 안에서 재생 중인 문장)
    var accented: Range<Int>?
    /// 조회 중인 범위 (시트가 열려 있는 동안 강조)
    var highlighted: ClosedRange<Int>?
    /// 문장 끝에 붙이는 이어짐 표시 등 (고를 수 없음)
    var trailing: String?
    /// nil이면 단어를 고를 수 없다 (평소 화면)
    var onSelect: ((ClosedRange<Int>) -> Void)?
    /// 길게 눌러 범위를 고르기 시작하면 true, 끝나면 false (부모가 스크롤을 잠시 멈추는 데 쓴다)
    var onSelectingChange: ((Bool) -> Void)?
    /// 단어를 짧게 누르면 호출 (nil이면 짧게 누르기를 부모에게 넘긴다)
    var onTapWord: ((Int) -> Void)?

    @State private var frames: [Int: CGRect] = [:]
    @State private var anchor: Int?
    @State private var dragRange: ClosedRange<Int>?
    @State private var space = UUID()
    /// 길게 누른 뒤 손을 뗄 때 짧게 누르기로 한 번 더 처리되지 않게 막는다
    @State private var suppressTapUntil = Date.distantPast

    var body: some View {
        WordFlowLayout(spacing: wordSpacing, lineSpacing: 4) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                Text(word)
                    .font(font)
                    .foregroundStyle(accented?.contains(index) == true ? Color.lcAccent : color)
                    .padding(.horizontal, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(isSelected(index) ? Color.lcAccent.opacity(0.22) : Color.clear)
                    )
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(key: WordFramesKey.self, value: [index: geo.frame(in: .named(space))])
                        }
                    )
            }
            if let trailing {
                Text(trailing).font(font).foregroundStyle(.orange)
            }
        }
        .coordinateSpace(name: space)
        .onPreferenceChange(WordFramesKey.self) { frames = $0 }
        .contentShape(Rectangle())
        // 여러 단어 고르기는 UIKit의 길게 누르기 인식기로 처리한다.
        // SwiftUI 끌기(Drag) 제스처는 화면 스크롤과 손가락을 다퉈 스크롤을 막았다(2026-10-15 실측).
        // 길게 누르기 인식기는 0.3초 안에 손가락이 움직이면 실패하므로 그때는 스크롤이 그대로 동작하고,
        // 0.3초 가만히 누른 뒤에는 손가락 위치를 계속 알려 주므로 끌어서 범위를 고를 수 있다.
        .gesture(RangePressRecognizer(enabled: onSelect != nil) { state, point in
            handleRangePress(state, at: point)
        })
        .gesture(SpatialTapGesture(coordinateSpace: .named(space)).onEnded { value in
            guard Date() >= suppressTapUntil, let index = wordIndex(at: value.location) else { return }
            onTapWord?(index)
        }, isEnabled: onTapWord != nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(onSelect == nil ? "" : "단어를 길게 누르면 사전에서 찾습니다. 길게 누른 채 끌면 여러 단어를 고릅니다.")
    }

    private func handleRangePress(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began:
            suppressTapUntil = .distantFuture
            onSelectingChange?(true)
            if let index = wordIndex(at: point) {
                anchor = index
                dragRange = index...index
            }
        case .changed:
            guard let index = wordIndex(at: point) else { return }
            if anchor == nil { anchor = index }
            if let anchor { dragRange = min(anchor, index)...max(anchor, index) }
        case .ended:
            suppressTapUntil = Date().addingTimeInterval(0.4)
            finishDrag()
            onSelectingChange?(false)
        case .cancelled, .failed:
            suppressTapUntil = Date().addingTimeInterval(0.4)
            anchor = nil
            dragRange = nil
            onSelectingChange?(false)
        default:
            break
        }
    }

    private func finishDrag() {
        if let dragRange { onSelect?(dragRange) }
        anchor = nil
        dragRange = nil
    }

    private func isSelected(_ index: Int) -> Bool {
        (dragRange ?? highlighted)?.contains(index) ?? false
    }

    /// 손가락 위치의 단어 (단어 사이 빈칸이면 같은 줄의 가장 가까운 단어)
    private func wordIndex(at point: CGPoint) -> Int? {
        if let hit = frames.first(where: { $0.value.insetBy(dx: -3, dy: -3).contains(point) }) { return hit.key }
        let sameLine = frames.filter { point.y >= $0.value.minY - 4 && point.y <= $0.value.maxY + 4 }
        let pool = sameLine.isEmpty ? frames : sameLine
        return pool.min { distance($0.value, point) < distance($1.value, point) }?.key
    }

    private func distance(_ rect: CGRect, _ p: CGPoint) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX)
        let dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return dx * dx + dy * dy
    }
}

/// 0.3초 길게 누른 뒤 손가락 위치를 계속 알려 주는 인식기 (단어 배치 영역 기준 좌표)
private struct RangePressRecognizer: UIGestureRecognizerRepresentable {
    var enabled: Bool
    var onUpdate: (UIGestureRecognizer.State, CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.35
        recognizer.allowableMovement = 8
        recognizer.isEnabled = enabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        onUpdate(recognizer.state, context.converter.localLocation)
    }
}

private struct WordFramesKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}
