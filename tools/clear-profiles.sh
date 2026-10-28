#!/usr/bin/env bash
# ListenClear — 이 앱의 저장된 서명 파일만 옆으로 옮긴다 (무료 계정 7일 연장용).
#
# Xcode는 Mac에 저장된 서명 파일이 아직 유효하면 그대로 다시 써서, 다시 설치해도 만료일이 늘지 않는다.
# 터미널 빌드가 Apple 계정을 쓰지 못할 때(`No Accounts`)는 다음 순서로 연장한다.
#   1. ./tools/clear-profiles.sh
#   2. Xcode에서 ListenClear.xcodeproj → iPhone 선택 → Product > Build (새 7일 서명을 받음)
#   3. ./tools/setup-mac.sh --skip-tests
# 옮긴 파일은 build/profile-backup-manual/ 에 남는다 (다른 앱의 서명 파일은 건드리지 않음).

set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOCAL_XC="$ROOT/Config/Local.xcconfig"
BUNDLE_ID="$( [ -f "$LOCAL_XC" ] && sed -n 's/^LC_BUNDLE_ID *= *//p' "$LOCAL_XC" | head -1 )"
[ -n "$BUNDLE_ID" ] || { echo "Config/Local.xcconfig에서 번들 ID를 찾지 못했습니다. 먼저 ./tools/setup-mac.sh 를 한 번 실행해 주세요."; exit 1; }

BACKUP="$ROOT/build/profile-backup-manual/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
moved=0
for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
  [ -d "$dir" ] || continue
  for f in "$dir"/*.mobileprovision "$dir"/*.provisionprofile; do
    [ -f "$f" ] || continue
    appid="$(/usr/bin/security cms -D -i "$f" 2>/dev/null \
             | /usr/bin/plutil -extract Entitlements.application-identifier raw -o - - 2>/dev/null)" || continue
    # 형식: 팀ID.번들ID (iPhone 앱, Watch 앱 .watchkitapp, 위젯 .watchkitapp.widgets)
    case "$appid" in
      *".$BUNDLE_ID"|*".$BUNDLE_ID."*) mv "$f" "$BACKUP/" && moved=$((moved + 1)) ;;
    esac
  done
done

# 터미널 빌드 기록에 옛 서명 파일 이름이 남아 있으면 없어진 파일을 찾다가 실패하므로 함께 지운다
rm -rf "$ROOT/build/DerivedData"

echo "✓ ListenClear 서명 파일 ${moved}개를 옮겼습니다."
echo "  다음: Xcode에서 Product > Build (⌘B) → 터미널에서 ./tools/setup-mac.sh --skip-tests"
