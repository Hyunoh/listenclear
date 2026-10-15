# ListenClear — Phase 0 설치·검증 가이드

Phase 0의 목적은 **가장 불확실한 기술 요소를 실제 기기에서 먼저 확인**하는 것입니다.
- Watch 마이크 → iPhone → 음성 인식 → Watch 화면 표시가 실시간으로 동작하는가
- 손목을 내리거나 iPhone이 잠겨도 녹음·인식이 계속되는가
- 지연 시간과 발화 단위 확정(균형 프리셋)이 실제 대화에서 쓸 만한가

> 이 단계의 앱은 검증용 최소 기능만 있습니다. 사전·노트·퀴즈·번역·기록 화면은 Phase 1 이후에 추가합니다.
> 코드는 Linux 클라우드 환경에서 작성되어 **아직 한 번도 컴파일되지 않았습니다.** 첫 빌드에서 오류가 나면 오류 메시지를 그대로 알려 주시면 바로 수정하겠습니다.

---

## 1. 준비물

| 항목 | 내용 |
|---|---|
| Mac | Xcode 26 이상 설치 |
| Apple 계정 | 무료 Apple ID로 가능 (Xcode > Settings > Accounts에 로그인) |
| 도구 | Homebrew, XcodeGen (`brew install xcodegen`) |
| 기기 | iPhone (iOS 26 이상), Apple Watch (watchOS 10 이상) |
| Deepgram 키 | https://console.deepgram.com 가입 → API Keys → Create Key (가입 시 무료 크레딧 제공) |

## 2. 프로젝트 만들기

```bash
cd ListenClear
cp Config/Local.xcconfig.example Config/Local.xcconfig
# Local.xcconfig 를 열어 DEVELOPMENT_TEAM, LC_BUNDLE_ID 를 채운다
xcodegen generate
open ListenClear.xcodeproj
```

- **DEVELOPMENT_TEAM 찾는 법**: Xcode > Settings > Accounts에서 Apple ID를 선택하면 "(Personal Team)" 항목이 보입니다. 프로젝트를 한 번 열고 Signing & Capabilities에서 Team을 고르면, Build Settings의 `DEVELOPMENT_TEAM`에 10자리 ID가 표시됩니다.
- **LC_BUNDLE_ID**: 다른 사람과 겹치지 않는 값으로 정합니다. 예) `com.hyunohkim.listenclear`
- 앱 이름(가칭)을 바꾸려면 `project.yml`의 `APP_DISPLAY_NAME` 한 줄만 바꾸고 `xcodegen generate`를 다시 실행합니다.

## 3. 공용 로직 테스트 (선택, 권장)

발화 구분 규칙(SegmentPolicy), 오디오 청크 형식, 메시지 형식, 통계·CSV를 검증하는 단위 테스트입니다.

```bash
cd Packages/ListenCore
swift test
```

## 4. 기기에 설치

1. **개발자 모드 켜기**
   - iPhone: 설정 > 개인정보 보호 및 보안 > 개발자 모드 → 켬 → 재시동
   - Watch: iPhone을 Mac에 연결한 상태에서 Xcode가 Watch를 인식하면, Watch의 설정 > 개인정보 보호 및 보안 > 개발자 모드 → 켬
2. iPhone을 USB로 Mac에 연결합니다. Xcode 상단에서 scheme **ListenClear**와 내 iPhone을 선택하고 ▶ 실행합니다.
3. 처음 실행하면 iPhone에서 "신뢰하지 않는 개발자" 안내가 나옵니다. 설정 > 일반 > VPN 및 기기 관리에서 내 Apple ID를 신뢰합니다.
4. **Watch 앱 설치**: scheme을 **ListenClearWatch**로 바꾸고, 대상 기기로 Watch를 선택한 뒤 ▶ 실행합니다. 또는 iPhone의 Watch 앱 > 사용 가능한 앱에서 설치합니다.
5. iPhone 앱 > 설정 탭에서 **Deepgram API 키**를 입력하고 저장합니다.
6. 마이크·음성 인식 권한 요청이 나오면 허용합니다.

> 무료 계정으로 설치한 앱은 **7일 후 실행되지 않습니다.** 그때는 Xcode에서 ▶ 실행을 다시 하면 데이터가 유지된 채 재설치됩니다. 만료 알림과 Mac 자동 재설치는 이후 단계에서 추가합니다.

## 5. Phase 0 검증 항목

각 항목을 시험한 뒤 결과(된다/안 된다, 표시된 수치)를 알려 주세요. iPhone 실시간 화면 아래의 **진단** 영역에 수치가 표시되고, 녹음을 정지하면 **발화 단위 로그 CSV**를 내보낼 수 있습니다.

| # | 시험 | 확인할 것 |
|---|---|---|
| 1 | iPhone 앱을 연 채로 Watch에서 **녹음** → 영어 영상·팟캐스트 재생 | Watch와 iPhone에 글이 실시간으로 나오는가, Watch 상단 지연(ms) |
| 2 | 녹음 중 **Watch 손목을 내림** 5분 → 다시 올림 | 녹음이 끊기지 않았는가 (iPhone 화면의 녹음 시간과 텍스트) |
| 3 | iPhone에서 녹음 시작 → **iPhone 잠금** 5분 | 잠금 해제 후 그동안의 텍스트가 모두 있는가 |
| 4 | iPhone 앱에서 **Watch 대기 모드** 켬 → iPhone 잠금 → Watch에서 녹음 시작 | 잠긴 iPhone이 Watch 명령을 받아 녹음을 시작하는가 |
| 5 | 대기 모드 **끈** 상태로 iPhone 앱을 백그라운드로 보낸 뒤 Watch에서 녹음 시작 | 시작되는가, 아니면 안내 문구가 나오는가 |
| 6 | 녹음 중 **엔진 전환** (Watch 엔진 버튼 / iPhone 엔진 칩) | 텍스트가 끊김 없이 이어지는가, 엔진별 체감 정확도 |
| 7 | 쉬지 않고 말하는 뉴스·팟캐스트 10분 | 확정 이유 분포, 확정 지연 p50/p95, 평균 단어 수 (CSV 내보내기) |
| 8 | 설정에서 발화 구분 프리셋(빠름/균형/문장 완결성) 바꿔 7번 반복 | 프리셋별 체감, CSV 비교 |
| 9 | 30분 연속 녹음 | Watch·iPhone 배터리 감소량(%) |
| 10 | 실제 대화(카페·상점 등) 1회 | 실사용 체감, 불편한 점 |

## 6. 알려진 위험과 대응 (Phase 0에서 확인)

- **Watch 손목을 내리면 녹음 중단** → 다음 대안을 차례로 적용합니다: 확장 실행 세션(`WKExtendedRuntimeSession`), 운동 세션(`HKWorkoutSession`).
- **Watch 마이크 입력 API(AVAudioEngine) 문제** → 녹음 파일 방식으로 바꿉니다.
- **iPhone이 백그라운드에서 Watch 시작 명령을 처리하지 못함** → 대기 모드 사용을 기본 흐름으로 정합니다.
- **XcodeGen이 Watch 앱을 iPhone 앱 안에 넣지 못함** (빌드 오류 "Watch app not embedded" 등) → 오류 메시지를 알려 주시면 `project.yml`을 수정합니다.
