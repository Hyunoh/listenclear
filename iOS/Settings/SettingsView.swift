import SwiftUI
import ListenCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings
    @State private var deepgramKey = ""
    @State private var keyStatus = KeychainStore.masked(.deepgram)

    var body: some View {
        NavigationStack {
            Form {
                Section("입력·인식") {
                    Picker("입력 마이크", selection: $settings.inputSource) {
                        ForEach(InputSource.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("인식 엔진", selection: Binding(
                        get: { settings.engine },
                        set: { model.switchEngine($0) }
                    )) {
                        Text(EngineKind.apple.label).tag(EngineKind.apple)
                        Text(EngineKind.deepgram.label).tag(EngineKind.deepgram)
                    }
                    Toggle("클라우드 실패 시 온디바이스로 전환", isOn: $settings.autoFallback)
                    Toggle(isOn: Binding(get: { model.standby }, set: { model.setStandby($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Watch 대기 모드")
                            Text("켜 두면 iPhone이 잠겨 있어도 Watch에서 녹음을 시작할 수 있습니다.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Picker("발화 구분", selection: $settings.segmentPreset) {
                        ForEach(SegmentPreset.allCases, id: \.self) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    if settings.segmentPreset == .custom {
                        VStack(alignment: .leading) {
                            Text("쉼 기준 \(String(format: "%.1f", settings.customPauseSec))초")
                            Slider(value: $settings.customPauseSec, in: 0.2...1.5, step: 0.1)
                        }
                        VStack(alignment: .leading) {
                            Text("최대 시간 \(Int(settings.customMaxSec))초")
                            Slider(value: $settings.customMaxSec, in: 2...15, step: 1)
                        }
                        Stepper("최대 단어 수 \(settings.customMaxWords)단어", value: $settings.customMaxWords, in: 6...40)
                    } else {
                        Text(settings.segmentConfig.summary).foregroundStyle(.secondary)
                    }
                    Toggle("확정 이유 표시", isOn: $settings.showCommitReason)
                } header: {
                    Text("발화 구분")
                } footer: {
                    Text("녹음 중에 바꾸면 다음 발화 단위부터 적용됩니다. ‘확정 이유 표시’를 켜면 받아쓰기 문장 아래에 끊긴 이유가 표시됩니다.")
                }

                Section {
                    if let keyStatus {
                        LabeledContent("Deepgram", value: keyStatus)
                    }
                    SecureField("Deepgram API 키 입력", text: $deepgramKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Button("저장") {
                            KeychainStore.set(deepgramKey, for: .deepgram)
                            deepgramKey = ""
                            keyStatus = KeychainStore.masked(.deepgram)
                        }
                        .disabled(deepgramKey.isEmpty)
                        Spacer()
                        Button("삭제", role: .destructive) {
                            KeychainStore.set(nil, for: .deepgram)
                            keyStatus = nil
                        }
                        .disabled(keyStatus == nil)
                    }
                    .buttonStyle(.borderless)
                } header: {
                    Text("API 키 (이 기기 Keychain에 암호화 저장)")
                } footer: {
                    Text("DeepL·Anthropic·OpenAI 키는 번역·AI 풀이 기능과 함께 Phase 1 이후에 추가됩니다.")
                }

                Section("개발자") {
                    Toggle("지연·발화 통계 표시", isOn: $settings.showDiagnostics)
                    VStack(alignment: .leading) {
                        Text("무음 판정 기준 \(Int(settings.silenceThresholdDB)) dBFS")
                        Slider(value: $settings.silenceThresholdDB, in: -65 ... -25, step: 1)
                    }
                }

                Section("정보") {
                    LabeledContent("단계", value: "Phase 0 · 기술 검증")
                    LabeledContent("Watch 연결", value: model.watchReachable ? "연결됨" : "연결 안 됨")
                    Text(model.watchStatus).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("설정")
        }
    }
}
