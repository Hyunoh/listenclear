# ListenClear 진행 기록 (작업 이어 하기용)

> 마지막 갱신: 2026-12-10 · 현재 상태: **iPhone 앱 설치됨(만료 12/17 14:24). 본인 Watch(watchOS 27.2.1)는 이 Intel Mac·무료 계정으로 설치 불가 확인 → 해결 방향은 사용자가 나중에 결정(아래 ‘2026-12-10 본인 Watch 설치 불가’).**
> 다음 세션은 이 문서와 `CLAUDE.md`, `docs/PRD.md`, `docs/TRD.md`를 먼저 읽고 시작한다.

## 사용자·환경
- 사용자는 개발자가 아니며, 모든 설명은 한국어·공적인 문체로 한다.
- Intel Mac(macOS 26.7.3), Xcode 26.6(17F113), 무료 Apple 계정. iPhone SE ‘Z’(iOS 27.2.1), Apple Watch Series 9 ‘Hyunoh의 Apple Watch’(watchOS 27.2.1). (2026-12-10 기준, 이전 기록은 iOS 26.6.2·watchOS 26.6)
- 아내 Watch는 watchOS 10.6.2 → Watch 코드는 watchOS 10 API만 사용.
- 아내 기기: iPhone 12 Pro ‘ej’(iOS 26.6.2), Apple Watch Series 5 ‘신은지의 Apple Watch’(watchOS 10.6.2, **2.4GHz Wi-Fi 전용**). 학교 기숙사 Wi-Fi는 5GHz 전용이라 아내 Watch 설치·재설치는 본인 iPhone 핫스팟(호환성 최대화)에 Mac·아내 iPhone·Watch를 연결해서 한다. Watch 개발자 모드 메뉴는 Xcode에 한 번 연결된 뒤에야 생긴다.
- 설치: Mac에서 `git pull` → `./tools/setup-mac.sh --skip-tests` (빌드만: `--build-only --skip-tests`, 오류: `grep -n "error:" build/setup.log`).
- API 키: Deepgram·DeepL 입력 완료. **Anthropic 키는 넣지 않음**(비용 때문에 사용자가 원하지 않음. 사전에 없는 표현의 AI 풀이만 비활성, 동의어·반의어는 Thesaurus.com 사용).
- 이 클라우드 작업 환경에서는 Swift 빌드·테스트와 Oxford 사이트 접속이 불가 → 코드 변경 후 반드시 사용자 Mac에서 빌드 확인을 요청한다.

## 완료되어 사용자가 실기기에서 확인한 것
- Phase 0: Watch 마이크 → iPhone → Deepgram → Watch/iPhone 실시간 표시(약 1초), 화면 꺼짐·iPhone 잠금 상태 유지, Watch 대기 모드(설정 저장·재실행 시 유지).
- 입력 마이크 자동 선택: iPhone 녹음 버튼 = iPhone 마이크, Watch 녹음 버튼 = Watch 마이크.
- 발화 구분: 균형 프리셋 2초(문장부호 없는 쉼)/9초/26단어/쉼표 16단어 — 문장 단위 적당하다고 확인.
- Phase 1 다시 듣기: 문장 탭 1회 재생, 구간/문장 범위, 0.75x, 반복 버튼, 음량 자동 보정, 기록 상세 화면.
- Phase 4 번역(DeepL): 전체 번역, 한 문장 번역, Watch 연속 번역(켜면 모든 문장 아래 한국어), 번역 저장.
- 화면: 실시간 화면 간소화, 낮은 탭 막대, 진단·CSV·만료 표시는 설정 탭으로, Watch 최근 기록 표시 제거.
- Phase 3 사전·노트: 범위 선택 → 단어 탭 조회(Oxford), 활용형 → 기본형, 노트 저장·날짜별·삭제, 범위 선택 켜고 꺼도 줄바꿈 유지.
- Phase 3 퀴즈: 20개 세트, 풀이·결과·틀린 것만 다시 풀기.

- 범위 선택 중 스크롤, 길게 눌러 끌기, 퀴즈 영영 뜻 + 힌트 (2026-10-16 확인)

- Thesaurus.com 동의어·반의어(사전 결과 왼쪽으로 밀기, 보이지 않는 WKWebView로 읽기)와 퀴즈 동의어·반의어 문제 (2026-10-16 확인)
- Watch: 문장 누르기 → 단어 버튼 → 품사·뜻 1~2개(한국어) → ‘노트에 저장’ (2026-10-16 확인)
- 사용자 결정: 동의어·반의어에 유료 AI(Claude)를 쓰지 않는다 → Thesaurus.com 사용
- 설치 안내는 `./tools/setup-mac.sh --skip-tests` 한 줄로 한다 (빌드 실패 시 설치 전에 멈추고 로그를 보여 줌)

- Phase 5: 앱 만료 알림, 자동 재설치 켜기(install-agent.sh), `reinstall.sh --force` 무인 재설치 (2026-10-16 확인)
- 앱 아이콘: Claude Design 시안 B(말풍선 속 파형과 글), iPhone·Watch 각각 (`iOS|Watch/Resources/Assets.xcassets/AppIcon`, 원본 `docs/design/app-icon`)

## 2026-10-20 실사용 피드백 반영 (사용자 실기기 확인 완료)
시뮬레이터(Artifact 캔버스 ‘실사용 개선안 시뮬레이션 (10월 20일)’, `Sim-v2.dc.html`)로 사용자 승인 후 구현.
1. iPhone 잠금·앱 꺼짐 상태에서 Watch 녹음 실패, `avfaudio 2003329396`, 대기 모드 켜면 앱 종료 → 무음 재생(`KeepAliveAudio`)으로 유지, 마이크 실패 시 정리 (커밋 `1d19a68`)
2. Watch 빠른 실행: 컴플리케이션(watchOS 10+), 제어 센터 버튼(watchOS 26+), 두 번 탭(watchOS 11+) — 새 위젯 확장 타깃
3. 번역 켜짐/꺼짐 저장·iPhone·Watch 연동 (끌 때까지 모든 문장 번역)
4. 단어 길게 누르기 → 바로 사전, 위로 스크롤·사전 보는 중에는 자동 스크롤 멈춤 + ‘최신 대화로 ↓’
5. 기록 상세: 문단 보기(2초 이상 쉬면 새 문단), 머리 한 줄, 시간·확정 이유 숨김, 작은 번역 버튼

위 5가지(잠금 상태 Watch 녹음, 대기 모드 종료 없음, 빠른 실행, 번역 연동, 길게 눌러 사전, 기록 문단 보기)는 사용자가 실기기에서 확인함.

## 2026-10-20 후속: Watch 빠른 실행으로 바로 녹음
- 문제: 컴플리케이션·제어 센터 버튼이 앱만 열고 녹음은 시작하지 않음
- 수정: 감지 경로 보강(컴플리케이션 활동·앱 대리자·Darwin 알림, 첫 화면에서도 확인) + iPhone 설정 ‘Watch 앱을 열면 바로 녹음’(기본 꺼짐, 손목 들기 제외)
- 사용자 확인(2026-10-20): 컴플리케이션·제어 센터로 열면 녹음 버튼까지 눌림. 단 **약 1초 뒤 녹음이 저절로 꺼짐**
- 원인·수정: 앱이 켜지자마자 녹음을 시작하면 지난번 저장 상태·iPhone이 시작 요청을 처리하기 전 상태(녹음 중 아님)가 곧바로 도착해 Watch 녹음을 끔 → 시작 요청 번호(`RecordingSync`)로 이번 녹음에 대한 iPhone 정지만 따르게 함 (코드 완료, 실기기 확인 대기)
- 확인할 것: ① 컴플리케이션·제어 센터로 열었을 때 녹음이 계속 유지되는지 ② iPhone에서 녹음을 멈추면 Watch도 멈추는지 ③ Watch에서 손으로 시작·정지가 평소처럼 되는지 ④ ‘앱을 열면 바로 녹음’ 스위치와 손목 들기 제외

## 2026-10-20 Apple 엔진 오류 “not subscribed to transcription.en”
- 상황: 엔진이 ‘Apple’로 바뀐 상태(엔진 버튼을 누르면 바뀜)에서 녹음 → 엔진이 시작되지 않아 글이 나오지 않음
- 원인: iOS 26은 앱이 영어 모델을 먼저 예약(`AssetInventory.reserve`)해야 하는데 예약 없이 확인함
- 수정: 시작 시 언어 예약 + 모델 내려받기 안내 + 한국어 오류 문구, Apple 실패 시 Deepgram으로 자동 전환 (코드 완료, 실기기 확인 대기)
- 확인할 것: 엔진 ‘Apple’로 녹음 시 받아쓰는지 / ‘Deepgram’으로 돌려 평소처럼 되는지
- 후속(2026-10-20): 예약을 넣은 뒤에도 Apple을 고르면 곧바로 ‘Deepgram 엔진으로 전환했습니다’만 표시(원인 문구가 덮여 보이지 않음). 추정 원인: iPhone SE가 SpeechTranscriber 기기 요건 미달 → `isAvailable`이 false면 DictationTranscriber 사용, 전환 안내에 원인을 함께 표시 (코드 완료, 확인 대기)

## 2026-10-29 중국어 듣기 모드 (코드 완료, 빌드·실기기 확인 대기)
- 사용자 결정:
  - 중국어 듣기를 먼저 만든다(영어 → 중국어 번역은 다음).
  - 두 분 모두 사용한다.
  - 언어는 직접 고른다(자동 감지는 나중에 Deepgram multi로 시험).
  - 중국어 퀴즈는 원할 때 추가한다.
  - 뜻은 **네이버 중국어사전 자동 읽기**(실패 시 DeepL)로 한다.
- 시뮬레이터: 캔버스 ‘중국어 듣기 모드 (10월 29일)’(`Sim-zh.dc.html`), 사용자 승인
- 구현: PRD F10, TRD 11.6
  - ListenCore: `ListeningLanguage`, `TextTokens`, `Pinyin`, `NaverZhParser`, `MandarinTests`
  - iPhone: 언어 칩·설정, 엔진 언어, 기록 언어, `ChineseLookupSheet`, `NaverZhWebFetcher`
  - Watch: `中` 표시, 중국어 단어 버튼·병음
- 확인할 것:
  1. 빌드와 `swift test` 결과
  2. 영어 모드가 이전과 같은지
  3. 중국어 받아쓰기 정확도·지연, 문장 나누기 길이(글자 수 기준 조정)
  4. **네이버 뜻이 실제로 읽히는지.** 안 되면 뜻 시트 아래 회색 진단 문구를 캡처해 받아 JS 선택자를 수정한다.
  5. 기록 문단, 노트 저장, Watch 단어 뜻(아내 Watch 포함)
  6. Deepgram이 `model=nova-3&language=zh` 연결을 받는지(거절되면 중국어만 `nova-2`로 바꿈)
- 2026-10-30 `setup-mac.sh` 테스트에서 `testLeadingContextIsPrependedToFirstBatchOnly` 실패 → 중국어와 무관한 기존 결함(`4acba21`, 그동안 `--skip-tests`로 가려짐). `TranslationBatcher.batches`가 앞 문맥을 문맥 범위가 0에서 시작하는 모든 묶음에 붙이던 것을 첫 묶음(`lo == 0`)에만 붙이도록 수정.

## 2026-10-30 영어 실시간 문장이 짧게 잘림 (사용자 실기기 확인 완료)
- 증상: 중국어 테스트 뒤 영어 녹음에서 문장이 2~5단어씩 잘게 잘림.
- 자료: CSV `20261030-004221-segments.csv`
  - 41개 단위 중 22개가 ‘쉼’ 이유로 잘렸는데, 다음 말은 0~0.9초 뒤에 바로 이어졌다.
  - 잘린 시점은 모두 마지막 단어 뒤 약 2.45초였다(쉼 2초 + 엔진 대기 0.4초).
  - ‘문장 끝’ 확정도 1.7~1.85초가 걸렸다(10/14 실측 중간값 0.82초).
- 원인:
  - 중국어 작업은 영어 분할 기준·엔진 설정을 바꾸지 않았다(`c3af1ba`와 비교해 확인).
  - 실제 원인은 두 조건이 겹친 것이다. 엔진 응답이 약 2초 늦었고, 소리가 작아 음량 기준으로는 무음으로 판정됐다. 그래서 아직 도착하지 않은 단어를 쉼으로 오판했다.
- 수정: `SegmentPolicy`의 엔진 지연 보호(`maxEngineLeadSec` 1.0, `maxEngineWaitSec` 1.5, TRD 5.6), 테스트 3개 추가
- 사용자 확인(2026-10-30): 문장 단위로 잘 나온다.
  - 진단: 엔진 Deepgram, 응답 지연 p50 105ms / p95 659ms, 확정 지연 p50 970ms
  - 21개 단위가 모두 문장 끝으로 확정되었고, 평균 8.4단어였다.
  - 무음 판정 기준은 −45 dBFS(기본값)였다.

## 2026-10-30 Watch 화면 유지 상태 진단 (사용자 실기기 확인 완료)
- 증상: Watch 화면이 어두워지면 iPhone 글·번역이 멈췄다가 손목을 들면 한꺼번에 나타남 → 앱을 껐다 켜자 해결.
- 추정: 운동 세션 대신 대안 방식(확장 실행 세션)으로 동작. 통신 유지 코드는 10/20 이후 바뀌지 않았다.
- 사용자: 녹음 중 초록 운동 아이콘이 보이지 않았다. 앱이 화면에 떠 있으면 표시되지 않는 것으로 추정한다.
- 시뮬레이터: 캔버스 ‘Watch 상태 진단 (10월 30일)’(`Sim-watchstatus.dc.html`), 사용자 승인
  - 사용자 결정: Watch 안내는 글 목록 맨 위 노란 줄 대신 **위쪽 줄 ⚠ 고정 + 누르면 안내**로 한다.
- 구현: `WatchStatusPayload`(`watch.status`) 왕복 테스트, `ScreenKeeper.onModeChange`(운동 권한 꺼짐 확인, 운동 세션이 중간에 끝나면 대안으로 이어감), Watch ⚠ 버튼·안내 시트, iPhone 진단 ‘Watch 상태’(TRD 4.1)
- 사용자 확인(2026-10-30): 진단에 ‘운동 세션 ✓’가 표시되고 늦게 보낸 오디오는 0.9초였다. 나머지도 이상 없음.
  - 0.9초는 녹음 시작·화면 전환 순간에 잠깐 보관한 양으로, 정상으로 본다.
- 남은 확인:
  - 같은 증상(글이 멈췄다가 한꺼번에 나옴)이 재발하면 진단 화면을 캡처한다. Watch 최근 기록을 펼친 상태로 찍는다.
  - 아내 Watch(watchOS 10.6.2)

## 2026-12-10 본인 Watch 설치 불가 (watchOS 27) — 방향 결정 대기
상세 경과는 ‘아직 확인 못 한 것’의 2026-12-10 항목들. 요약:

**상황**: 본인 iPhone·Watch가 iOS/watchOS 27.2.1로 올라감. Mac은 Intel(macOS 26.7.3) + Xcode 26.6(17F113) + 무료 계정. iPhone 앱은 설치됨, Watch 앱은 어떤 경로로도 설치되지 않음.

**원인 (로그로 확정)**
| 설치 경로 | 결과 | 원인 |
|---|---|---|
| Mac → Watch 직접 (`setup-mac.sh`, Xcode Run, `devicectl device install app`) | 실패 | 설치 전에 개발자 디스크 이미지(DDI)를 올려야 하는데, Xcode 26.6의 watchOS DDI를 watchOS 27 Watch가 거부: `CoreDeviceError 12040`, `enablePersonalizedDDI`, `0xe8000076 Could not support development`(재시도 시 `0xe8000004 kAMDReadError`). setup-mac에서는 `Device is busy (Preparing …)` 시간 초과로 보임 |
| iPhone ‘Watch’ 앱 > 사용 가능한 앱 > 설치 | 실패 | `MIInstallerErrorDomain Code=111`: 무료 서명(free provisioning profile) 앱은 이 경로로 설치 금지. Watch 화면에는 ‘설치할 수 없음, 나중에 다시 시도하십시오’ |

- iPhone이 된 이유: Mac→iPhone 설치는 DDI가 필요 없음. 실행·디버깅에는 필요 → setup-mac의 iPhone 자동 실행(`devicectl process launch`)은 실패(손으로 열면 사용 가능).
- Watch 개발자 모드는 켜져 있었음(원인 아님). 앱 최소 지원 watchOS 10이라 ‘27용으로 빌드 안 해서’도 원인 아님.
- 중간에 해결한 것: iPhone 앱에 든 Watch 앱 서명 파일에 Watch UDID가 빠져 있었음(‘무결성을 확인할 수 없음’) → Xcode에서 ListenClearWatch 스킴·본인 Watch 대상 ⌘B로 등록 → `--renew` 재설치로 포함 확인. 이후 Code=111에서 막힘.
- Xcode 27(watchOS 27 지원)은 **Apple silicon 전용**이라 이 Mac에 설치 불가. watchOS 다운그레이드 불가.

**선택지 (사용자가 나중에 결정)**
1. 유료 Apple Developer Program(연 99달러) — 권장안. 서명 1년, Code=111 제한 해소 → iPhone ‘Watch’ 앱 경유 설치 가능 예상(가입 후 실제 확인 필요), TestFlight 가능(빌드 90일, Watch 앱도 함께 설치, 단 2027년 4월부터 27 SDK 요구 예상 → Intel Mac에서 업로드 불가 가능성). Intel Mac 계속 사용. Mac→Watch 직접 설치·디버깅은 여전히 불가. 유료 팀은 팀 ID가 달라 `Config/Local.xcconfig` 팀 ID 변경 필요, 번들 ID가 무료 팀에 묶여 있으면 변경 필요할 수 있음.
2. Apple silicon Mac + Xcode 27(무료 유지) — 직접 설치 가능, 매주 재설치에 그 Mac 필요.
3. Xcode 27 .xip의 watchOS DDI를 이 Mac에 복사 — 비공식, 성공 불확실(비권장).
4. 당분간 iPhone 앱만 사용.

**참고**: 아내 기기(iOS 26.6.2, watchOS 10.6.2)는 이 문제와 무관. 다만 같은 무료 계정 제한은 동일.

## 아직 확인 못 한 것
- 2026-10-20 빌드 실패 `No Accounts`: Xcode에 Apple ID 로그인이 풀려 있어 새 위젯 확장의 서명 파일을 받지 못함 → 사용자가 Xcode > Settings > Accounts 에서 다시 로그인 필요 (자동 재설치도 이 로그인이 있어야 새 서명 파일을 받을 수 있음)
- 2026-10-22: 10/20에 여러 번 다시 설치했는데도 만료 1시간 전 알림 → Xcode가 옛 서명 파일(10/16 생성)을 다시 써서 만료일이 늘지 않은 것으로 추정. `setup-mac.sh --renew`(이 앱 서명 파일 삭제 후 설치) 추가, 자동 재설치도 `--renew` 사용. 확인할 것: `--renew` 설치 후 ‘다음 만료’가 7일 뒤인지, `build/auto-reinstall.log`에 10/21~22 기록이 있는지
- 2026-10-22 `--renew` 실행 → 서명 파일 3개 삭제 후 `No Accounts`로 빌드 실패. Xcode 설정 화면에는 Apple 계정(로그인됨)이 보이는데 터미널 xcodebuild만 계정을 못 씀. 안내: Xcode에서 ListenClear.xcodeproj 열고 iPhone 선택 후 Product > Build로 새 서명 받은 뒤 `setup-mac.sh --skip-tests`. 스크립트 수정: `--renew`는 서명 파일을 옮겨 두었다가 `No Accounts`면 되돌림. **자동 재설치는 터미널 빌드가 계정을 쓸 수 있어야 하므로, 이 문제가 계속되면 자동 연장이 안 됨** → 재로그인 후 다시 확인 필요
- 2026-10-22 해결: Xcode에서 Product > Build로 새 서명을 받은 뒤 `setup-mac.sh --skip-tests` 설치 → 새 만료 **10월 28일(수) 17:14** (7일 연장 확인). 앱 배너·만료 알림 문구를 `--renew` 안내로 수정
- 남은 확인: Xcode Apple Accounts 재로그인 후 터미널 `--renew`가 성공하는지(성공해야 자동 재설치가 만료를 연장함, 다음 자동 재설치 시점 약 10/26). 안 되면 10/27 알림 때 Xcode 빌드 → 설치
- 2026-10-28 **재설치 성공: 다음 만료 11월 3일 21:16** (clear-profiles → Xcode ⌘B → setup-mac, 빌드 기록 삭제 후)
- 2026-10-28 핫스팟 연결 후 Xcode가 아내 Watch 정보(watchOS 10.6.2 21U594)를 읽음. 새 오류 `Bluetooth connection to the device was invalidated before tunnel could be created` → 앞서 꺼 둔 아내 iPhone 블루투스가 원인으로 추정, 블루투스 켜고 Watch 잠금 해제 상태로 재시도 안내
- 2026-10-28 **원인 확정·해결:** 학교망이 5GHz 전용, 아내 Watch(Series 5)는 2.4GHz 전용 → 본인 iPhone 핫스팟(호환성 최대화)에 Mac·아내 iPhone·Watch를 연결해 Xcode 연결 성공. 아내 기기 앱 설치 결과·다음 만료 확인 대기
- 2026-10-28 블루투스를 꺼도 시간 초과 지속, Watch는 Mac과 같은 Wi-Fi 이름(✓). 네트워크는 학교가 설치한 기숙사 공유기, 본인 기기는 같은 환경에서 성공 → 아내 Watch만의 차이로 **Series 5 = 2.4GHz 전용**(Mac은 5GHz 가능성) 추정. 안내: Mac 채널 대역 확인 → 2.4GHz 이름 또는 본인 iPhone 핫스팟(호환성 최대화), Mac 재시동 후 재시도, 안 되면 아내 iPhone 앱만 먼저
- 2026-10-28 Watch에서 ‘신뢰’ 후 아내 Watch(‘신은지의 Apple Watch’, Series 5)가 Xcode 목록에 나타남. 오류: `A connection to this device could not be established. Operation timed out` + ‘unlocked and associated with the same local area network as this Mac’ → Mac·Watch 직접 Wi-Fi 연결 문제. 안내: Watch 잠금 해제·화면 유지, 세 기기 같은 Wi-Fi(집), Watch가 실제 Wi-Fi 사용하도록 아내 iPhone 블루투스 잠시 끄기
- 2026-10-28 아내 iPhone ‘ej’(iPhone 12 Pro, iOS 26.6.2)는 Xcode에 connected. 아내 Watch는 재시동·재연결 후에도 `devicectl list devices`에 아예 나타나지 않음. 참고: Apple 포럼 ‘Xcode 26.4 refuses to pair with my Series 4 iWatch’(watchOS 10.6.2) — 세 기기 같은 Wi-Fi(Bonjour), iPhone·Watch·Mac·공유기 재시동, 계정 재로그인으로 해결 사례. Mac이 `dhcp-10-9-…` 큰 네트워크로 보여 집 Wi-Fi에서 재시도 안내. 안 되면 Watch 재짝짓기 검토 또는 아내 iPhone 앱만 먼저 설치
- 2026-10-28 아내 Watch(watchOS 10.6.2) 설정에 개발자 모드 메뉴 없음 → Xcode Devices and Simulators에서 아내 iPhone을 통해 Watch를 인식시키면 생긴다고 안내 (SETUP 보완). 결과 대기
- 2026-10-28 아내 기기 설치 시작(무료 계정으로 먼저 시도, 아내 iPhone iOS 26 이상 확인). `setup-mac.sh`가 iPhone·Watch 여러 대를 고르거나(`--all`이면 모두) 각 기기를 대상으로 빌드·설치하도록 수정, 자동 재설치는 연결된 기기 모두. 확인할 것: 아내 iPhone·Watch(watchOS 10.6.2) 설치, 무료 계정 기기 수 제한에 걸리는지
- 2026-10-28 clear-profiles → Xcode ⌘B 성공 → `setup-mac.sh` 실패: `unable to read input file …/df145e2c….mobileprovision: No such file` (ListenClearWatch). 터미널 빌드 기록(`build/DerivedData`)에 옮겨진 옛 Watch 서명 파일 이름이 남아 있었음 → clear-profiles가 `build/DerivedData`도 지우고, setup-mac은 `--renew` 때 빌드 기록 삭제 + 이 오류면 DerivedData 비우고 한 번 더 빌드
- 2026-10-28(만료 당일) 사용자가 즉시 재설치 방법 문의 → 자동 연장이 안 된 것으로 보임. `tools/clear-profiles.sh`(이 앱 서명 파일만 옮김) 추가, 안내: clear-profiles → Xcode ⌘B → `setup-mac.sh --skip-tests`. `build/auto-reinstall.log` 결과 받아 원인 기록 필요
- 2026-12-10 본인 iPhone(iOS 27.2.1)은 `setup-mac.sh`로 설치 성공(다음 만료 12월 17일 13:29). 본인 Watch(watchOS 27.2.1)는 Xcode Devices에서 `The developer disk image could not be mounted on this device` + Preparing 멈춤 → setup-mac Watch 빌드가 `Device is busy (Preparing …)`로 시간 초과. Xcode 26.2로 iOS 27 iPhone 설치는 됐으므로 버전 차이만으로 단정하지 않음(iOS 17·watchOS 10 이후 공용 개발자 디스크 이미지). Watch는 iPhone 경유 무선(블루투스→Wi-Fi) 연결이라 연결·준비 단계 문제 가능성을 먼저 확인. 안내 순서: Watch 충전기·잠금 해제·개발자 모드 확인 → Watch·iPhone·Mac 재시동, Xcode Devices 창 열고 준비 대기 → 학교망 대신 iPhone 핫스팟으로 시도 → 그래도 안 되면 Xcode 업데이트(watchOS 27 지원 버전, Intel Mac 가능 여부 확인 필요). 성공 시 `setup-mac.sh --watch-only`. 결과 대기
- 2026-12-10 상세 로그로 원인 재판단: CoreDeviceError 12040, `enablePersonalizedDDI` 중 Watch가 Xcode 26.6의 watchOS_DDI(17F113)를 `0xe8000076 Could not support development`로 거부. iPhone은 설치(DDI 불필요)만 성공하고 자동 실행(`devicectl process launch`, DDI 필요)은 실패 → iPhone도 같은 상태로 추정. 원인: watchOS 27 기기에 Xcode 26 DDI(또는 Watch 개발자 모드 꺼짐). watchOS 27 지원 Xcode 27은 **Apple silicon 전용**이라 이 Intel Mac에서는 설치 불가. 우회 시도 안내: Watch 개발자 모드 확인 → iPhone ‘Watch’ 앱 > 사용 가능한 앱 > ListenClear ‘설치’(Watch 앱이 iPhone 앱에 포함되어 있음). 장기: Apple silicon Mac 필요. 결과 대기
- 2026-12-10 시도 결과: Watch 개발자 모드는 켜져 있었음(껐다 켜도 동일). iPhone ‘Watch’ 앱 > 사용 가능한 앱 > ListenClear ‘설치’ → 진행 후 다시 ‘설치’ 버튼으로 돌아옴, Watch에서 앱을 누르면 ‘무결성을 확인할 수 없기 때문에 이 앱을 설치할 수 없습니다’. 서명·서명 파일(이 Watch UDID 포함 여부) 문제로 추정 → 빌드된 `ListenClear.app/Watch/ListenClearWatch.app`(+위젯 appex)의 embedded.mobileprovision에 Watch UDID·만료일, codesign 검증, 아키텍처 확인 요청. 결과 대기
- 2026-12-10 검사 결과: iPhone 앱에 든 Watch 앱·위젯의 서명 파일 모두 **이 Watch UDID 미포함**(만료 12/17 13:29, codesign 통과, arm64_32+arm64) → ‘무결성’ 오류 원인 = 서명 파일에 Watch 미등록. setup-mac의 Watch 빌드가 Preparing에서 시간 초과로 기기 등록 전에 멈춤. 안내: 서명 파일 기기 목록 확인 → Xcode에서 ListenClearWatch 스킴·본인 Watch 대상 ⌘B로 기기 등록 시도 → `--renew`로 iPhone 재설치 → iPhone ‘Watch’ 앱에서 설치. 결과 대기
- 2026-12-10 Xcode에서 ListenClearWatch·본인 Watch 대상 ⌘B 성공 → `--renew` 재설치 후 서명 파일에 Watch 포함(1, 만료 12/17 14:24) 확인. iPhone ‘Watch’ 앱에서 설치 → Watch에 ‘설치할 수 없음, 나중에 다시 시도하십시오’(새 오류). 안내: Xcode 종료(Preparing 점유 해제) → Watch의 남은 ListenClear 아이콘 삭제·재시동 → `devicectl device install app`으로 Watch에 직접 설치해 상세 오류 확인 → 안 되면 Watch 앱에서 다시 설치. 결과 대기
- 2026-12-10 `devicectl device install app`(Watch 직접 설치) → 설치 전 ‘Enabling developer disk image services’에서 같은 12040 실패(이번엔 0xe8000004 kAMDReadError). Mac→Watch 직접 설치 경로는 DDI 문제로 막힘 확정. 남은 경로: iPhone ‘Watch’ 앱 설치(DDI 불필요)를 깨끗한 상태로 재시도(Xcode 종료, Watch 아이콘 삭제·재시동, iPhone 기기 관리 신뢰 확인). 안 되면 선택지: Apple silicon Mac(Xcode 27), 또는 Xcode 27 .xip의 watchOS DDI를 Intel Mac에 복사하는 비공식 방법(성공 불확실). 결과 대기
- 2026-12-10 깨끗한 상태로 iPhone ‘Watch’ 앱 설치 재시도 → 진행 표시는 끝까지 차지만 Watch에 앱 없음, iPhone은 다시 ‘설치’ 버튼(오류 문구 없음). 원인 파악을 위해 Mac ‘콘솔’ 앱으로 iPhone(Z) 로그 스트리밍(검색 `watchkitapp`, `appconduit`) 중 설치를 눌러 실패 이유 확인 요청. 결과 대기
- 2026-12-10 **원인 확정(iPhone 경유 설치):** 콘솔 로그 `MIInstallerErrorDomain Code=111` — ‘…watchkitapp is authorized by a free provisioning profile, but apps validated by those are not allowed to be installed from this source’ (ApplicationVerificationFailed). Watch가 **무료 계정 서명 앱은 iPhone ‘Watch’ 앱 경유 설치를 거부**함(무료 서명은 Xcode·devicectl 직접 설치만 허용). 직접 설치는 Xcode 26.6 DDI가 watchOS 27에서 막힘 → 이 Intel Mac·무료 계정 조합으로는 본인 Watch 설치 불가. 선택지: ① 유료 Apple Developer Program(연 99달러, 서명 1년·iPhone 경유 설치 가능 예상, Intel Mac 계속 사용) ② Apple silicon Mac + Xcode 27(무료, 매주 재설치) ③ Xcode 27 DDI 복사(비공식, 불확실) ④ 당분간 iPhone만. 사용자 결정 대기
- 2026-10-22 마지막 설치는 `--renew` 없이 실행 → 터미널 빌드가 Apple 계정을 쓸 수 있는지(자동 연장 가능 여부)는 아직 모름. 사용자에게 Xcode 계정 재로그인 후 `--renew` 시험 요청
- 2026-10-22 사용자가 자동 재설치를 다시 켬(`install-agent.sh`, 이후 재설치는 `--renew` 사용). 만료 10/28 17:14 기준 약 10/26 17시부터 재설치 시도 → `build/auto-reinstall.log`·Mac 알림으로 성공 여부와 새 만료일 확인 필요
- 실제 만료 2일 전 자동 재설치가 저절로 되는지 (`--renew` 적용 후 다음 주기에 다시 확인)

## 남은 작업 (다음 순서 후보)
- **본인 Watch 설치 방향 결정**(유료 계정 / Apple silicon Mac / iPhone만) — 위 ‘2026-12-10 본인 Watch 설치 불가’ 참고. 결정 후 해당 절차 안내·설정 변경
- OpenAI 음성 인식 엔진 (Phase 1 마지막 항목)
- Anthropic 키를 넣으면: 사전에 없는 표현의 AI 풀이 확인 (선택 사항)
- 보류된 실기기 테스트: 30분 배터리 소모, 실제 대화 사용
- 아내 iPhone·Watch(watchOS 10.6.2) 설치 진행 중(2026-10-28, 무료 계정으로 먼저 시도. 기기 수 제한에 걸리면 유료 계정 전환 검토)

## 새 세션에서 이어 하는 법
- 사용자: Claude Code에서 이 저장소(Hyunoh/listenclear)를 열고 "docs/PROGRESS.md 읽고 이어서 ○○ 기능 추가해 줘"처럼 요청한다.
- Claude: 이 문서 → `CLAUDE.md` → 필요한 부분의 `docs/PRD.md`·`docs/TRD.md` 순으로 읽는다. 코드를 바꾸면 커밋·푸시하고, 사용자에게 Mac에서 `git pull` → `./tools/setup-mac.sh --skip-tests` 한 줄로 설치를 안내한다. 확인된 내용은 이 문서에 반영한다.

## 코드 위치 요약
| 기능 | 파일 |
|---|---|
| 앱 중심(녹음·인식·확정·번역·Watch 통신) | `iOS/App/AppModel.swift` |
| 발화 구분 규칙 | `Packages/ListenCore/Sources/ListenCore/Transcript/SegmentPolicy.swift` |
| 인식 엔진 | `iOS/Speech/` (Deepgram·Apple·EngineRouter) |
| Watch↔iPhone 메시지 | `Packages/ListenCore/Sources/ListenCore/Protocol/WCMessage.swift` |
| Watch 화면·상태 | `Watch/Views/RecordView.swift`, `Watch/Views/WordLookupView.swift`, `Watch/App/WatchModel.swift` |
| 실시간·기록·노트·퀴즈 화면 | `iOS/UI/` (LiveTranscriptView, SessionDetailView, NotesView, QuizView, DictionarySheet) |
| 기록 문단 묶기 | ListenCore `Transcript/ParagraphGrouping.swift` |
| 잠금·백그라운드 유지(무음 재생) | `iOS/Audio/KeepAliveAudio.swift` |
| Watch 빠른 실행(컴플리케이션·제어 센터) | `WatchWidgets/`, `WatchShared/QuickStart.swift` |
| 다시 듣기 | `iOS/Audio/SegmentPlayer.swift`, `iOS/UI/PlaybackControls.swift` |
| 번역(DeepL) | `iOS/Translation/TranslationService.swift`, ListenCore `Translation/` |
| 사전(Oxford)·AI 풀이·Thesaurus | `iOS/Dictionary/`, ListenCore `Dictionary/`·`Thesaurus/` |
| 퀴즈 출제 | ListenCore `Quiz/Quiz.swift` |
| 만료 알림·자동 재설치 | `iOS/App/ExpiryNotifier.swift`, `tools/auto-reinstall/` |
| 설정 | `iOS/Settings/` |
| 빌드·설치 | `tools/setup-mac.sh`, `project.yml` |

