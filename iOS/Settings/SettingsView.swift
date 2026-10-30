import SwiftUI
import ListenCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var settings: AppSettings
    @State private var reminderDates: [Date] = []

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 (E) a h:mm"
        return f
    }()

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
                    Toggle("엔진 실패 시 다른 엔진으로 자동 전환", isOn: $settings.autoFallback)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("듣기 언어")
                        Picker("듣기 언어", selection: Binding(
                            get: { settings.listeningLanguage },
                            set: { model.setListeningLanguage($0) }
                        )) {
                            ForEach(ListeningLanguage.allCases, id: \.self) { language in
                                Text(language.label).tag(language)
                            }
                        }
                        .pickerStyle(.segmented)
                        .disabled(model.isRecording || model.isFinishing)
                    }
                    Toggle(isOn: Binding(get: { model.standby }, set: { model.setStandby($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Watch 대기 모드")
                            Text("켜 두면 iPhone이 잠겨 있어도 Watch에서 녹음을 시작할 수 있습니다. 앱을 다시 실행해도 유지됩니다.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: Binding(get: { settings.watchAutoRecord }, set: { model.setWatchAutoRecord($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Watch 앱을 열면 바로 녹음")
                            Text("컴플리케이션·제어 센터·앱 아이콘 어느 것으로 열어도 바로 녹음을 시작합니다. 손목을 들어 화면이 다시 켜질 때는 시작하지 않습니다.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("인식")
                } footer: {
                    Text("입력 마이크는 녹음 버튼을 누른 기기로 자동 선택됩니다. iPhone에서 누르면 iPhone 마이크, Watch에서 누르면 Watch 마이크로 녹음합니다. 듣기 언어는 녹음 버튼을 누를 때의 언어로 받아쓰며, 실시간 화면의 EN/中 버튼과 같은 설정입니다(녹음 중에는 바꿀 수 없음). 중국어에서는 단어를 길게 누르면 네이버 중국어사전 뜻(없으면 DeepL 한국어 뜻)이 나옵니다. 퀴즈는 영어 노트만 출제합니다.")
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
                        Stepper(settings.listeningLanguage == .mandarin
                                ? "최대 길이 \(settings.customMaxWords)단어 (중국어 \(Int((Double(settings.customMaxWords) * 1.5).rounded()))자)"
                                : "최대 단어 수 \(settings.customMaxWords)단어",
                                value: $settings.customMaxWords, in: 6...40)
                    } else {
                        Text(settings.segmentConfig.summary(for: settings.listeningLanguage)).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("발화 구분")
                } footer: {
                    Text("녹음 중에 바꾸면 다음 발화 단위부터 적용됩니다. 끊긴 이유는 기록 상세 화면의 공유 → ‘로그 CSV 내보내기’에서 확인할 수 있습니다.")
                }

                Section {
                    Picker("번역 엔진", selection: $settings.translationEngine) {
                        ForEach(TranslationEngine.allCases) { engine in
                            Text(engine.isAvailable ? engine.label : "\(engine.label) (준비 중)")
                                .tag(engine)
                                .selectionDisabled(!engine.isAvailable)
                        }
                    }
                    Toggle("번역 켜기 (iPhone·Watch 연동)", isOn: Binding(get: { model.autoTranslate },
                                                                  set: { model.setAutoTranslate($0) }))
                    APIKeyEditor(key: .deepl, placeholder: "DeepL API 키 입력 (끝이 :fx이면 무료 키)")
                } header: {
                    Text("번역")
                } footer: {
                    Text("번역을 켜 두면 끌 때까지 모든 문장을 원문 아래에 한국어로 보여 줍니다. iPhone·Watch 어느 쪽에서 켜고 꺼도 함께 바뀝니다. 문장마다 1:1로 옮기며, 결과 개수가 원문과 다르면 표시하지 않습니다.")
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
                    Text("엔진 응답 지연, 확정 지연, Watch 화면 유지 상태 등 속도·발화 구분·연결 점검에 쓰는 측정값입니다.")
                }

                Section("개발자") {
                    VStack(alignment: .leading) {
                        Text("무음 판정 기준 \(Int(settings.silenceThresholdDB)) dBFS")
                        Slider(value: $settings.silenceThresholdDB, in: -65 ... -25, step: 1)
                    }
                }

                Section {
                    ExpiryBanner()
                    if let info = ProvisioningProfileReader.current(), info.isFreeAccount {
                        LabeledContent("만료 일시", value: Self.dateFormatter.string(from: info.expirationDate))
                        if reminderDates.isEmpty {
                            Text("예약된 만료 알림이 없습니다. 알림 권한을 확인해 주세요(설정 앱 > 알림 > ListenClear).")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            ForEach(reminderDates, id: \.self) { date in
                                LabeledContent("알림 예약", value: Self.dateFormatter.string(from: date))
                            }
                        }
                    } else {
                        Text("무료 계정 설치가 아니거나(유료 계정) 서명 정보를 읽을 수 없어 만료 안내를 표시하지 않습니다.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("알림 미리 보기 (5초 뒤)") { ExpiryNotifier.shared.preview() }
                } header: {
                    Text("설치 만료")
                } footer: {
                    Text("무료 계정은 7일마다 다시 설치해야 합니다. 만료 24시간 전·2시간 전에 알림이 오며, iPhone이 잠겨 있으면 Watch로도 옵니다. Mac 자동 재설치를 켜 두면 Mac이 만료 2일 전부터 알아서 다시 설치합니다.")
                }
                .onAppear { ExpiryNotifier.shared.pendingDates { reminderDates = $0 } }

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
