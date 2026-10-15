import SwiftUI

/// 단어를 누르거나 길게 누른 채 끌어서 고를 수 있는 문장 (PRD F3: 탭·드래그로 사전 조회)
/// - 단어 탭: 그 단어를 바로 조회
/// - 길게 누른 뒤 끌기: 처음 단어부터 손가락이 있는 단어까지 범위를 골라, 손을 떼면 조회
struct SelectableWords: View {
    let words: [String]
    var font: Font = .system(.title3, design: .serif)
    var color: Color = .primary
    /// 조회 중인 범위 (시트가 열려 있는 동안 강조)
    var highlighted: ClosedRange<Int>?
    /// 문장 끝에 붙이는 이어짐 표시 등 (고를 수 없음)
    var trailing: String?
    /// nil이면 단어를 고를 수 없다 (평소 화면)
    var onSelect: ((ClosedRange<Int>) -> Void)?
    /// 길게 눌러 범위를 고르기 시작하면 true, 끝나면 false (부모가 스크롤을 잠시 멈추는 데 쓴다)
    var onSelectingChange: ((Bool) -> Void)?

    @State private var frames: [Int: CGRect] = [:]
    @State private var anchor: Int?
    @State private var dragRange: ClosedRange<Int>?
    @State private var space = UUID()
    /// 길게 눌러 끈 직후 손을 뗄 때 탭으로도 인식되는 것을 막는다
    @State private var suppressTapUntil = Date.distantPast
    /// 길게 눌러 범위를 고르는 중 (제스처가 끝나거나 취소되면 자동으로 false가 된다)
    @GestureState private var pressing = false

    var body: some View {
        WordFlowLayout(spacing: 5, lineSpacing: 4) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                Text(word)
                    .font(font)
                    .foregroundStyle(color)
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
        // 스크롤과 함께 인식되도록 simultaneous로 붙인다. 손가락을 바로 움직이면 스크롤,
        // 0.3초 가만히 누르고 있으면 범위 선택이 시작되고 그동안 부모가 스크롤을 멈춘다.
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.3)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(space)))
                .updating($pressing) { value, state, _ in
                    if case .second(true, _) = value { state = true }
                }
                .onChanged { value in
                    guard case .second(true, let drag?) = value, let index = wordIndex(at: drag.location) else { return }
                    if anchor == nil { anchor = wordIndex(at: drag.startLocation) ?? index }
                    if let anchor { dragRange = min(anchor, index)...max(anchor, index) }
                }
                .onEnded { _ in finishDrag() },
            including: onSelect == nil ? .subviews : .all
        )
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .named(space)).onEnded { value in
                guard dragRange == nil, Date() > suppressTapUntil else { return }
                if let index = wordIndex(at: value.location) { onSelect?(index...index) }
            },
            including: onSelect == nil ? .subviews : .all
        )
        .onChange(of: pressing) { _, isPressing in
            onSelectingChange?(isPressing)
            // 제스처가 취소된 경우에도 정리한다 (정상 종료면 onEnded에서 이미 처리됨)
            if !isPressing { DispatchQueue.main.async { finishDrag() } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(onSelect == nil ? "" : "단어를 누르면 사전에서 찾습니다. 길게 누른 채 끌면 여러 단어를 고릅니다.")
    }

    private func finishDrag() {
        suppressTapUntil = Date().addingTimeInterval(0.4)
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

private struct WordFramesKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// 단어를 왼쪽부터 채우고 넘치면 다음 줄로 넘기는 배치
struct WordFlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height)),
                                      proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
