# ListenClear — Claude 작업 지침

## 소통
- 사용자에게 하는 모든 설명은 **한국어**로, 공적이고 전문적인 문체로 작성한다.
- 사용자는 개발자가 아니다. 명령 결과를 그대로 붙이기보다 무엇이 되었고 무엇을 해야 하는지 설명한다.

## 프로젝트
- 영어 리스닝 보조 앱. Apple Watch 마이크로 들은 영어를 iPhone이 인식해 Watch·iPhone에 실시간 원문으로 보여준다.
- 기획·설계: `docs/PRD.md`, `docs/TRD.md`. 설치·검증: `docs/SETUP.md`. **진행 기록·다음 할 일: `docs/PROGRESS.md` (세션 시작 시 먼저 읽는다)**
- 현재 단계: Phase 0 완료, Phase 1(기록·다시 듣기)·Phase 3(사전·노트·퀴즈·Thesaurus 동의어/반의어·Watch 단어 조회)·Phase 4(DeepL 번역)·Phase 5(만료 알림·Mac 자동 재설치 `tools/auto-reinstall`) 구현. 2026-10-20 실사용 개선(잠금 유지·Watch 빠른 실행 위젯 확장·번역 연동·길게 눌러 사전·기록 문단 보기) 구현. 2026-10-29 중국어 듣기 모드(듣기 언어 선택, 네이버 중국어사전 자동 읽기, 영어 모드는 그대로) 구현. 2026-11-24 기록 텍스트 내보내기(원문만/원문+번역) 구현. OpenAI 엔진은 아직 구현하지 않는다.

## Mac에서 실행 중일 때 (빌드·설치)
- 빌드·설치는 `./tools/setup-mac.sh`로 한다. 로그는 `build/setup.log`.
  - 기기 없이 컴파일만 확인: `./tools/setup-mac.sh --build-only --skip-tests`
  - 공용 로직 테스트: `cd Packages/ListenCore && swift test`
- 빌드가 실패하면 `build/setup.log`의 `error:` 줄을 읽고 코드를 고친 뒤, 성공할 때까지 `--build-only`로 다시 확인한다. 그다음 기기 설치까지 진행한다.
- Xcode 프로젝트(`*.xcodeproj`)는 생성물이다. 설정 변경은 `project.yml`에서 하고 `xcodegen generate`로 다시 만든다.
- `Config/Local.xcconfig`, `Config/Secrets.xcconfig`에는 개인 서명 정보와 API 키가 들어 있다. 절대 커밋하거나 출력하지 않는다.
- Apple 정책상 사람이 해야 하는 단계(Apple ID 로그인, 기기의 개발자 모드·신뢰, 권한 허용)는 사용자에게 한국어로 정확한 위치를 안내한다.

## 코드 규칙
- Swift 5 언어 모드, SwiftUI. iOS 26 이상, **watchOS 10 이상**(사용자 아내의 Watch가 watchOS 10.6.2). Watch 코드에는 watchOS 11+ 전용 API를 쓰지 않는다.
- 플랫폼과 무관한 로직은 `Packages/ListenCore`에 두고 단위 테스트를 함께 작성한다.
- 주석과 화면 문구는 한국어로 쓴다.
