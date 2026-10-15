# ListenClear (가칭)

일상에서 들은 영어를 Apple Watch 마이크로 받아 적어 Watch·iPhone 화면에 실시간 원문으로 보여주는 리스닝 학습 앱입니다.

- 기획: [docs/PRD.md](docs/PRD.md)
- 기술 설계: [docs/TRD.md](docs/TRD.md)
- 설치·검증 가이드 (Phase 0): [docs/SETUP.md](docs/SETUP.md)

## 구조

```
project.yml              XcodeGen 프로젝트 정의
Config/                  개인 서명 설정 (Local.xcconfig, Git 제외)
Packages/ListenCore/     iPhone·Watch 공용 순수 로직 + 단위 테스트
  Protocol/              오디오 청크 형식, Watch↔iPhone 메시지
  Transcript/            발화 단위 확정 규칙 (SegmentPolicy)
  Metrics/               지연·발화 통계, CSV
Shared/                  iPhone·Watch 공용 오디오 변환 (PCMChunker)
iOS/                     iPhone 앱 (인식 엔진, 오디오 중계, 화면)
Watch/                   Watch 앱 (watchOS 10+, 마이크 캡처, 화면)
docs/                    PRD, TRD, SETUP
```

## 진행 단계

- [x] PRD · TRD · 화면 설계
- [ ] **Phase 0 — 기술 검증** (Watch 마이크 → iPhone → 인식 → Watch 표시, 지연·발화 구분 계측) ← 현재
- [ ] Phase 1 — 세션 기록·구간 재생·OpenAI 엔진
- [ ] Phase 2 — Watch 완성
- [ ] Phase 3 — 사전·노트·퀴즈
- [ ] Phase 4 — 번역
- [ ] Phase 5 — 만료 알림·자동 재설치
