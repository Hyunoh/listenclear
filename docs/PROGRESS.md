# ListenClear 진행 기록 (작업 이어 하기용)

> 마지막 갱신: 2026-10-16
> 다음 세션은 이 문서와 `CLAUDE.md`, `docs/PRD.md`, `docs/TRD.md`를 먼저 읽고 시작한다.

## 사용자·환경
- 사용자는 개발자가 아니며, 모든 설명은 한국어·공적인 문체로 한다.
- Intel Mac(macOS 26), Xcode 26, 무료 Apple 계정. iPhone SE(iOS 26.6.2), Apple Watch Series 9(watchOS 26.6).
- 아내 Watch는 watchOS 10.6.2 → Watch 코드는 watchOS 10 API만 사용.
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

## 아직 확인 못 한 것
- 실제 만료 2일 전 자동 재설치가 저절로 되는지 (2026-10-16 설치 기준, 약 10월 21~23일에 Mac 알림·`build/auto-reinstall.log` 확인)

## 남은 작업 (다음 순서 후보)
- OpenAI 음성 인식 엔진 (Phase 1 마지막 항목)
- Anthropic 키를 넣으면: 사전에 없는 표현의 AI 풀이 확인 (선택 사항)
- 보류된 실기기 테스트: 30분 배터리 소모, 실제 대화 사용
