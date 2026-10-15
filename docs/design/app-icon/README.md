# Handoff: ListenClear 앱 아이콘 (시안 B — 말풍선 속 파형과 글)

## Overview
영어 리스닝 학습 앱 ListenClear의 iPhone / Apple Watch 앱 아이콘. 흰 말풍선 안에서 연한 파형 막대(흐릿하게 들리는 소리)가 진한 파랑 텍스트 줄(또렷한 글)로 이어진다.

## About the Design Files
`source/`의 SVG는 디자인 원본(벡터)이며, `*.appiconset/`의 PNG는 그대로 Xcode에 넣을 수 있는 완성 에셋이다. HTML 미리보기 보드는 참고용일 뿐 앱에 포함하지 않는다.

## Fidelity
High-fidelity. 최종 색·형태·좌표 확정. 아래 수치 그대로 사용.

## 작업 (Claude Code)
1. `AppIcon.appiconset/` → iOS 타깃의 `Assets.xcassets/AppIcon.appiconset` 교체 (Xcode 14+ 단일 1024 사이즈 방식).
2. `WatchAppIcon.appiconset/` → watchOS 타깃의 `Assets.xcassets/AppIcon.appiconset` 교체.
3. 각 타깃 Build Settings의 `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` 확인.
4. PNG는 1024×1024, 알파 없음(불투명), 모서리 라운드 없음 — iOS/watchOS가 마스크 적용. 투명 픽셀이 생기도록 재가공하지 말 것.

## 디자인 사양 (좌표계 1024×1024)
### 배경 (공통)
- 꽉 찬 사각형, 수직 선형 그라데이션: 위 `#3468E6` → 아래 `#1C47BD` (대표색 #2457D6 중심)

### iPhone
- 말풍선 몸통: rect x180 y220 w664 h500, rx150, `#FFFFFF`
- 꼬리: 삼각형 (300,680) (250,830) (440,712), `#FFFFFF`, stroke 24 round join (모서리 부드럽게)
- 파형 막대 (`#A9BFF2`, 폭 48, 완전 라운드, 세로 중심 y470): x270 h120 / x338 h240 / x406 h150
- 텍스트 줄 (`#2457D6`, 높이 52, 완전 라운드, x494): y364 w270 / y444 w270 / y524 w170

### Apple Watch (원형 마스크 — 모든 요소가 중앙 지름 80% 원 안)
- 말풍선 몸통: rect x200 y250 w624 h460, rx150, `#FFFFFF`
- 꼬리: (310,670) (280,790) (440,700), stroke 24 round join
- 파형 막대 (`#A9BFF2`, 폭 64, 세로 중심 y480): x290 h150 / x380 h260
- 텍스트 줄 (`#2457D6`, 높이 72, x486): y410 w250 / y514 w170
- iPhone 대비 막대 3→2, 줄 3→2, 굵기 증가 (40px 표시 대응)

## Design Tokens
- Blue (대표): #2457D6
- Gradient: #3468E6 → #1C47BD
- White: #FFFFFF
- Light blue (파형): #A9BFF2

## Files
- `AppIcon.appiconset/icon-1024.png`, `Contents.json` — iOS
- `WatchAppIcon.appiconset/icon-1024.png`, `Contents.json` — watchOS
- `source/ListenClear-B-iphone.svg`, `source/ListenClear-B-watch.svg` — 벡터 원본
- `ListenClear Icons.dc.html` — 3개 시안 비교 보드 (참고용)
