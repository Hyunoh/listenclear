import SwiftUI
import ListenCore

/// 노트 탭 (PRD F3-1): 사전에서 저장한 단어·표현을 날짜별로 보여 준다. 항목마다 삭제 버튼(밀어서 삭제도 가능).
struct NotesView: View {
    @ObservedObject var notes: NoteStore
    @State private var pendingDelete: NoteItem?

    var body: some View {
        NavigationStack {
            List {
                if notes.items.isEmpty {
                    Text("실시간 화면이나 기록 화면에서 ‘범위 선택’을 켠 뒤 단어를 누르고, 사전 결과에서 ‘노트에 저장’을 누르면 여기에 날짜별로 모입니다.")
                        .foregroundStyle(.secondary)
                }
                ForEach(notes.days) { day in
                    Section {
                        ForEach(day.items) { item in
                            NoteRow(item: item) { pendingDelete = item }
                                .swipeActions {
                                    Button(role: .destructive) { notes.delete(item.id) } label: {
                                        Label("삭제", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text("\(Self.dayFormatter.string(from: day.day)) · \(day.items.count)개")
                    }
                }
            }
            .navigationTitle("노트")
            .confirmationDialog(
                "‘\(pendingDelete?.expression ?? "")’을(를) 노트에서 삭제할까요?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("삭제", role: .destructive) {
                    if let item = pendingDelete { notes.delete(item.id) }
                    pendingDelete = nil
                }
                Button("취소", role: .cancel) { pendingDelete = nil }
            }
        }
    }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "yyyy년 M월 d일 (E)"
        return f
    }()
}

private struct NoteRow: View {
    let item: NoteItem
    let onDelete: () -> Void
    @State private var browser: BrowserPage?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if item.isMandarin {
                        Text("中")
                            .font(.caption2.bold())
                            .padding(.horizontal, 5)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.mandarinRed.opacity(0.15)))
                            .foregroundStyle(Color.mandarinRed)
                    }
                    Text(item.expression).font(.headline)
                    if let pinyin = item.pinyin, !pinyin.isEmpty {
                        Text(pinyin).font(.subheadline).foregroundStyle(Color.lcAccent)
                    }
                    if let pos = item.partOfSpeech { Text(pos).font(.caption.italic()).foregroundStyle(.secondary) }
                    if item.source == .ai {
                        Text("AI").font(.caption2.bold()).foregroundStyle(.orange)
                    }
                }
                if let korean = item.korean, !korean.isEmpty {
                    Text(korean).font(.subheadline).foregroundStyle(Color.lcAccent)
                }
                Text(item.definition).font(.subheadline)
                if !item.heardSentence.isEmpty {
                    Text("“\(item.heardSentence)”")
                        .font(item.isMandarin ? .footnote : .system(.footnote, design: .serif))
                        .italic(!item.isMandarin)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if item.isMandarin {
                    HStack(spacing: 8) {
                        Text("출처: \(item.source.label)").font(.caption2).foregroundStyle(.secondary)
                        Button("네이버 사전") { browser = BrowserPage(url: NaverZhParser.searchURL(item.expression)) }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.naverGreen)
                            .buttonStyle(.borderless)
                    }
                }
            }
            Spacer(minLength: 4)
            Button(action: onDelete) {
                Image(systemName: "trash").foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(item.expression) 삭제")
        }
        .padding(.vertical, 2)
        .sheet(item: $browser) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
    }
}
