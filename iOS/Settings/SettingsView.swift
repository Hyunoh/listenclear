import SwiftUI
import ListenCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        NavigationStack {
            Form {
                Section {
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
                            Text("켜 두면 iPhone이 잠겨 있어도 Watch에서 녹음을 시작할 수 있습니다. 앱을 다시 실행해도 유지됩니다.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("인식")
                } footer: {
                    Text("입력 마이크는 녹음 버튼을 누른 기기로 자동 선택됩니다. iPhone에서 누르면 iPhone 마이크, Watch에서 누르면 Watch 마이크로 녹음합니다.")
                }

                Section {
                    Picker("발화 구분", selection: $settings.segmentPreset) {
                        ForEach(SegmentPreset.allCases, id: \.self) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    if settings.segmentPreset == .custom {
                        VStack(alignment: .leading) {
                            Text("쉼 기준(문장부호 없을 때) \(String(format: "%.1f", settings.customPauseSec))초")
                            Slider(value: $settings.customPauseSec, in: 0.4...4.0, step: 0.1)
                        }
                        VStack(alignment: .leading) {
                            Text("최대 시간 \(Int(settings.customMaxSec))초")
                            Slider(value: $settings.customMaxSec, in: 2...15, step: 1)
                        }
                        Stepper("최대 단어 수 \(settings.customMaxWords)단어", value: $settings.customMaxWords, in: 6...40)
                    } else {
                        Text(settings.segmentConfig.summary).foregroundStyle(.secondary)
                    }
                    Toggle("확정 이유 표시 (기록 상세)", isOn: $settings.showCommitReason)
                } header: {
                    Text("발화 구분")
                } footer: {
                    Text("녹음 중에 바꾸면 다음 발화 단위부터 적용됩니다. ‘확정 이유 표시’를 켜면 기록 탭의 세션 상세 화면에서 문장마다 끊긴 이유가 표시됩니다(실시간 화면에는 표시하지 않음).")
                }

                Section {
                    Picker("번역 엔진", selection: $settings.translationEngine) {
                        ForEach(TranslationEngine.allCases) { engine in
                            Text(engine.isAvailable ? engine.label : "\(engine.label) (준비 중)")
                                .tag(engine)
                                .selectionDisabled(!engine.isAvailable)
                        }
                    }
                    Toggle("번역을 원문 아래에 표시", isOn: $settings.showTranslation)
                    APIKeyEditor(key: .deepl, placeholder: "DeepL API 키 입력 (끝이 :fx이면 무료 키)")
                } header: {
                    Text("번역")
                } footer: {
                    Text("번역은 ‘전체 번역’ 또는 Watch의 ‘번역’ 버튼을 눌렀을 때만 실행됩니다. 문장마다 1:1로 옮기며, 결과 개수가 원문과 다르면 표시하지 않습니다. 문장을 길게 누르면 그 문장만 번역할 수 있습니다.")
                }

                Section {
                    Picker("모델", selection: $settings.claudeModel) {
                        ForEach(ClaudeAPI.Model.allCases) { Text($0.label).tag($0) }
                    }
                    APIKeyEditor(key: .anthropic, placeholder: "Anthropic API 키 입력 (sk-ant-…)")
                } header: {
                    Text("AI 풀이 (Claude)")
                } footer: {
                    Text("Oxford Learner's 사전에 없는 단어·숙어를 들은 문장에 맞게 풀이합니다. 사전 결과 화면에서 ‘이 문장에서의 뜻 AI에게 묻기’에도 쓰입니다. 키가 없으면 사전 결과만 표시합니다.")
                }

                Section {
                    APIKeyEditor(key: .deepgram, placeholder: "Deepgram API 키 입력")
                } header: {
                    Text("음성 인식 API 키")
                } footer: {
                    Text("API 키는 이 기기의 Keychain에 암호화되어 저장됩니다. OpenAI 키는 해당 기능과 함께 추가됩니다.")
                }

                Section {
                    DiagnosticsPanel()
                } header: {
                    Text("진단 (현재·마지막 세션)")
                } footer: {
                    Text("엔진 응답 지연, 확정 지연, 확정 이유 분포 등 속도·발화 구분 조정에 쓰는 측정값입니다.")
                }

                Section("개발자") {
                    VStack(alignment: .leading) {
                        Text("무음 판정 기준 \(Int(settings.silenceThresholdDB)) dBFS")
                        Slider(value: $settings.silenceThresholdDB, in: -65 ... -25, step: 1)
                    }
                }

                Section {
                    ExpiryBanner()
                    if ProvisioningProfileReader.current()?.isFreeAccount != true {
                        Text("무료 계정 설치가 아니거나(유료 계정) 서명 정보를 읽을 수 없어 만료 안내를 표시하지 않습니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("설치 만료")
                }

                Section("정보") {
                    LabeledContent("단계", value: "Phase 1·4 진행 중")
                    LabeledContent("Watch 연결", value: model.watchReachable ? "연결됨" : "연결 안 됨")
                    Text(model.watchStatus).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("설정")
        }
    }
}

/// API 키 입력·저장·삭제 (Keychain)
private struct APIKeyEditor: View {
    let key: KeychainStore.Key
    let placeholder: String
    @State private var input = ""
    @State private var status: String?

    var body: some View {
        Group {
            LabeledContent(key.label, value: status ?? "등록 안 됨")
            SecureField(placeholder, text: $input)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            HStack {
                Button("저장") {
                    KeychainStore.set(input, for: key)
                    input = ""
                    status = KeychainStore.masked(key)
                }
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
                Button("삭제", role: .destructive) {
                    KeychainStore.set(nil, for: key)
                    status = nil
                }
                .disabled(status == nil)
            }
            .buttonStyle(.borderless)
        }
        .onAppear { status = KeychainStore.masked(key) }
    }
}
