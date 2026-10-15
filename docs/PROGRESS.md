# ListenClear 진행 기록 (작업 이어 하기용)

> 마지막 갱신: 2026-10-15 · 마지막 커밋: `69b743d` (범위 선택 중 스크롤 복구, 퀴즈 힌트)
> 다음 세션은 이 문서와 `CLAUDE.md`, `docs/PRD.md`, `docs/TRD.md`를 먼저 읽고 시작한다.

## 사용자·환경
- 사용자는 개발자가 아니며, 모든 설명은 한국어·공적인 문체로 한다.
- Intel Mac(macOS 26), Xcode 26, 무료 Apple 계정. iPhone SE(iOS 26.6.2), Apple Watch Series 9(watchOS 26.6).
- 아내 Watch는 watchOS 10.6.2 → Watch 코드는 watchOS 10 API만 사용.
- 설치: Mac에서 `git pull` → `./tools/setup-mac.sh --skip-tests` (빌드만: `--build-only --skip-tests`, 오류: `grep -n "error:" build/setup.log`).
- API 키: Deepgram·DeepL 입력 완료. **Anthropic 키는 아직 없음**(AI 풀이·동의어/반의어 퀴즈는 비활성 상태로 동작).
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

## 마지막 커밋(69b743d)에서 고쳤지만 아직 확인 못 한 것
1. 범위 선택 중 위아래 스크롤 (UIKit 길게 누르기 인식기로 교체)
2. 0.3초 누른 뒤 끌어서 여러 단어 선택, 그동안 화면 고정
3. 단어 짧게 누르면 사전 바로 열림
4. 퀴즈 뜻 보기 = Oxford 영영 뜻, 보기마다 ‘힌트’ 버튼 → 해당 번호만 한국어 뜻

## 남은 작업 (다음 순서 후보)
- Watch에서 단어 눌러 뜻 보기 (PRD F3-2, F3-5)
- OpenAI 음성 인식 엔진 (Phase 1 마지막 항목)
- Phase 5: 무료 계정 만료 알림(24시간·2시간 전) + Mac 자동 재설치(launchd)
- Anthropic 키를 넣으면: AI 풀이, 동의어·반의어 퀴즈 재료 생성 확인
- 보류된 실기기 테스트: 30분 배터리 소모, 실제 대화 사용
