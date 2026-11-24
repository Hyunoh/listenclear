# ListenClear (가칭) — 기술 요구사항 정의서 (TRD)

| 항목 | 내용 |
|---|---|
| 문서 버전 | v1.1 (발화 단위 구분 추가) |
| 작성일 | 2026-10-14 |
| 관련 문서 | [PRD.md](PRD.md) |

> 외부 API(Deepgram, OpenAI Realtime, DeepL, Anthropic)의 엔드포인트와 파라미터는 작성일 기준으로 정리했다. 구현할 때 각 공식 문서와 다시 대조해 확정한다.

---

## 1. 시스템 개요

### 1.1 역할 분담
| 기기 | 역할 |
|---|---|
| **Apple Watch** | 마이크 캡처(기본 입력), 녹음 제어, 실시간 원문 표시, 단어 탭 조회·저장, 문장 번역 보기 |
| **iPhone** | 오디오 수신·중계, 음성 인식 엔진 실행, 녹음 파일 저장, 사전·번역·LLM 호출, 데이터 저장, 노트·퀴즈, 설정 |
| **Mac** (개발용) | 빌드, 7일 주기 자동 재설치 (무료 계정 기간 한정) |

### 1.2 데이터 흐름
```
┌──────────── Apple Watch ────────────┐          ┌──────────────────── iPhone ─────────────────────┐
│ AVAudioEngine 입력 탭                 │          │ PhoneSessionManager                              │
│  → 16kHz mono Int16 변환              │  PCM     │  → AudioPipeline ─┬─ EngineRouter ─ STT 엔진     │
│  → 100ms 청크 + 헤더(seq, t0)         │ ───────▶ │                   ├─ AudioFileWriter (m4a)       │
│  → WCSession.sendMessageData          │          │                   └─ (iPhone 마이크 모드 시 동일) │
│                                       │          │ TranscriptStore (SwiftData)                      │
│ TranscriptView  ◀─────────────────────│ ◀─────── │  → interim/final 문장 전송 (t0 에코 포함)        │
│ 단어 탭 → lookupRequest ──────────────│ ───────▶ │ DictionaryService → 응답                         │
└───────────────────────────────────────┘          └──────────────────────────────────────────────────┘
```

**Watch가 클라우드에 직접 연결하지 않는 이유**: watchOS는 `URLSessionWebSocketTask` 같은 저수준 네트워킹을 제한한다(Apple TN3135). 이런 연결은 오디오 스트리밍 앱 등 일부 경우에만 허용된다. 그래서 iPhone이 실시간 스트림을 중계한다.

---

## 2. 기술 스택

| 영역 | 선택 | 비고 |
|---|---|---|
| 언어 | Swift 6 (strict concurrency) | |
| UI | SwiftUI | iOS·watchOS 공용 컴포넌트 일부 공유 |
| 최소 버전 | **iOS 26.0 / watchOS 10.0** | watchOS 10.6.2(아내 Watch) 대응. watchOS 11 이상 전용 API 사용 금지 |
| 프로젝트 생성 | XcodeGen (`project.yml`) | 이름·Bundle ID·Team을 변수로 관리 |
| 외부 패키지 | SwiftSoup (HTML 파싱) | SPM |
| 공용 로직 | `ListenCore` 로컬 Swift Package | UI·Apple 프레임워크에 의존하지 않는 순수 로직. Linux/macOS에서 `swift test` 가능 |
| 저장 | SwiftData (iOS), 오디오 파일은 Application Support | Watch는 영구 저장소를 쓰지 않음(오프라인 버퍼 파일만 사용) |
| 비밀 | Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) | 잠금 중에도 클라우드 호출 가능 |
| 무료 계정 호환 | App Groups, iCloud, Push 미사용 | 무료 프로비저닝 제약 회피 |

---

## 3. 모듈 구조

```
ListenClear/
├── project.yml
├── Packages/ListenCore/                 # 순수 Swift (Linux 테스트 가능)
│   ├── Sources/ListenCore/
│   │   ├── Protocol/       WCMessage.swift, AudioChunkHeader.swift
│   │   ├── Transcript/     SegmentTimeline.swift (샘플 수 ↔ 시간, 엔진 오프셋),
│   │   │                   SegmentPolicy.swift (발화 단위 확정), SegmentMetric.swift
│   │   ├── Dictionary/     OxfordHTMLParser.swift, DictionaryEntry.swift
│   │   ├── Translation/    TranslationValidator.swift, TranslationPrompt.swift
│   │   ├── Quiz/           QuizSetBuilder.swift, QuestionGenerator.swift, SeededRNG.swift
│   │   ├── Provisioning/   ProvisioningProfileReader.swift
│   │   └── Latency/        LatencyStats.swift
│   └── Tests/ListenCoreTests/ (+ Fixtures/*.html, *.mobileprovision)
├── iOS/
│   ├── App/               ListenClearApp.swift, RootTabView.swift
│   ├── Audio/             AudioSource.swift, PhoneMicSource.swift, WatchStreamSource.swift,
│   │                      AudioPipeline.swift, AudioFileWriter.swift, SegmentPlayer.swift
│   ├── Speech/            TranscriptionEngine.swift, EngineRouter.swift,
│   │                      AppleSpeechEngine.swift, DeepgramEngine.swift, OpenAIRealtimeEngine.swift
│   ├── Dictionary/        OxfordLearnersClient.swift, LemmaResolver.swift, DictionaryService.swift
│   ├── LLM/               LLMClient.swift, AnthropicClient.swift, OpenAIClient.swift,
│   │                      ContextExplainer.swift, NoteEnricher.swift
│   ├── Translation/       TranslationProvider.swift, DeepLProvider.swift, LLMTranslationProvider.swift
│   ├── Notes/             NotesView.swift, NoteService.swift
│   ├── Quiz/              QuizSetListView.swift, QuizPlayView.swift, QuizResultView.swift
│   ├── Storage/           Models.swift (SwiftData), AudioFileStore.swift
│   ├── Connectivity/      PhoneSessionManager.swift
│   ├── Provisioning/      ExpiryMonitor.swift (알림 예약·배너)
│   ├── Settings/          SettingsView.swift, KeychainStore.swift, AppSettings.swift
│   └── UI/                LiveTranscriptView.swift, SelectableTranscriptText.swift,
│                          LookupSheet.swift, SessionListView.swift, SessionDetailView.swift,
│                          EngineChip.swift, ExpiryBanner.swift, LatencyOverlay.swift
├── Watch/
│   ├── App/               ListenClearWatchApp.swift
│   ├── Audio/             WatchMicCapture.swift, OfflineBuffer.swift
│   ├── Connectivity/      WatchSessionManager.swift
│   └── Views/             RecordView.swift, TranscriptView.swift, WordLookupView.swift,
│                          TranslationView.swift, EngineToggleView.swift
├── tools/auto-reinstall/  config.sh, reinstall.sh, install-agent.sh, uninstall-agent.sh,
│                          com.listenclear.reinstall.plist.template
└── docs/                  PRD.md, TRD.md, SETUP.md
```

---

## 4. 오디오 파이프라인

### 4.1 Watch 캡처 (`WatchMicCapture`)
- `AVAudioSession`: category `.record`, mode `.measurement`(신호 처리를 최소화해 지연을 낮춤; Phase 0에서 `.default`와 인식률 비교)
- `AVAudioEngine.inputNode.installTap` → `AVAudioConverter`로 **16kHz / mono / Int16 LE** 변환
- 100ms(1,600 샘플 = 3,200 B) 단위로 청크를 만든다. 청크 크기는 설정값이며 튜닝 대상이다.
- 전송: `WCSession.sendMessageData(_:replyHandler:nil)`. `isReachable == false`이면 `OfflineBuffer`에 기록한다.
- **백그라운드 유지(Phase 0 검증 항목)**
  1. 1안: Info.plist `WKBackgroundModes = [audio]` + 활성 녹음 세션 (화면 꺼짐 시 녹음 지속 여부 확인)
  2. 2안: `WKExtendedRuntimeSession`(physical-therapy 유형) — 개인 사용 전제
  3. 3안: `HKWorkoutSession` — 백그라운드 실행 유지가 가장 확실하지만 배터리·권한 부담이 있음

- **Phase 0 실측 결과 (2026-10-14, Apple Watch Series 9 · watchOS 26.6)**
  - 1안(백그라운드 오디오 모드)과 2안(마인드풀니스 확장 실행 세션): 화면이 어두워지는 순간 Watch→iPhone 통신이 끊겨 녹음이 멈춤
  - **3안(운동 세션 `HKWorkoutSession`) 채택**: 화면이 어두워졌다 켜지기를 반복해도 통신이 끊기지 않고 녹음이 유지됨. 운동 기록은 저장하지 않음
  - 보조 장치: 통신이 끊긴 동안 오디오 최대 60초 보관 후 순서대로 전송, 화면 재활성·앱 재실행 시 녹음 자동 재개, 진단 기록(최근 8개) 표시
- **화면 유지 상태 진단 (2026-10-30)**
  - 배경: 화면이 어두워지면 iPhone 글이 멈췄다가 손목을 들면 한꺼번에 나타나는 현상이 있었다(앱을 다시 실행하자 해결). 대안 방식으로 동작한 것으로 추정되지만 확인할 화면이 없었다.
  - `ScreenKeeper.onModeChange`: 운동 세션 / 대안 방식(이유: 운동 권한 꺼짐(`authorizationStatus == .sharingDenied`)·시작 실패·오류·운동 세션이 중간에 끝남)을 알린다. 녹음 중 시스템이 운동 세션을 끝내면 대안 방식으로 이어간다.
  - Watch는 `watch.status`를 녹음 중 5초마다(ping과 함께), 방식이 바뀔 때, 보관분을 보낸 뒤, 녹음을 마칠 때 보낸다. iPhone 설정 > 진단 ‘Watch 상태’에 표시: 화면 유지 방식, 늦게 보낸 오디오·버린 오디오(초), 대안 방식이면 건강 앱 권한 안내, Watch 최근 기록 8줄(펼침).
  - Watch 녹음 화면: 대안 방식이면 위쪽 줄에 ⚠ 고정 표시(글이 쌓여도 그대로), 누르면 안내 시트.

### 4.2 청크 헤더 (`AudioChunkHeader`, ListenCore)
| 오프셋 | 크기 | 필드 |
|---|---|---|
| 0 | 4 | magic `"LCA1"` |
| 4 | 4 | seq (UInt32 LE) |
| 8 | 8 | t0: Watch 캡처 시각 (Double, Watch 단조 시계 초) |
| 16 | 4 | 샘플 수 (UInt32 LE) |
| 20 | … | PCM Int16 LE |

- iPhone은 seq 누락을 감지하면 무음으로 채워 타임라인을 보존한다.

### 4.3 iPhone 파이프라인 (`AudioPipeline`)
- 입력: `AudioSource` 프로토콜 (`WatchStreamSource` / `PhoneMicSource`)
- 출력 1: `EngineRouter.currentEngine.feed(buffer)`
- 출력 2: `AudioFileWriter` → AAC m4a (16kHz mono, 32kbps — 1시간 약 14MB)
- **세션 타임라인 = 누적 샘플 수 / 16000**. 파일 시간과 문장 시간이 같은 기준을 쓴다.
- **iPhone 백그라운드 유지**: Info.plist `UIBackgroundModes = [audio]`. 세션 동안 `AVAudioSession(.playAndRecord, .default, [.allowBluetooth, .mixWithOthers])`를 활성화하고 iPhone 마이크 탭도 함께 실행한다(보조 녹음 채널; 기본 설정에서는 저장하지 않음). 이렇게 해서 잠금 상태에서도 앱이 계속 실행된다. Phase 0에서 검증한다.

---

## 5. 음성 인식 엔진

### 5.1 공통 인터페이스
```swift
protocol TranscriptionEngine: AnyObject, Sendable {
    var kind: EngineKind { get }                     // .apple, .deepgram, .openai
    func start(sessionOffset: TimeInterval) async throws
    func feed(_ pcm: PCMChunk)                       // 16kHz Int16
    func finish() async
    var events: AsyncStream<TranscriptEvent> { get }  // .interim(text, start, end), .final(...), .error
}
```
- `EngineRouter`는 엔진 전환 시 현재 엔진을 `finish()`하고(남은 결과는 수신), 새 엔진을 `start(sessionOffset: 현재 타임라인)`으로 시작한다. 엔진이 돌려주는 상대 시간에 `sessionOffset`을 더해 세션 시간으로 변환한다.
- 클라우드 엔진 오류(연결 끊김 3초 이상) → 온디바이스로 자동 폴백하고 Watch·iPhone에 토스트로 알린다.

### 5.2 Apple 온디바이스 (`AppleSpeechEngine`)
- `SpeechAnalyzer` + `SpeechTranscriber(locale: en-US, reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])`
- `SpeechTranscriber.isAvailable`가 false인 기기(성능 요건 미달, Apple은 기기 목록을 공개하지 않음)에서는 `DictationTranscriber(contentHints: [], transcriptionOptions: [.punctuation], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])`를 쓴다. 사용자 iPhone SE에서 예약을 넣은 뒤에도 Apple 엔진이 시작되지 않아 추가(2026-10-20).
- 시작할 때마다 `SpeechTranscriber.supportedLocale(equivalentTo:)`로 언어를 확인하고 `AssetInventory.reserve(locale:)`로 예약한다(이미 `reservedLocales`에 있으면 생략, 한도가 차면 이 앱의 다른 예약을 풀고 다시 시도). 예약 없이 모델을 확인하면 “not subscribed to transcription.en” 오류로 시작하지 못한다(2026-10-20 실측). iOS가 오래 쓰지 않은 예약을 풀 수 있어 매번 확인한다.
- 그다음 `AssetInventory.assetInstallationRequest`로 영어 모델 설치를 확인·요청한다(내려받는 동안 “내려받는 중” 안내).
- 자동 전환 안내는 원인과 함께 한 문장으로 보여 준다(예전에는 원인이 ‘전환했습니다’에 덮였다).
- 엔진 시작 실패 시 자동 전환(`EngineRouter.start`, 설정 ‘엔진 실패 시 다른 엔진으로 자동 전환’): Deepgram → Apple, Apple → Deepgram(키가 있을 때).
- 입력 포맷은 `SpeechAnalyzer.bestAvailableAudioFormat`에 맞춰 변환한다.
- volatile 결과 → interim, final 결과 → final. `audioTimeRange`에서 시작·끝 시간을 얻는다.

### 5.3 Deepgram (`DeepgramEngine`)
- `wss://api.deepgram.com/v1/listen?model=nova-3&language=en&encoding=linear16&sample_rate=16000&channels=1&interim_results=true&smart_format=true&punctuate=true&endpointing=300&utterance_end_ms=1000&vad_events=true`
- 헤더 `Authorization: Token <key>`
- 수신 `Results`: `is_final`, `speech_final`, `channel.alternatives[0].transcript`, `start`, `duration`
- 무음 구간에는 5초마다 `{"type":"KeepAlive"}`를 보내고, 종료할 때 `{"type":"CloseStream"}`을 보낸다.

### 5.4 OpenAI Realtime 전사 (`OpenAIRealtimeEngine`)
- Realtime API의 transcription 세션(WebSocket)을 사용한다. 모델은 설정값(기본: 구현 시점의 최신 전사 모델)이다.
- 입력은 pcm16 **24kHz**를 요구하므로 16k → 24k로 리샘플한다.
- delta 이벤트 → interim, completed 이벤트 → final
- 이벤트 이름과 세션 설정 스키마는 구현 시점의 공식 문서로 확정한다.

### 5.5 지연 계측 (`LatencyStats`)
| 지점 | 시계 | 설명 |
|---|---|---|
| t0 | Watch | 청크 캡처 |
| t1 | iPhone | 청크 수신 |
| t2 | iPhone | 해당 오디오를 포함한 첫 interim 수신 |
| t4 | iPhone | 발화 단위 확정 (말이 끝난 시점 대비 확정 지연 = `speechEndToCommitMs`, 5.6 참조) |
| t3 | Watch | 화면 반영 |
- iPhone은 문장 업데이트에 그 문장 최신 오디오 청크의 t0를 에코한다. Watch는 **t3 − t0**(같은 시계)로 종단 지연을 계산한다.
- iPhone 내부 지연은 t2 − t1로 잰다. 전송 지연은 주기적 ping의 RTT/2로 추정한다.
- 최근 50건의 p50/p95를 개발자 오버레이(iPhone)와 Watch 상단 작은 숫자로 표시한다.


### 5.6 발화 단위 구분 (`SegmentPolicy`, ListenCore)

**목적**: 상대방이 쉬지 않고 길게 말해도 일정 시간·길이 안에 "발화 단위"를 확정한다. 그래서 구간 재생, 번역, 사전 문맥이 늦어지지 않게 한다(PRD F1-8~F1-11).

**두 층 구조**
- 표시 층: 엔진의 interim 단어를 받는 즉시 화면에 반영한다(확정을 기다리지 않음).
- 확정 층: `SegmentPolicy`가 단어 스트림과 무음 신호로 발화 단위를 확정한다. `Segment`(7장)는 확정 단위 하나에 대응한다.

**입력과 출력**
```swift
struct TimedWord: Sendable { let text: String; let start: Double; let end: Double
                             let engineFinal: Bool; let trailingPunct: Character? }
struct SegmentPolicyConfig: Sendable, Codable {
    var pauseSec = 2.0, maxSec = 9.0, maxWords = 26   // pauseSec: 문장부호 없이 끝난 말의 쉼 기준
    var punctPauseSec = 0.3, minWords = 2, soloPauseSec = 1.5
    var commitOnSentenceEnd = true, clauseMinWords: Int   // 문장 끝 즉시 확정, 긴 절의 쉼표 확정
    static let fast = …(1.0, 4, 12, 6), balanced = …(2.0, 9, 26, 16), complete = …(2.5, 12, 36, 22)  // 2026-10-15 조정 (이전 균형 0.6/6/18/10)
}
enum CommitReason: String, Codable { case punctuation, pause, maxDuration, maxWords, merged, sessionEnd }
struct CommittedUnit { let words: [TimedWord]; let start: Double; let end: Double
                       let reason: CommitReason; let continues: Bool       // 강제 분할이면 true → "…" 표시
                       let speechEndToCommitMs: Int }
final class SegmentPolicy {
    func ingest(_ words: [TimedWord])                  // 엔진 결과(교정 포함)를 반영
    func silenceTick(now: Double, isSilent: Bool)      // 오디오 RMS 기반 무음 신호 (100ms마다)
    func update(config: SegmentPolicyConfig)           // 다음 단위부터 적용
    var committed: AsyncStream<CommittedUnit> { get }
}
```

**판정 규칙** (우선순위 순)
1. 마지막 단어가 `. ? !`로 끝나고 무음이 `punctPauseSec` 이상 → `punctuation`
2. 무음이 `pauseSec` 이상 → `pause`
   - 무음 판단: 음량 기반(`silenceTick`)과 **엔진 기반**(엔진이 처리를 마친 오디오 구간에 새 단어가 없음)을 함께 사용
2-1. **문장 끝 즉시 확정**: 엔진이 확정한 단어 중 `. ? !`로 끝나는 단어 뒤에 다음 단어가 이미 이어졌으면 그 자리에서 확정 → `punctuation` (최소 단어 수 미만이면 다음 문장과 합침)
2-2. **긴 절의 쉼표**: 엔진이 확정한 단어가 `clauseMinWords` 이상 이어진 뒤 쉼표로 끝나고 다음 단어가 이어졌으면 확정 → `clause` ("…" 표시)
   - 2026-10-14 실측: 쉼 없이 말하는 영상에서 89%가 최대 길이로 분할되고 확정 지연 중앙값이 1.8초여서 추가함
3. 단위 길이(첫 단어 시작 ~ 현재)가 `maxSec` 이상이거나 단어 수가 `maxWords` 이상 → 강제 분할(`maxDuration` / `maxWords`)
   - 분할 위치: 엔진이 확정한(engineFinal) 단어 범위 안에서 뒤에서부터 찾는다. 쉼표로 끝나는 단어 뒤, 또는 접속사 목록(`and, but, so, because, which, that, when, if, or, then, while, although`) 앞이다.
   - 분할 위치가 단위 앞쪽 30% 이내이면 너무 짧으므로 무시한다. 찾지 못하면 마지막 engineFinal 단어 경계에서 자른다.
   - 분할 뒤 남은 단어는 다음 단위의 시작이 된다.
4. 확정 후보 단위가 `minWords` 미만이면 다음 단위와 합친다(`merged`). 단, 무음이 `soloPauseSec` 이상이면 단독으로 확정한다.
5. 세션을 정지하면 남은 단어를 모두 확정한다(`sessionEnd`).

**무음 판정**
- 엔진 결과만으로 판단하면 엔진 응답 지연만큼 확정이 늦어진다. 그래서 iPhone `AudioPipeline`이 100ms 청크마다 RMS를 계산하고(기본 임계값 −45 dBFS, 설정값) `silenceTick`을 호출한다.
- 무음이 기준 시간을 넘었지만 엔진이 아직 해당 오디오의 단어를 확정하지 않았다면, 엔진 final을 최대 400ms 기다린 뒤 그 시점까지의 단어로 확정한다.
- **엔진 지연 보호 (2026-10-30)**: 음량 기준 쉼은 엔진이 처리한 오디오 위치보다 최대 `maxEngineLeadSec`(1.0초)까지만 앞서서 잰다.
  - 엔진 결과가 오지 않아도 `maxEngineWaitSec`(1.5초)보다 오래 기다리지는 않는다.
  - 쉼 시계 = `max(min(현재, 엔진 처리 위치 + 1.0), 현재 − 1.5)`
  - 실측: 소리가 작아 음량으로는 무음이고 엔진 응답이 약 2초 늦은 환경에서, 다음 단어가 아직 도착하지 않았을 뿐인데 ‘쉼’으로 잘렸다. 41개 단위 중 22개가 이렇게 잘렸고, 잘린 뒤 다음 말은 1초 안에 이어졌다.
  - 대가: 엔진이 결과를 보내지 않는 실제 무음에서는 쉼 확정이 최대 1.5초 늦어질 수 있다.

**실측 결과 (2026-10-14, iPhone 마이크 · Deepgram · 균형 프리셋, 쉼 없이 말하는 영어 영상 약 2분 40초)**

| 회차 | 변경 | 단위 수 | 문장 끝·쉼표·쉼 확정 | 강제 분할 | 확정 지연 중간값 | 1초 이내 확정 |
|---|---|---|---|---|---|---|
| 1 | 음량 기반 쉼만 사용 | 44 | 5 | 39 | 1.67초 | 18% |
| 2 | 엔진 기반 쉼 + 문장 끝 즉시 확정 + 쉼표 확정 | 45 | 21 | 24 | 1.47초 | 27% |
| 3 | 미확정 단어도 0.5초 지나면 판단에 사용 | 53 | 43 | 10 | **0.82초** | **60%** |

→ 3회차 기준으로 1차 목표(확정 지연 1초 이내)를 충족해 균형 프리셋을 기본값으로 확정한다. 실제 대화(쉼이 더 많음)와 Watch 마이크 입력에서 다시 측정한다.

**엔진별 단어 타이밍 어댑터**
| 엔진 | 단어 타이밍 출처 |
|---|---|
| Deepgram | `channel.alternatives[0].words[]`(`word`, `start`, `end`, `punctuated_word`). 엔진 자체 endpointing은 짧게(300ms) 두고, 최종 판정은 `SegmentPolicy`가 한다. |
| Apple | `SpeechTranscriber` 결과의 `audioTimeRange` 속성(run 단위) → 단어 단위로 분해 |
| OpenAI | 단어 타임스탬프가 없으면 VAD 이벤트(speech started/stopped)와 delta 수신 시각으로 근사. 구현 시 최신 API의 타임스탬프 제공 여부를 확인한다. |

**엔진 교정 처리**: 엔진이 이미 표시된 interim 단어를 고쳐 보내면 표시 층만 갱신한다. 이미 확정된 단위는 바꾸지 않고, 다음 단위에서 중복된 단어를 시간 범위 기준으로 제거한다.

**설정과 계측**
- `AppSettings.segmentPreset`(`fast`/`balanced`/`complete`/`custom`)과 사용자 지정 값을 두고, 세션 도중 바뀌면 `update(config:)`를 호출한다.
- 확정 이유 배지(`showCommitReason`)는 2026-10-20 화면 개편으로 없앴다. 이유는 세션 CSV(`reason` 열)로만 확인한다.
- 확정 단위마다 `SegmentMetric`(길이, 단어 수, 이유, `speechEndToCommitMs`, 프리셋)을 `Segment`에 저장한다.
- 개발자 메뉴에 평균 길이, 확정 지연 p50/p95, 이유별 비율을 표시하고, 세션별 CSV 내보내기를 제공한다(`ShareLink`).

---

## 6. Watch ↔ iPhone 통신 프로토콜 (`WCMessage`)

`sendMessage`용 딕셔너리는 `["v":1, "type":..., "payload": Data(JSON)]` 형식이다.

| type | 방향 | payload |
|---|---|---|
| `session.start` / `session.stop` | 양방향 | `{inputSource, engine}` |
| `session.state` | iPhone→Watch | `{isRecording, sessionId, engine, elapsed}` |
| `transcript.update` | iPhone→Watch | `{segmentId, text, isFinal, start, end, echoT0}` |
| `transcript.snapshot` | iPhone→Watch | 최근 30문장 (재연결 시) |
| `engine.set` | Watch→iPhone | `{engine}` |
| `lookup.request` / `lookup.response` | 양방향 | `{query, sentence}` / `{entry(요약), source}` |
| `note.save` | Watch→iPhone | `{query, sentence}` |
| `translate.request` / `translate.response` | 양방향 | `{segmentIds}` / `{[id: ko]}` |
| `expiry.info` | iPhone→Watch | `{expiresAt, isFreeAccount}` (applicationContext) |
| `ping` / `pong` | 양방향 | `{t}` |
| `watch.status` | Watch→iPhone | `{keeper(workout/fallback/none), keeperDetail?, lateAudioSec, droppedAudioSec, recentLog}` (진단, 2026-10-30) |

- 오디오는 `sendMessageData`로 보낸다(위 4.2 바이너리).
- 최신 세션 상태는 `updateApplicationContext`로도 동기화해, Watch 앱이 실행될 때 즉시 복원한다.

---

## 7. 데이터 모델 (SwiftData, iOS)

```swift
@Model final class Session {
    @Attribute(.unique) var id: UUID
    var startedAt: Date; var endedAt: Date?
    var audioFileName: String
    var inputSource: String            // "watch" | "phone"
    @Relationship(deleteRule: .cascade) var segments: [Segment]
}
@Model final class Segment {
    var id: UUID; var index: Int
    var text: String; var isFinal: Bool
    var start: Double; var end: Double  // 세션 타임라인(초)
    var engine: String
    var commitReason: String           // punctuation | pause | maxDuration | maxWords | merged | sessionEnd
    var continues: Bool                // 강제 분할 조각 → "…" 표시
    var speechEndToCommitMs: Int; var segmentPreset: String
    var translationKo: String?; var translationEngine: String?
    var session: Session?
}
@Model final class NoteItem {
    @Attribute(.unique) var id: UUID
    var expression: String              // 정규화 키(소문자·공백 정리)로 중복 방지
    var normalizedKey: String
    var partOfSpeech: String?
    var definitionEn: String
    var meaningKo: String?
    var examples: [String]
    var sourceSentence: String?
    var source: String                  // "oxford" | "llm"
    var savedAt: Date
    var dayKey: String                  // "2026-10-14" (로컬 날짜, 그룹핑용)
    var quizMaterialJSON: Data?         // QuizMaterial
}
@Model final class QuizRecord {
    var setIndex: Int; var score: Int; var total: Int
    var takenAt: Date; var wrongNoteIds: [UUID]
}
@Model final class LookupCache {
    @Attribute(.unique) var key: String; var entryJSON: Data; var fetchedAt: Date   // 30일 TTL
}
```
- 오디오 파일: `Application Support/Audio/<sessionId>.m4a`
- 재설치(같은 Bundle ID, 덮어쓰기)해도 컨테이너가 유지되므로 데이터가 보존된다.

---

## 8. 사전 (Oxford Learner's Dictionaries)

### 8.1 조회 흐름
1. 선택 텍스트 정규화(구두점 제거, 소문자). 캐시 확인
2. `GET https://www.oxfordlearnersdictionaries.com/search/english/?q=<query>` → 리다이렉트 추적
   - `/definition/english/...` 로 도착 → 파싱
   - `/spellcheck/...` 로 도착 → 결과 없음
3. 결과가 없고 한 단어이면 `NLTagger(.lemma)`로 기본형을 구해 다시 시도한다.
4. 그래도 없으면 `ContextExplainer`(LLM)로 문맥 풀이를 생성한다(출처 "AI 풀이" 표시).
5. 요청 간격은 최소 1초, `User-Agent`를 명시하고 결과를 캐시한다. 개인 학습 용도로만 사용한다.

### 8.2 파서 (`OxfordHTMLParser`, ListenCore + SwiftSoup)
| 항목 | 셀렉터(초안) |
|---|---|
| 표제어 | `h1.headword` |
| 품사 | `span.pos` |
| 발음 | `div.phons_br span.phon`, `div.phons_n_am span.phon` |
| 정의 | `li.sense span.def` |
| 예문 | `li.sense ul.examples span.x` |
| 숙어 | `span.idm-g` (idm + def) |
- 셀렉터는 구현 시 실제 페이지를 저장한 픽스처로 확정하고 테스트로 고정한다. 파싱에 실패하면 `SFSafariViewController`로 원문 페이지를 보여준다.
- Watch용 요약: 품사 + 정의 상위 2개(각 120자 이내).

### 8.3 구현 (2026-10-15, iPhone)
- ListenCore `Dictionary/`: `OxfordParser`(외부 라이브러리 없이 `HTMLText`로 태그 짝을 맞춰 위 셀렉터를 해석. 본문 뜻은 숙어 목록 앞까지만, 여러 단어 검색어는 표제어 또는 `idm-g`가 일치할 때만), `LookupText`(정규화·검색 주소), `ClaudeAPI`(AI 풀이), `NoteItem`·`NoteBook`(날짜별 묶음). 테스트: `DictionaryTests` — 픽스처는 페이지 구조를 줄인 예시이므로 실제 페이지로 다시 확인한다.
- iPhone `DictionaryService`: 고른 그대로 → `NLTagger(.lemma)` 기본형(여러 단어도 단어별) → 없으면 Claude. Oxford 결과의 앞 3개 뜻에 DeepL 한국어를 붙인다.
- AI 풀이: Claude Messages API를 HTTP로 직접 호출(Swift SDK 없음). 기본 `claude-opus-5-5`(설정에서 Sonnet 5.5·Haiku 5.5 선택), `output_config: {effort: "low", format: json_schema}`, Opus·Sonnet은 `fallbacks: "default"` + `anthropic-beta: server-side-fallback-2026-07-01`. `stop_reason == "refusal"`은 오류로 표시한다. 결과 필드: headword, partOfSpeech, definition, koreanMeaning, meaningInContext, example.
- 선택 UI `SelectableWords`: ‘범위 선택’을 켜면 단어 탭 = 한 단어 조회, 길게 누른 채 끌기 = 범위 조회(문장 탭 재생·길게 눌러 번역은 그동안 꺼짐). 끌기는 SwiftUI DragGesture가 ScrollView 스크롤을 막아(실측) `UILongPressGestureRecognizer`(`UIGestureRecognizerRepresentable`, 0.3초·허용 이동 8pt)로 처리한다. 범위 선택 여부와 관계없이 같은 단어 배치(`WordFlowLayout`)로 그려 줄바꿈을 유지한다.
- 노트 `NoteStore`: `Documents/notes.json`. 같은 날 같은 표현·같은 뜻은 한 번만 저장한다.
- Thesaurus.com(F3-8): `ListenCore/Thesaurus/ThesaurusParser` — `https://www.thesaurus.com/browse/<단어>`. 사이트 구조를 미리 확인하지 못해 ① 페이지 데이터(JSON)의 `"synonyms":[{"term":…}]`·`"antonyms":[…]` ② "Synonyms for/Antonyms for" 제목 아래 `/browse/` 링크 순으로 시도(제목에 둘 다 있으면 경계로만 사용, 관련어 등 다른 제목 영역 제외). 사전 시트 2번째 페이지, 노트 저장 시 `QuizMaterial`로 저장. 2026-10-16 실측: 원본 HTML에서 찾지 못함(페이지가 열린 뒤 채워지는 것으로 보임) → ③ `ThesaurusWebFetcher`: 보이지 않는 `WKWebView`로 페이지를 열고 0.5초마다(최대 12초) 자바스크립트로 "Synonyms"/"Antonyms" 카드 안의 `/browse/` 링크 글을 읽는다(내비게이션·탭 버튼 제외, 두 종류 제목을 함께 감싼 상자는 제외).
- Watch 단어 조회(F3-2, F3-5, 2026-10-16): Watch에서 문장을 누르면 단어 버튼 목록(`WordLookupView`, 작은 화면에서 정확히 고르도록 2단계) → 단어를 누르면 `lookup.request {id, selection, sentence}` → iPhone `DictionaryService.lookup` → `lookup.result`(표제어·품사·뜻 2개(120자)·한국어·출처). ‘노트에 저장’ = `lookup.save {id}` → iPhone이 첫 번째 뜻 + Thesaurus 동의어·반의어로 노트 저장 후 `saved: true` 결과를 다시 보낸다. 응답이 20초 없으면 안내. 단어 배치 `WordFlowLayout`은 `Shared/`(iPhone·Watch 공용).

---

## 9. 번역

### 9.1 공통 규칙 (요약·생략 방지)
- 입력: `[{id, en}]` (확정된 발화 단위만, 순서 유지)
- 강제 분할 조각(`continues == true` 또는 직전 단위가 분할된 경우)은 앞뒤 단위를 **문맥으로만** 함께 보낸다. DeepL은 `context` 파라미터, LLM은 `{"context_before":…, "context_after":…}` 필드를 쓰고 "번역 대상 id만 출력" 규칙을 적용한다.
- 출력: `[{id, ko}]`. **`TranslationValidator`가 id 집합 일치, 빈 문자열 없음, 원문 대비 비정상적으로 짧은 번역(길이 비율 임계값)을 검사**한다.
- 검증에 실패하면 실패한 id만 1회 재요청한다. 다시 실패하면 오류를 표시하고 부분 결과는 숨긴다.
- 긴 세션은 나눠 요청한다.
- **구현 (2026-10-15, DeepL)**: `ListenCore/Translation` — `TranslationBatcher`가 10단위씩 묶고 묶음 앞뒤 3단위까지를 `context`로 보낸다. `DeepLAPI.parse`가 결과 개수 일치·빈 번역 없음을 검사하고, 실패하면 그 묶음만 1회 재요청한 뒤 오류를 표시한다. iPhone `TranslationService`, 저장은 `Sessions/<id>-ko.json`(단위 번호 → 번역). Watch는 `translate.mode {on}`으로 연속 번역을 켜고 끈다(iPhone `autoTranslate`: 확정 즉시 해당 단위를 앞 3단위 문맥과 함께 번역). `translate.request {ids}`도 지원하며, 결과는 `transcript.update`의 `units[].translation`으로 받는다.

### 9.2 DeepL (`DeepLProvider`, 기본)
- `POST https://api-free.deepl.com/v2/translate` (키가 `:fx`로 끝나면 free, 아니면 `api.deepl.com`)
- 헤더 `Authorization: DeepL-Auth-Key <key>`
- 본문 `{"text":[...], "source_lang":"EN", "target_lang":"KO", "context":"…", "preserve_formatting":true}`
  - 입력 배열 항목 하나에 결과 하나가 대응한다(항목 안 문장 나눔은 DeepL 기본값). 개수는 `DeepLAPI.parse`가 다시 확인한다.
  - 키 입력: iPhone 설정 > 번역, 또는 `tools/setup-mac.sh`(Mac 키체인 → `DEEPL_API_KEY` → Info.plist `LCDeepLAPIKey` → 첫 실행 때 iPhone Keychain)

### 9.3 Claude (`AnthropicClient`)
- `POST https://api.anthropic.com/v1/messages`, 헤더 `x-api-key`, `anthropic-version: 2023-06-01`
- 모델: 기본 `claude-opus-5-5`, 설정에서 `claude-sonnet-5-5`, `claude-haiku-5-5` 선택 가능
- `output_config: {effort: "low", format: {type: "json_schema", schema: …}}` → 구조화 출력으로 `{translations:[{id, ko}]}`를 받는다.
- `stop_reason == "refusal"`이면 오류로 처리한다. 서버 측 폴백 옵션(`fallbacks: "default"` + 해당 beta 헤더)을 사용한다.
- 시스템 프롬프트(요지): "You are a professional English→Korean translator. Translate every sentence completely and faithfully into natural spoken Korean. Never summarize, omit, merge, or split sentences; keep fillers, hesitations and repetitions. Return exactly one translation per input id."

### 9.4 OpenAI (`OpenAIClient`)
- Responses API + JSON Schema 구조화 출력. 모델은 설정값이다. 규칙은 9.3과 동일하다.

---

## 10. 노트·퀴즈

### 10.1 노트 저장 (`NoteService`, `NoteEnricher`)
1. 사전 결과 + 원문 문장으로 `NoteItem`을 만든다(정규화 키 중복 시 "이미 저장됨").
2. LLM 키가 있으면 백그라운드에서 `NoteEnricher`가 다음 JSON을 생성해 `quizMaterialJSON`에 저장한다.
```json
{ "meaningKo": "…", "synonyms": ["…"], "antonyms": ["…"],
  "distractors": { "meaning": ["…","…","…"], "synonym": ["…","…","…"], "antonym": ["…","…","…"] } }
```
3. 실패하거나 키가 없으면 재료 없이 저장하고, 다음 앱 실행 시 재시도한다.

### 10.2 세트 구성 (`QuizSetBuilder`)
- `notes.sorted(by: savedAt)`를 20개씩 나눈다(마지막 세트는 20개 미만 허용, 0개면 "저장된 표현이 없습니다").

### 10.3 문제 생성 (`QuestionGenerator`)
- 항목별로 가능한 유형: meaning(항상), synonym(동의어와 오답 3개가 있을 때), antonym(반의어와 오답 3개가 있을 때). 가능한 유형 중 무작위로 하나를 고른다.
- 보기 4개: 정답 1 + 오답 3. 오답 우선순위는 LLM 생성 오답 → 다른 노트 항목의 같은 필드 → 내장 기본 어휘 풀이다.
- 불변 조건: 보기 중복 없음, 정답이 정확히 1개, 보기 위치는 무작위. 테스트를 위해 `SeededRNG`를 주입할 수 있다.
- 문제 순서는 세트 안에서 섞는다. "틀린 것만 다시 풀기"는 `wrongNoteIds`로 새 세트를 구성한다.

---

## 11. 설치 만료 감지와 자동 재설치

### 11.1 앱 내부 (`ProvisioningProfileReader`, `ExpiryMonitor`)
- `Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")`를 읽는다. CMS 서명 데이터에서 `<?xml` ~ `</plist>` 구간을 잘라 `PropertyListSerialization`으로 파싱한다.
- `ExpirationDate − CreationDate ≤ 8일` → **무료 계정**으로 판정한다. 그보다 길면 유료 계정으로 보고 알림을 표시하지 않는다.
- 무료 계정: 앱이 실행될 때마다 기존 알림을 취소하고 다시 예약한다. 알림 시점은 만료 24시간 전과 2시간 전이다(`UNCalendarNotificationTrigger`). iPhone 알림은 iPhone이 잠겨 있으면 Watch로 미러링된다.
- 배너: 남은 기간이 3일 이하이면 노란색, 1일 이하이면 빨간색으로 표시한다.
- 프로필이 없으면(시뮬레이터·App Store) 아무것도 하지 않는다.

### 11.2 Mac 자동 재설치 (`tools/auto-reinstall`, 2026-10-16 구현)
- 앱 내부 알림 구현: `ListenCore/Provisioning/ExpiryReminder`(일정 계산·테스트), iPhone `ExpiryNotifier`(앱 시작 시 `expiry.*` 알림 재예약, 앱을 보고 있을 때도 배너), 설정 > 설치 만료(만료 일시·예약된 알림·‘알림 미리 보기 (5초 뒤)’).
- `setup-mac.sh`가 설치에 성공하면 실제 설치한 앱의 서명 정보를 `build/installed-iphone.mobileprovision`, `build/installed-watch.mobileprovision`으로 남긴다. `LC_NONINTERACTIVE=1`이면 아무것도 묻지 않고(키는 Mac 키체인 값만 사용) 끝난 뒤 앱을 실행하지 않는다. 키 입력을 Enter로 건너뛰면 `build/.no-key-<서비스>`로 기억해 다시 묻지 않는다(`--reset-…`으로 다시 물음).
- `reinstall.sh`: 설치 기록(없으면 마지막 빌드 결과물)의 만료일을 `security cms -D` + `plutil`로 읽는다.
  - 유효기간 > 8일 → 유료 계정 → `uninstall-agent.sh`로 스스로 해제, Mac 알림.
  - iPhone 앱 남은 기간 ≤ 2일 → `setup-mac.sh --skip-tests --renew`, Watch만 ≤ 2일 → `--watch-only` 추가.
  - `--renew`(2026-10-22): 서명 파일을 지우지 않고 `build/profile-backup`으로 옮기며, 빌드가 `No Accounts`로 실패하면 되돌린다. 실측: Xcode 화면에는 Apple 계정이 로그인되어 있어도 터미널 `xcodebuild`가 `No Accounts`를 내는 경우가 있다 → Xcode에서 한 번 빌드(⌘B)해 서명을 받은 뒤 `--renew` 없이 설치하도록 안내. Xcode는 Mac에 저장된 서명 파일이 아직 유효하면 그대로 다시 써서 재설치해도 만료일이 늘지 않았다. 빌드 전에 `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, `~/Library/MobileDevice/Provisioning Profiles`에서 `Entitlements.application-identifier`가 이 앱 번들 ID(iPhone·Watch·위젯)인 파일만 지워 새 7일 서명을 받는다. 설치 뒤 새 만료일을 표시하고, 늘지 않았으면 Apple ID 로그인 확인을 안내한다.
  - 그 밖에는 할 일 없음. 결과는 `build/auto-reinstall.log`와 `osascript` 알림. 실패해도 다음 주기에 다시 시도(만료 전 2일 동안 약 8번 기회). 잠금 디렉터리로 중복 실행 방지. `--force`로 즉시 재설치.
- `install-agent.sh`: `~/Library/LaunchAgents/com.listenclear.reinstall.plist` 등록(`StartInterval` 6시간, `RunAtLoad`, PATH 지정) 후 `launchctl bootstrap gui/<uid>`. `uninstall-agent.sh`로 해제.
- 조건: 그 시각에 Mac이 켜져 있고 로그인 상태(잠자기 중이면 깨어난 뒤 실행), iPhone·Watch가 같은 Wi-Fi. 기기 잠김 등으로 실패하면 다음 주기에 다시 시도한다.

---

## 11.3 잠금·백그라운드 유지 수정 (2026-10-20)
- 실측 문제: iPhone 앱이 꺼져 있거나 잠긴 상태에서 Watch 녹음 시작 → 앱이 백그라운드로 깨어나 마이크로 유지하려다 `avfaudio 2003329396`(백그라운드에서 마이크 녹음 시작 불가) → 곧 일시정지되어 Watch 연결 끊김. 설정에서 대기 모드를 켜면 실패 후 남은 마이크 탭을 다시 설치하다 앱 종료.
- 수정: 유지 방식을 `KeepAliveAudio`(혼합 가능 `.playback` 세션 + 무음 `AVAudioSourceNode`)로 교체(백그라운드에서도 시작 가능, 다른 앱 소리 유지, 중단·미디어 재설정 후 자동 복구). iPhone 마이크(`PhoneMicSource`)는 iPhone 녹음 버튼일 때만, 실패 시 탭·엔진 정리. `AppLaunchDelegate`가 실행 즉시 `AppModel.shared`를 만들어 백그라운드 실행에서도 WCSession을 연다. Watch는 시작 요청을 2초 간격 3회까지 시도하고 원인별로 안내한다.

## 11.4 실사용 개선 화면 (2026-10-20, 시뮬레이터 승인 후 구현)
- 번역 연동: `AppModel.autoTranslate`를 `AppSettings.translateOn`에 저장(재실행 후 유지). `SessionStatePayload.translateMode`(선택 필드)로 Watch에 알리고, Watch 번역 버튼은 `translateMode` 메시지를 보낸다. 기준은 iPhone이며, 값이 다를 때만 바꿔 메시지가 되돌아 반복되지 않는다. 실시간·기록 화면 모두 `TranslateToggleButton`(번역 켜짐/꺼짐) 하나로 켜고 끈다.
- 단어 찾기: ‘범위 선택’ 모드를 없애고 `SelectableWords`가 항상 길게 누르기(0.35초)를 받아 손을 떼면 바로 사전(끌면 여러 단어). 짧게 누르기는 다시 듣기.
- 실시간 자동 스크롤: 사용자가 손으로 스크롤해 맨 아래(40pt 이내)를 벗어나거나 사전 시트가 열려 있으면 멈추고 ‘최신 대화로 ↓ (새 문장 n)’ 버튼을 띄운다(`onScrollPhaseChange`·`onScrollGeometryChange`).
- 기록 상세: `ParagraphGrouping`(ListenCore)으로 문단을 묶는다 — 앞 단위와 2초 이상 쉬면 새 문단, 8단위 이상이면 문장부호로 끝난 곳에서, 12단위면 무조건 나눔. 문단 카드는 단어마다 문장 위치를 알고 있어 짧게 누르면 `SegmentPlayer.tap(position:)`, 재생 중 문장은 파란색. 머리는 `‹ 10월 19일 (월) 오후 6:14 공유` 한 줄, 길이·문장 수·구간 시각·확정 이유는 표시하지 않는다.

## 11.5 Watch 빠른 실행 (2026-10-20)
- 새 타깃 `ListenClearWatchWidgets`(watchOS 위젯 확장, 배포 watchOS 10, 번들 ID `$(LC_BUNDLE_ID).watchkitapp.widgets`)를 Watch 앱에 넣는다. 무료 계정은 App ID가 하나 늘어난다(7일 10개 한도).
- 컴플리케이션(원형·모서리·인라인·직사각형, watchOS 10 이상): `widgetURL(listenclear://record)` → Watch 앱 `onOpenURL` → `WatchModel.openURL`.
- 제어 센터 버튼(watchOS 26 이상, `ControlWidgetButton` + `StartRecordingIntent`(`openAppWhenRun`)): 인텐트는 앱·확장 양쪽에 들어 있는 `WatchShared/QuickStart.swift`에 있고, 앱 안에서 `QuickStart.request()`로 알린다.
- 실기기 확인 결과(2026-10-20) 두 방법 모두 앱만 열리고 녹음은 시작되지 않아 감지 경로를 보강했다.
  - 컴플리케이션: watchOS에서 `widgetURL`이 앱에 전달되지 않는 사례가 있어 쓰지 않는다. 누르면 시스템이 위젯 kind(`ListenClearRecord`) 이름의 NSUserActivity로 앱을 열므로 `onContinueUserActivity`, 앱 대리자 `handle(_:)`·`handleUserActivity(_:)`에서 모두 받는다(URL도 계속 받음).
  - 제어 센터: `perform`이 위젯 확장에서 실행되면 Darwin 알림(`CFNotificationCenterGetDarwinNotifyCenter`, 권한 불필요)으로 앱에 알린다.
  - 모든 신호는 `QuickStart.notification`으로 모이고, `WatchModel`은 신호 시각을 기억했다가 `WKApplication.applicationState == .active`일 때(20초 이내) `start()`를 부른다. 처음 실행할 때 화면 상태 변화 알림이 첫 활성화를 놓치는 경우에 대비해 첫 화면 `onAppear`에서도 확인한다. 어느 경로로 왔는지는 Watch 진단 기록(`빠른 실행 신호: …`)에 남긴다.
- 빠른 실행 직후 녹음이 1초 만에 꺼지던 문제(2026-10-20): 앱이 켜지자마자 녹음을 시작하면 ① Watch 통신 세션 활성화 때 받는 지난번 저장 상태(`receivedApplicationContext`, 녹음 중 아님) ② 연결 직후 iPhone이 시작 요청을 처리하기 전에 보낸 상태가 도착해 Watch 녹음이 꺼졌다. Watch가 녹음을 시작할 때마다 요청 번호(`SessionStartPayload.requestID`)를 만들고, iPhone은 처리한 마지막 번호를 `SessionStatePayload.startRequestID`로 돌려준다. Watch는 번호가 같은 ‘녹음 중 아님’에만 녹음을 끄고(`RecordingSync.shouldStopWatch`), 다른 번호면 무시하고 시작 요청을 다시 보낸다.
- ‘Watch 앱을 열면 바로 녹음’(iPhone 설정, `AppSettings.watchAutoRecord`, 기본 꺼짐): `SessionStatePayload.autoRecordOnOpen`과 applicationContext로 Watch에 전달·저장한다. Watch는 화면 상태가 백그라운드 → 활성이거나 이번 실행의 첫 활성화일 때만 녹음을 시작하고, 손목 들기(비활성 → 활성)는 제외한다.
- 두 번 탭(watchOS 11 이상): 녹음 버튼에 `handGestureShortcut(.primaryAction)`. 아내 Watch(watchOS 10.6.2)는 컴플리케이션만 해당되며, 한 빌드가 OS 버전에 따라 자동으로 나뉜다.

## 11.6 중국어 듣기 모드 (2026-10-29, PRD F10)
- **언어 구조:** ListenCore `ListeningLanguage { english, mandarin }`이 언어별 값을 가진다.
  - Deepgram `en`/`zh`(Nova-3 보통화 간체), Apple 로캘 `en-US`/`zh-CN`, DeepL 원문 `EN`/`ZH`
  - 단어 잇기 문자 `" "`/`""`, 강제 분할 접속사, 길이 기준(영어 단어 수 / 중국어 글자 수)
  - 설정 `AppSettings.listeningLanguage`. `AppModel.startSession`에서 `sessionLanguage`로 고정하고, 녹음 중 변경은 `setListeningLanguage`가 막는다.
  - `EngineRouter.language` → `DeepgramEngine.query(language:)`, `AppleSpeechEngine(language:)`
  - Watch에는 `SessionStatePayload.listeningLanguage`로 알린다(녹음 중이면 세션 언어, 아니면 설정값).
- **발화 구분:** 영어 기본값은 그대로다. `SegmentPolicy(config:language:)`.
  - `TimedWord`가 `。？！`(문장 끝)과 `，、；：`(쉼표)를 인식한다.
  - `maxWords`·`minWords`·`clauseMinWords`는 중국어일 때 글자 수와 비교한다.
  - 중국어 프리셋(빠름 18자 / 균형 40자·쉼표 24자 / 완결 55자, 사용자 지정은 단어 수 × 1.5)은 실기기에서 조정할 시작값이다.
  - `CommittedUnit.text`는 언어별 잇기 문자로 잇는다.
- **단어 나누기:** `TextTokens.split`
  - 영어는 띄어쓰기로 나눈다.
  - 중국어는 `NLTokenizer(.word, simplifiedChinese)`로 나누고, 문장부호는 앞 단어에 붙여 이으면 원문과 같게 한다.
  - 실시간·기록 문단·Watch 단어 버튼이 공통으로 쓴다. 기록 CSV에는 글만 있으므로 열 때 다시 나눈다.
- **기록:** `<id>-meta.json`에 언어를 저장한다(없으면 영어). 기록 상세는 그 언어로 단어를 나누고 번역한다.
- **중국어 뜻:** `DictionaryService.lookupChinese`
  1. `NaverZhWebFetcher`가 보이지 않는 WKWebView로 `https://zh.dict.naver.com/#/search?query=`를 연다(Thesaurus와 같은 방식).
  2. 0.5초마다 `.component_keyword .row` 등 후보 선택자로 표제어·병음·뜻(품사)을 JSON으로 읽고, 15초가 지나면 포기한다.
  3. `NaverZhParser`가 해석한다: 검색어와 같은 표제어 우선, 뜻 중복 제거, 최대 3개.
  4. 실패하면 `Pinyin.of`(CFStringTransform)와 DeepL `ZH→KO` 뜻으로 대신하고(`DictionarySource.deepl`), 실패 이유를 뜻 시트에 작게 표시한다(진단용).
  - **네이버 화면 구조가 바뀌면 JS 선택자를 고쳐야 한다.**
- **화면:**
  - `ChineseLookupSheet`: 출처 칩, 단어·병음, 뜻 카드, 문장 번역, 노트 저장, 앱 안 브라우저
  - 언어 칩, 설정 분할 버튼
  - 노트 `中` 배지
  - Watch `中` 표시와 `LookupResultPayload.pinyin`
- **노트:** `NoteItem.language`·`pinyin`은 선택 필드라 기존 노트와 호환된다. `NoteStore.englishItems`만 퀴즈에 쓴다.

## 11.7 기록 텍스트 내보내기 (2026-11-24, PRD F6-6)
- **문장 묶기:** 번역은 발화 단위(CSV 한 줄)마다 저장되므로, 내보낼 ‘문장’은 다시 듣기의 문장 규칙(`PlaybackRange`)으로 단위를 묶어 만든다.
  - 앞 단위가 `. ? ! 。？！`로 끝나지 않았고, 앞 단위 끝과 다음 단위 시작 간격이 `sentenceGapSec`(1.5초) 미만이며, 묶인 단위가 `maxUnitsPerSentence`(6개) 미만이면 같은 문장으로 묶는다.
  - 문장은 `ParagraphGrouping.group`이 만든 문단 경계를 넘지 않는다. 한 단위 안에 문장이 여럿이어도 한 쌍으로 둔다(번역을 문장별로 쪼갤 수 없음).
  - 묶인 문장의 번역은 단위별 번역을 `" "`로 이어 붙인다. 글이 빈 단위는 건너뛴다.
- **출력 형식:** 첫 줄은 `ListenClear 기록 · <날짜·시각> · <영어|중국어>`이고, 이어서 빈 줄로 구분한 블록을 놓는다. 끝에 줄바꿈 한 개.
  - 원문만: 문단마다 한 블록(문단 안 문장은 `ListeningLanguage.separator`로 이음, 중국어는 띄어쓰기 없음)
  - 원문 + 번역: 문장마다 한 블록(`원문\n번역`)
- **번역 채우기:** `TranscriptExport.missingTranslations`가 번역 없는 단위를 알려 준다. `TranscriptExportSheet`가 ‘원문 + 번역’을 고르면 그 단위만 `TranslationService.translate`(DeepL, 기록 언어의 원문 코드)로 번역해 `SessionArchive.saveTranslations`에 합쳐 저장한다. 번역이 하나라도 비면 `TranscriptExport.text`가 nil을 돌려주어 공유할 수 없다.
  - 번역이 비었거나 공백뿐인 저장값도 ‘번역 없음’으로 본다(번역 줄이 조용히 빠지는 것을 막는다).
  - 채울 때는 `TranscriptExport.fillRequests`가 빠진 단위의 이어진 구간마다 요청 하나를 만들고, 구간 앞뒤 `contextRadius`(3)개의 글 있는 단위(이미 번역된 것 포함)를 `leadingContext`·`trailingContext`로 보낸다(`TranslationBatcher`는 trailing을 마지막 묶음에만 붙인다). 구간 하나가 실패해도 그전에 성공한 구간은 저장한다.
- **공유:** 시트가 미리보기를 보여 주고 공유 버튼으로 공유 화면을 연다(아래 보강 참고). 마지막으로 고른 방식은 `@AppStorage("export.includeTranslation")`에 기억한다.
- **미리보기·공유 보강 (2026-11-24):** 
  - 내보낼 글 전체를 `Text` 하나로 그리면 글꼴 대체 계산(CoreText)으로 메인 스레드가 멈춰 워치독에 종료된 적이 있다(아내 iPhone 12 Pro). 그래서 글은 `@State`에 한 번만 만들고(`refresh()`, 불러온 뒤·번역 채운 뒤·방식 변경 시), 미리보기는 빈 줄 기준 블록마다 `Text` 하나를 `LazyVStack`으로 지연 표시한다. `.textSelection`은 쓰지 않는다.
  - 공유는 `ShareLink` 대신 `UIActivityViewController`(`SharePresenter.present`)와 `UIActivityItemSource`(`TranscriptShareSource`)로 한다. `ShareLink(item: String)`은 일부 대상이 `.data` 파일로 받았고, `Transferable`(`DataRepresentation` + `suggestedFileName`)은 ‘파일에 저장’만 `.txt`로 저장되고 AirDrop 추정 대상은 여전히 `.data`, 메모는 반응이 없었다. 그래서 활동 종류별로 항목을 고른다: AirDrop·파일에 저장(`com.apple.DocumentManagerUICore.SaveToFiles`) → 임시 폴더에 쓴 `.txt` 파일(쓰기 실패 시 글), 그 외(복사·메모·메시지·메일·카카오톡 등) → 글. 메일 제목은 `subjectForActivityType`으로 준다. 파일 이름은 `ListenClear yyyy-MM-dd HHmm.txt`(`en_US_POSIX`, ASCII만). 공유 화면은 내보내기 시트(`.sheet`) 위에 뜨도록 맨 위 `presentedViewController`에서 띄운다.
- **시작 위치:** `SessionDetailView` 공유 메뉴의 ‘텍스트 내보내기’(시트를 닫으면 새 번역을 화면에 반영), `SessionsView` 기록 행 길게 누르기. 문장 기록(CSV)이 없는 기록에는 보이지 않는다.
- **파일:** ListenCore `Transcript/TranscriptExport.swift`(+ `TranscriptExportTests`), `iOS/UI/TranscriptExportSheet.swift`, `iOS/UI/TranscriptShareSource.swift`

## 12. 보안·개인정보
- API 키는 Keychain에만 저장하고 로그·크래시 리포트에 남기지 않는다. 설정 화면에는 마지막 4자리만 보인다.
- 클라우드로 보내는 데이터: 선택한 STT 엔진에는 오디오, 번역·LLM 제공자에는 해당 문장·표현만 보낸다.
- 오디오·텍스트는 iPhone 로컬에만 저장하고 iCloud 백업 제외 옵션을 제공한다.

---

## 13. 개발 단계

| 단계 | 내용 | 완료 기준 |
|---|---|---|
| **Phase 0** 기술 검증 | Watch 마이크 → iPhone → Deepgram/Apple → Watch 표시 + 지연 계측 + `SegmentPolicy`(균형 프리셋). 화면 꺼짐·iPhone 잠금 상태 유지 검증 | 손목을 내리고 iPhone을 잠근 상태로 10분 유지, 종단 지연 p50 측정, 쉼 없는 발화에서 확정 지연과 단위 길이 측정 |
| Phase 1 | iPhone 세션·저장·구간 재생·엔진 전환·OpenAI 엔진 | 세션 기록과 구간 재생 동작. 구간 재생: `SegmentPlayer`(AVAudioEngine + TimePitch, 구간 버퍼 읽기 → `PlaybackGain` 음량 보정 → 재생, 반복은 재생 완료 시 다시 예약), 범위 계산 `PlaybackRange`(ListenCore, 테스트 포함) |
| Phase 2 | Watch 완성(엔진 토글, 조회, 번역 보기, 오프라인 버퍼) | watchOS 10 시뮬레이터 + 실기기 동작 |
| Phase 3 | 사전·LLM 풀이·노트·퀴즈 | ListenCore 테스트 통과 |
| Phase 4 | 번역 3종 + 검증 | 문장 수 1:1 테스트 통과 |
| Phase 5 | 만료 알림·자동 재설치·SETUP.md | 수동 실행으로 재설치 성공, 데이터 유지 |
| Phase 6 | 다듬기(다크 모드, Dynamic Type, 오류 처리) | 실사용 1주 |

---

## 14. 테스트 전략
- **ListenCore 단위 테스트** (`swift test`, Linux 가능)
  - Oxford HTML 픽스처 파싱(단어, 구동사, 숙어, 결과 없음)
  - `TranslationValidator`: 개수 불일치, 누락 id, 빈 번역, 과도하게 짧은 번역
  - `QuizSetBuilder`: 0·3·20·21·41개
  - `QuestionGenerator`: 보기 중복 없음, 정답 1개, 반의어 없는 항목 처리, 재료 없는 경우
  - `ProvisioningProfileReader`: 무료(7일)/유료(365일) 샘플 프로필
  - `AudioChunkHeader` 인코드/디코드, `SegmentTimeline` 엔진 전환 오프셋
  - `SegmentPolicy`
    - 0.6초 쉼으로 확정 (규칙 테스트는 고정 설정 0.6/6/18/10 사용, 균형 기본값은 별도 테스트)
    - 문장부호 + 0.3초 확정
    - 25단어 연속 발화 → 쉼표/접속사 앞에서 분할하고 `continues` 설정
    - 구두점·접속사가 없는 긴 발화 → 단어 경계에서 분할
    - 앞쪽 30% 이내 분할 후보 무시
    - 1단어 병합과 1.5초 단독 확정 예외
    - 프리셋 변경이 다음 단위부터 적용
    - 엔진 교정 단어 중복 제거
    - 세션 종료 시 잔여 확정
- **iOS 단위/통합 테스트** (Mac): 엔진 이벤트 파싱(Deepgram·OpenAI JSON 샘플), DeepL 응답 매핑
- **실기기 시나리오**: PRD 6장 성공 기준 + 계획서 검증 목록

---

## 15. 리스크와 대응
| 리스크 | 영향 | 대응 |
|---|---|---|
| Watch 화면이 꺼지면 녹음 중단 | 핵심 기능 불가 | Phase 0에서 4.1의 1→2→3안 순서로 검증 |
| iPhone 잠금 시 앱 일시 중단 | 중계 중단 | iPhone 오디오 세션 상시 활성(4.3), Phase 0 검증 |
| Watch→iPhone 전송 지연·손실 | 지연 증가 | 청크 크기 튜닝, seq 기반 무음 보정, 계측 |
| Watch 배터리 | 사용 시간 감소 | 측정 후 청크·화면 갱신 빈도 조정 |
| Oxford 페이지 구조 변경 | 사전 실패 | 픽스처 테스트, 원문 페이지 폴백 |
| 무료 계정 기기 수 제한 | 아내 기기 추가 불가 가능성 | 아내 설치 시점에 유료 전환 권장 |
| Apple Watch Series 5 이하는 2.4GHz Wi-Fi 전용 | 5GHz 전용망(학교 기숙사)에서 Xcode가 Watch에 연결하지 못함(시간 초과, 2026-10-28) | 설치·재설치 때 본인 iPhone 핫스팟(호환성 최대화 = 2.4GHz)에 Mac·아내 iPhone·Watch 연결 |
| 잠긴 기기에 자동 설치 실패 | 만료 | 재시도 + 사전 알림(24h/2h)으로 수동 설치 유도 |
| 외부 API 스펙 변경 | 엔진 오류 | 엔진별 어댑터 분리, 구현 시 문서 재확인 |
| 발화 단위가 너무 길거나 잘게 끊김 | 실시간 이해 확인 효용 저하 | `SegmentPolicy` 프리셋·사용자 지정 값, 확정 지표 계측과 CSV 분석으로 기본값 조정 |
