#!/usr/bin/env bash
# ListenClear — 무료 계정 자동 재설치 (PRD F9-4, TRD 2.3)
#
# launchd가 6시간마다 실행한다 (install-agent.sh 로 등록).
#   1. 실제로 설치한 앱의 서명 정보(build/installed-*.mobileprovision)에서 만료일을 읽는다.
#   2. 남은 기간이 2일보다 많으면 아무것도 하지 않는다.
#   3. 2일 이하이면 setup-mac.sh 로 다시 빌드·설치한다 (묻는 것 없이).
#      실패하면(기기 잠김·다른 Wi-Fi 등) 6시간 뒤 다시 시도한다 — 만료 전까지 여러 번 기회가 있다.
#   4. 유료 계정(유효기간 1년)으로 설치된 것이 확인되면 자동 재설치를 스스로 끈다.
# 결과는 build/auto-reinstall.log 와 Mac 알림으로 남긴다.
#
# 직접 실행해 볼 때:  ./tools/auto-reinstall/reinstall.sh          (필요할 때만 재설치)
#                     ./tools/auto-reinstall/reinstall.sh --force  (남은 기간과 관계없이 지금 재설치)

set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUILD_DIR="$ROOT/build"
LOG="$BUILD_DIR/auto-reinstall.log"
LOCK="$BUILD_DIR/.auto-reinstall.lock"
THRESHOLD_SEC=$((2 * 24 * 3600))
FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1
mkdir -p "$BUILD_DIR"

log()    { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }
notify() { /usr/bin/osascript -e "display notification \"$2\" with title \"ListenClear\" subtitle \"$1\"" >/dev/null 2>&1 || true; }

# 동시에 두 번 돌지 않게
if ! mkdir "$LOCK" 2>/dev/null; then
  # 3시간 넘게 남아 있는 잠금은 이전 실행이 비정상 종료한 것으로 본다
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +180 2>/dev/null)" ]; then rm -rf "$LOCK"; mkdir "$LOCK"; else log "이미 실행 중 — 건너뜀"; exit 0; fi
fi
trap 'rm -rf "$LOCK"' EXIT

# 서명 정보 → "만료(초) 생성(초)"
profile_dates() {
  local plist
  plist="$(/usr/bin/security cms -D -i "$1" 2>/dev/null)" || return 1
  local exp created
  exp="$(printf '%s' "$plist" | /usr/bin/plutil -extract ExpirationDate raw -o - - 2>/dev/null)" || return 1
  created="$(printf '%s' "$plist" | /usr/bin/plutil -extract CreationDate raw -o - - 2>/dev/null)" || return 1
  echo "$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s) $(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$created" +%s)"
}

# 설치 기록이 없으면(이 기능 이전에 설치) 마지막 빌드 결과물로 대신 판단한다
IPHONE_PROFILE="$BUILD_DIR/installed-iphone.mobileprovision"
[ -f "$IPHONE_PROFILE" ] || IPHONE_PROFILE="$BUILD_DIR/DerivedData/Build/Products/Debug-iphoneos/ListenClear.app/embedded.mobileprovision"
WATCH_PROFILE="$BUILD_DIR/installed-watch.mobileprovision"
[ -f "$WATCH_PROFILE" ] || WATCH_PROFILE="$BUILD_DIR/DerivedData/Build/Products/Debug-watchos/ListenClearWatch.app/embedded.mobileprovision"

NOW=$(date +%s)
MODE=""   # full | watch | (빈 값 = 할 일 없음)

if [ "$FORCE" = 1 ]; then
  MODE="full"; log "수동 강제 재설치"
elif ! DATES="$(profile_dates "$IPHONE_PROFILE")"; then
  MODE="full"; log "설치 기록을 읽지 못함 → 재설치"
else
  read -r EXP CREATED <<< "$DATES"
  if [ $((EXP - CREATED)) -gt $((8 * 24 * 3600)) ]; then
    log "유료 계정 설치 확인(유효기간 1년) → 자동 재설치를 끕니다"
    notify "자동 재설치 해제" "유료 계정으로 설치되어 더 이상 7일마다 재설치할 필요가 없습니다."
    "$ROOT/tools/auto-reinstall/uninstall-agent.sh" --quiet
    exit 0
  fi
  LEFT=$((EXP - NOW))
  if [ "$LEFT" -le "$THRESHOLD_SEC" ]; then
    MODE="full"; log "iPhone 앱 만료까지 $((LEFT / 3600))시간 → 재설치"
  elif WDATES="$(profile_dates "$WATCH_PROFILE")"; then
    read -r WEXP _ <<< "$WDATES"
    if [ $((WEXP - NOW)) -le "$THRESHOLD_SEC" ]; then
      MODE="watch"; log "Watch 앱 만료까지 $(((WEXP - NOW) / 3600))시간 → Watch만 재설치"
    fi
  fi
  [ -z "$MODE" ] && { log "만료까지 $((LEFT / 86400))일 $(((LEFT % 86400) / 3600))시간 남음 — 할 일 없음"; exit 0; }
fi

# --renew: 옛 서명 파일을 지워 새 7일 서명을 받는다 (그대로 두면 Xcode가 옛 서명을 다시 써 만료일이 늘지 않음)
ARGS=(--skip-tests --renew)
[ "$MODE" = "watch" ] && ARGS+=(--watch-only)
log "재설치 시작: setup-mac.sh ${ARGS[*]}"
if LC_NONINTERACTIVE=1 "$ROOT/tools/setup-mac.sh" "${ARGS[@]}" < /dev/null >> "$LOG" 2>&1; then
  if NEW="$(profile_dates "$BUILD_DIR/installed-iphone.mobileprovision")"; then
    read -r NEXP _ <<< "$NEW"
    UNTIL="$(date -r "$NEXP" '+%m월 %d일 %H:%M')"
  else
    UNTIL="7일 뒤"
  fi
  log "재설치 성공 — 새 만료: $UNTIL"
  notify "자동 재설치 완료" "iPhone·Watch 앱을 다시 설치했습니다. 다음 만료: $UNTIL"
else
  log "재설치 실패 — 6시간 뒤 다시 시도합니다 (로그: build/setup.log)"
  notify "자동 재설치 실패" "iPhone 잠금 해제, 같은 Wi-Fi 연결을 확인해 주세요. 6시간 뒤 다시 시도합니다."
  exit 1
fi
