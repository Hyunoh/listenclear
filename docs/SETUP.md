# ListenClear — Phase 0 설치·검증 가이드

Phase 0의 목적은 **가장 불확실한 기술 요소를 실제 기기에서 먼저 확인**하는 것입니다.
- Watch 마이크 → iPhone → 음성 인식 → Watch 화면 표시가 실시간으로 동작하는가
- 손목을 내리거나 iPhone이 잠겨도 녹음·인식이 계속되는가
- 지연 시간과 발화 단위 확정(균형 프리셋)이 실제 대화에서 쓸 만한가

> 현재 구현: 실시간 받아쓰기, 기록·문장 다시 듣기(Phase 1), DeepL 한국어 번역(Phase 4). 사전·노트·퀴즈는 Phase 3에서 추가합니다.
> DeepL 키는 `./tools/setup-mac.sh --reset-deepl` 실행 시 입력하거나, iPhone 설정 > 번역에서 직접 입력합니다.
> 코드는 Linux 클라우드 환경에서 작성되어 **아직 한 번도 컴파일되지 않았습니다.** 첫 빌드에서 오류가 나면 오류 메시지를 그대로 알려 주시면 바로 수정하겠습니다.

---

## 1. 자동 설치 (권장)

Mac 터미널에서 아래 명령을 실행하면 **빌드부터 iPhone·Apple Watch 설치, API 키 설정까지 자동으로** 진행됩니다.

```bash
git clone https://github.com/Hyunoh/listenclear.git
cd listenclear
./tools/setup-mac.sh
```

스크립트가 자동으로 하는 일:
1. **개발 도구 확인**: Xcode 버전을 확인하고, 프로젝트 생성 도구(XcodeGen)가 없으면 자동으로 내려받습니다. Homebrew는 필요하지 않습니다(Intel Mac 포함).
2. **서명 설정**: Xcode에 로그인한 Apple ID에서 팀 ID를 찾고, 번들 ID를 만들어 `Config/Local.xcconfig`를 생성합니다.
3. **Deepgram API 키**: 처음 한 번만 붙여 넣으면 Mac 키체인에 보관합니다. 앱은 첫 실행 때 이 키를 iPhone 키체인에 자동 저장하므로, iPhone에서 따로 입력할 필요가 없습니다.
4. **프로젝트 생성·테스트**: Xcode 프로젝트를 만들고 공용 로직 단위 테스트를 실행합니다.
5. **빌드·설치**: 연결된 iPhone·Apple Watch를 찾아 빌드·설치하고, iPhone에서 앱을 실행합니다.

옵션:

| 명령 | 용도 |
|---|---|
| `./tools/setup-mac.sh --reset-key` | Deepgram 키를 바꿀 때 |
| `./tools/setup-mac.sh --skip-tests` | 단위 테스트를 건너뛰고 빠르게 재설치할 때 |
| `./tools/setup-mac.sh --build-only` | 기기 없이 빌드만 확인할 때 |

코드가 수정되면 `git pull` 후 스크립트를 다시 실행하면 됩니다. 7일 만료 시 재설치도 같은 방법입니다(데이터 유지).

실패하면 스크립트가 원인과 로그 마지막 부분을 보여 줍니다. 그 내용을 Claude에게 그대로 보내 주세요.

### 처음 한 번만 직접 해야 하는 일 (Apple 정책상 자동화 불가)

| 순서 | 할 일 | 위치 |
|---|---|---|
| 1 | Xcode 설치 (App Store) | Mac |
| 1-1 | GitHub 접근 토큰 발급 (아래 ‘GitHub 로그인’ 참고) — 비공개 저장소를 내려받을 때 비밀번호 대신 사용 | 웹 |
| 2 | Xcode > Settings > Accounts 에서 Apple ID 로그인 | Mac |
| 3 | iPhone을 USB로 연결 → "이 컴퓨터를 신뢰" | iPhone |
| 4 | 설정 > 개인정보 보호 및 보안 > 개발자 모드 켜기 → 재시동 | iPhone |
| 5 | (Xcode가 Watch를 인식한 뒤) 설정 > 개인정보 보호 및 보안 > 개발자 모드 켜기 | Apple Watch |
| 6 | 첫 실행 시: 설정 > 일반 > VPN 및 기기 관리 > 내 Apple ID 신뢰 | iPhone |
| 7 | 마이크·음성 인식 권한 "허용" | iPhone, Watch |
| 8 | Deepgram 가입 후 API 키 발급 (https://console.deepgram.com) | 웹 |

### GitHub 로그인 (비공개 저장소 내려받기)

GitHub는 터미널에서 계정 비밀번호를 받지 않습니다. 대신 **접근 토큰**을 한 번 발급해 비밀번호 자리에 넣습니다.

1. https://github.com/settings/personal-access-tokens/new 접속 (GitHub 로그인)
2. Token name: `listenclear-mac`, Expiration: 원하는 기간
3. Repository access: **Only select repositories** → `Hyunoh/listenclear` 선택
4. Permissions > Repository permissions > **Contents: Read-only**
5. **Generate token** → `github_pat_`로 시작하는 토큰을 복사
6. 터미널에서 `git clone` 실행 시
   - Username: `Hyunoh`
   - Password: 복사한 토큰 붙여 넣기 (화면에 보이지 않는 것이 정상)

Mac이 토큰을 키체인에 기억하므로, 이후 `git pull` 때는 다시 묻지 않습니다.

### Mac에서 Claude Code를 쓰면 더 자동화됩니다

이 저장소 폴더에서 Mac용 Claude Code(터미널의 `claude`)를 실행하면, Claude가 Mac에서 직접 스크립트를 실행합니다. 빌드 오류가 나면 코드를 고치고 다시 설치하는 과정까지 반복할 수 있습니다. 작업 지침은 저장소의 `CLAUDE.md`에 들어 있습니다.

### 무료 계정 7일 만료: 직접 다시 설치하기
```
cd ~/listenclear && git pull && ./tools/setup-mac.sh --skip-tests --renew
```
- `--renew`가 있어야 만료일이 7일 늘어납니다. 없으면 Xcode가 Mac에 남아 있는 옛 서명을 다시 써서 만료일이 그대로입니다.
- 끝나면 ‘다음 만료: ○월 ○일’이 표시됩니다.
- **앱을 iPhone에서 지우지 마세요.** 만료되어 열리지 않아도 위에 다시 설치하면 기록·노트가 그대로 남습니다.
- `No Accounts` 오류로 실패하면(터미널 빌드가 Xcode 계정을 못 씀): `./tools/clear-profiles.sh` → Xcode에서 `ListenClear.xcodeproj`를 열고 iPhone 선택 후 Product > Build(⌘B) → `./tools/setup-mac.sh --skip-tests`

### 아내 iPhone·Watch에도 설치하기 (같은 Mac, 같은 무료 계정)
- 아내 기기는 본인 Apple 계정으로 서명해 설치합니다(아내 Apple ID 불필요). 처음 설치할 때 무료 계정에 기기로 등록됩니다.
- 처음 한 번만(아내 기기에서):
  1. iPhone을 USB로 Mac에 연결 → 잠금 해제 → ‘이 컴퓨터를 신뢰’ → 기기 암호 입력
  2. iPhone 설정 > 개인정보 보호 및 보안 > **개발자 모드** 켜기 → 재시동 → ‘켜기’ (메뉴가 없으면 Xcode의 Window > Devices and Simulators를 연 채로 다시 연결)
  3. Watch 설정 > 개인정보 보호 및 보안 > **개발자 모드** 켜기 → 재시동 (Watch는 아내 iPhone과 짝지어진 상태, 손목에 차고 잠금 해제)
     - 이 메뉴는 Watch가 **한 번 Xcode에 연결되어 인식된 뒤에만** 나타납니다(watchOS 10.6.2에서 처음에는 없음, 2026-10-28 확인).
     - 메뉴를 나타나게 하는 법: 아내 iPhone을 케이블로 연결(개발자 모드 켠 상태) → Watch 잠금 해제·iPhone 가까이, Wi-Fi·블루투스 켬(Mac과 같은 Wi-Fi) → Xcode **Window > Devices and Simulators**에서 아내 iPhone 선택 → Watch가 목록(또는 Paired Watches)에 나타나고 Watch에 ‘신뢰’ 창이 뜨면 신뢰 → 준비(Preparing…)가 끝날 때까지 몇 분~10분 대기 → Watch 설정에 개발자 모드가 생김
     - 나타나지 않으면 Watch·iPhone 재시동, 케이블 다시 연결 후 Devices 창을 연 채로 다시 기다림
     - 목록에 나타났는데 `Operation timed out`이면 Mac이 Wi-Fi로 Watch에 닿지 못한 것: **Apple Watch Series 5 이하는 2.4GHz Wi-Fi만** 씁니다. Mac이 5GHz면(Option 누르고 Wi-Fi 아이콘 클릭 → 채널 확인) 2.4GHz 전용 Wi-Fi 이름에 연결하거나, 본인 iPhone 개인용 핫스팟(‘호환성 최대화’ 켬 = 2.4GHz)에 Mac·아내 iPhone·Watch를 함께 연결한 뒤 Mac 재시동 후 다시 시도
- 설치: `./tools/setup-mac.sh --skip-tests` → iPhone·Watch가 여러 대면 번호로 고르라고 묻습니다(a = 모두). 묻지 않고 모두: `--all`
- 설치 후 아내 iPhone: 설정 > 일반 > VPN 및 기기 관리 > 개발자 앱(본인 Apple ID) > **신뢰**
- 7일 만료는 두 분 기기가 같습니다. 자동 재설치는 그 시각 Mac 근처(같은 Wi-Fi)에 있는 기기 모두에 다시 설치합니다.
- **아내 Watch(Series 5)는 2.4GHz Wi-Fi만** 씁니다. 학교 기숙사 Wi-Fi는 5GHz 전용이라 이 Wi-Fi에서는 Mac이 아내 Watch에 연결하지 못합니다(자동 재설치도 아내 Watch는 못 함). 아내 Watch 설치·재설치 순서:
  1. 본인 iPhone 설정 > 개인용 핫스팟 > ‘다른 사람의 연결 허용’과 **‘호환성 최대화’** 켜기
  2. Mac, 아내 iPhone, 아내 Watch(설정 > Wi-Fi)를 그 핫스팟에 연결 (아내 iPhone·Mac의 **블루투스는 켜 둠** — Xcode가 Watch 연결을 블루투스로 시작한 뒤 Wi-Fi로 넘어감. 끄면 `Bluetooth connection … invalidated before tunnel could be created` 오류)
  3. `./tools/setup-mac.sh --skip-tests --renew` → 기기 선택에서 `a` (터미널 빌드가 `No Accounts`면 `./tools/clear-profiles.sh` → Xcode에서 Product > Build → `./tools/setup-mac.sh --skip-tests`)

### 무료 계정 7일 만료 대비: 자동 재설치 켜기 (한 번만)
```
./tools/auto-reinstall/install-agent.sh
```
- Mac이 6시간마다 남은 기간을 확인하고, 만료 2일 전부터 iPhone·Watch 앱을 다시 설치합니다(노트·기록 유지).
- 그 시각에 Mac이 켜져 있고, iPhone·Watch가 같은 Wi-Fi에 있어야 합니다. 실패하면 6시간 뒤 다시 시도합니다.
- 결과는 Mac 알림과 `build/auto-reinstall.log`. 지금 바로 재설치: `./tools/auto-reinstall/reinstall.sh --force`
- 끄기: `./tools/auto-reinstall/uninstall-agent.sh` (유료 계정으로 설치되면 스스로 꺼집니다)
- iPhone에도 만료 24시간·2시간 전 알림이 옵니다(설정 탭 > 설치 만료에서 확인·미리 보기).

## 2. 수동 설치 (자동 설치가 안 될 때)

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig   # DEVELOPMENT_TEAM, LC_BUNDLE_ID 입력
xcodegen generate
open ListenClear.xcodeproj
```
1. Xcode에서 scheme **ListenClear**와 내 iPhone을 선택하고 ▶ 실행합니다.
2. scheme **ListenClearWatch**와 내 Watch를 선택하고 ▶ 실행합니다.
3. Deepgram 키는 iPhone 앱 > 설정 탭에서 입력합니다.

## 3. 공용 로직 테스트만 따로 실행

```bash
cd Packages/ListenCore && swift test
```

## 4. Phase 0 검증 항목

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

## 5. 알려진 위험과 대응 (Phase 0에서 확인)

- **Watch 손목을 내리면 녹음 중단** → 다음 대안을 차례로 적용합니다: 확장 실행 세션(`WKExtendedRuntimeSession`), 운동 세션(`HKWorkoutSession`).
- **Watch 마이크 입력 API(AVAudioEngine) 문제** → 녹음 파일 방식으로 바꿉니다.
- **iPhone이 백그라운드에서 Watch 시작 명령을 처리하지 못함** → 대기 모드 사용을 기본 흐름으로 정합니다.
- **XcodeGen이 Watch 앱을 iPhone 앱 안에 넣지 못함** (빌드 오류 "Watch app not embedded" 등) → 오류 메시지를 알려 주시면 `project.yml`을 수정합니다.

### Watch가 iPhone·Mac보다 새 OS일 때 (2026-12-10 확인)
- 증상: Xcode Devices에 `The developer disk image could not be mounted on this device`, Watch가 ‘Preparing…’에서 멈춤, `setup-mac.sh`는 `Device is busy (Preparing …)` 시간 초과. iPhone은 설치되지만 자동 실행은 실패.
- 원인: Xcode가 기기 OS보다 오래됨(예: Xcode 26 + watchOS 27). Watch는 설치에도 개발자 디스크 이미지가 필요해 설치 자체가 막힌다.
- 무료 계정으로는 iPhone ‘Watch’ 앱 경유 설치도 막힌다(`MIInstallerErrorDomain Code=111`, 무료 서명 앱은 이 경로 금지).
- 해결: 기기 OS를 지원하는 Xcode로 업데이트(Xcode 27은 Apple silicon Mac 전용), 또는 유료 Apple Developer Program으로 iPhone ‘Watch’ 앱·TestFlight 경로 사용. 자세한 경과는 `docs/PROGRESS.md`.
