#!/usr/bin/env bash
# ListenClear — Mac 자동 설치 스크립트
#
# 한 번의 실행으로 다음을 자동으로 진행합니다.
#   1. 개발 도구 확인 (Xcode, XcodeGen 자동 내려받기 — Homebrew 불필요)
#   2. 서명 설정 (팀 ID 자동 탐지, 번들 ID 생성) → Config/Local.xcconfig
#   3. Deepgram·DeepL·Anthropic API 키 설정 (Mac 키체인에 보관, 앱에 전달) → Config/Secrets.xcconfig
#   4. Xcode 프로젝트 생성, 공용 로직 단위 테스트
#   5. 연결된 iPhone·Apple Watch 탐지 → 빌드 → 설치 → iPhone 앱 실행
#
# 사용법:
#   ./tools/setup-mac.sh               # 전체 진행
#   ./tools/setup-mac.sh --skip-tests  # 단위 테스트 생략
#   ./tools/setup-mac.sh --reset-key   # Deepgram API 키 다시 입력
#   ./tools/setup-mac.sh --reset-deepl # DeepL(번역) API 키 다시 입력
#   ./tools/setup-mac.sh --reset-claude # Anthropic(AI 풀이) API 키 다시 입력
#   ./tools/setup-mac.sh --build-only  # 기기 설치 없이 빌드까지만
#   ./tools/setup-mac.sh --watch-only  # Apple Watch 앱만 다시 빌드·설치
#   ./tools/setup-mac.sh --renew       # 이 앱의 옛 서명 파일을 지우고 새 7일 서명으로 설치 (무료 계정 만료 연장)
#   ./tools/setup-mac.sh --all         # 연결된 iPhone·Watch 모두에 설치 (본인·아내 기기). 없으면 여러 대일 때 고르라고 묻는다
#
# 자동 재설치(tools/auto-reinstall)는 LC_NONINTERACTIVE=1 로 실행한다: 아무것도 묻지 않고,
# 끝난 뒤 iPhone에서 앱을 열지 않는다.
#
# 환경 변수로 자동 탐지 값을 덮어쓸 수 있습니다:
#   TEAM_ID=ABCDE12345  BUNDLE_ID=com.me.listenclear  IPHONE_ID=<udid>  WATCH_ID=<udid>

set -uo pipefail
NONINTERACTIVE="${LC_NONINTERACTIVE:-0}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
BUILD_DIR="$ROOT/build"
LOG="$BUILD_DIR/setup.log"
mkdir -p "$BUILD_DIR"
: > "$LOG"

SKIP_TESTS=0; RESET_KEY=0; RESET_DEEPL=0; RESET_CLAUDE=0; BUILD_ONLY=0; WATCH_ONLY=0; RENEW=0; ALL_DEVICES=0
for arg in "$@"; do
  case "$arg" in
    --skip-tests) SKIP_TESTS=1 ;;
    --reset-key)  RESET_KEY=1 ;;
    --reset-deepl) RESET_DEEPL=1 ;;
    --reset-claude) RESET_CLAUDE=1 ;;
    --build-only) BUILD_ONLY=1 ;;
    --watch-only) WATCH_ONLY=1; SKIP_TESTS=1 ;;
    --renew) RENEW=1 ;;
    --all) ALL_DEVICES=1 ;;
    *) echo "알 수 없는 옵션: $arg"; exit 2 ;;
  esac
done

KEYCHAIN_SERVICE="listenclear.deepgram"
DEEPL_KEYCHAIN_SERVICE="listenclear.deepl"
CLAUDE_KEYCHAIN_SERVICE="listenclear.anthropic"

step()  { printf "\n\033[1;34m▶ %s\033[0m\n" "$*"; }
ok()    { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn()  { printf "  \033[33m!\033[0m %s\n" "$*"; }
# 서명 오류는 사람이 Xcode에서 해야 하는 일이므로, 로그에서 찾아 한국어로 안내한다
explain_signing() {
  [ -s "$LOG" ] || return 0
  if grep -q "No Accounts" "$LOG"; then
    restore_profiles
    printf "\n\033[1;33m원인: 터미널 빌드(xcodebuild)가 Xcode의 Apple ID를 쓰지 못했습니다.\033[0m\n"
    echo "  서명 파일을 새로 받으려면 Apple ID가 필요합니다. Xcode 화면에는 로그인되어 있어도 터미널 빌드에서는"
    echo "  ‘계정 없음’으로 나오는 경우가 있습니다(Apple 쪽 문제로 보고됨)."
    echo "  해결 1 (확실한 방법): ./tools/clear-profiles.sh 실행 → Xcode에서 한 번 빌드해 새 서명을 받은 뒤"
    echo "        이 명령을 --renew 없이 다시 실행"
    echo "        open ListenClear.xcodeproj → 위쪽 기기 선택에서 iPhone 선택 → 메뉴 Product > Build (⌘B)"
    echo "  해결 2: Xcode > Settings… (⌘,) > Apple Accounts 에서 계정을 선택해 로그아웃했다가 다시 로그인"
  elif grep -qi "maximum App ID limit\|App ID limit" "$LOG"; then
    printf "\n\033[1;33m원인: 무료 계정의 App ID 등록 한도(7일에 10개)를 넘었습니다.\033[0m\n"
    echo "  가장 오래된 등록이 7일을 지나면 다시 만들 수 있습니다. 그때 같은 명령을 다시 실행해 주세요."
  fi
}

# --renew로 옮겨 둔 서명 파일을 되돌린다 (새 서명을 받지 못했을 때 다음 빌드가 옛 서명이라도 쓰도록)
restore_profiles() {
  local manifest="$BUILD_DIR/profile-backup/manifest" src backup restored=0
  [ -f "$manifest" ] || return 0
  while IFS=$'\t' read -r src backup; do
    if [ -f "$backup" ] && [ ! -e "$src" ]; then mv "$backup" "$src" && restored=$((restored + 1)); fi
  done < "$manifest"
  rm -f "$manifest"
  [ "$restored" -gt 0 ] && echo "  (옮겨 두었던 옛 서명 파일 ${restored}개를 되돌렸습니다)"
  return 0
}

fail()  {
  printf "\n\033[1;31m✗ %s\033[0m\n" "$*"
  explain_signing
  if [ -s "$LOG" ]; then
    # 빌드 로그는 여러 작업이 섞여 끝부분에 원인이 없을 때가 많으므로 오류 줄을 먼저 모아 보여 준다 (2026-10-28)
    local errors
    errors="$(grep -E "error:|\*\* BUILD FAILED|ERROR:|failed with" "$LOG" | grep -v "^\$ " | sort -u | head -n 20)"
    if [ -n "$errors" ]; then
      printf "\n--- 오류 줄 (%s) ---\n%s\n" "$LOG" "$errors"
    else
      printf "\n--- 로그 마지막 40줄 (%s) ---\n" "$LOG"
      tail -n 40 "$LOG"
    fi
    printf -- "---\n이 내용을 Claude에게 그대로 보내 주시면 수정하겠습니다.\n"
  fi
  exit 1
}
run() { echo "\$ $*" >> "$LOG"; "$@" >> "$LOG" 2>&1; }

# ────────────────────────────────────────────────
step "1/6 개발 도구 확인"
[ "$(uname)" = "Darwin" ] || fail "이 스크립트는 Mac에서만 실행할 수 있습니다."

if ! xcode-select -p >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  fail "Xcode가 설치되어 있지 않거나 선택되지 않았습니다. App Store에서 Xcode를 설치한 뒤 'sudo xcode-select -s /Applications/Xcode.app' 을 실행해 주세요."
fi
XCODE_VERSION="$(xcodebuild -version | head -1 | awk '{print $2}')"
XCODE_MAJOR="${XCODE_VERSION%%.*}"
[ "${XCODE_MAJOR:-0}" -ge 26 ] || fail "Xcode 26 이상이 필요합니다 (현재 $XCODE_VERSION)."
ok "Xcode $XCODE_VERSION"

if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  warn "Xcode 추가 구성요소 설치가 필요합니다. 관리자 암호를 물을 수 있습니다."
  sudo xcodebuild -runFirstLaunch >> "$LOG" 2>&1 || fail "Xcode 추가 구성요소 설치에 실패했습니다."
fi

# XcodeGen: 설치되어 있으면 그대로 쓰고, 없으면 공식 배포판(Intel·Apple Silicon 겸용)을
# build/tools 아래에 내려받는다. Homebrew는 필요하지 않다 (Intel Mac은 Homebrew 미지원).
XCODEGEN="$(command -v xcodegen || true)"
if [ -z "$XCODEGEN" ]; then
  XCODEGEN="$BUILD_DIR/tools/xcodegen/bin/xcodegen"
  if [ ! -x "$XCODEGEN" ]; then
    warn "XcodeGen 내려받는 중…"
    mkdir -p "$BUILD_DIR/tools"
    run curl -fsSL -o "$BUILD_DIR/tools/xcodegen.zip" \
      https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip \
      || fail "XcodeGen을 내려받지 못했습니다. 인터넷 연결을 확인해 주세요."
    run unzip -o -q "$BUILD_DIR/tools/xcodegen.zip" -d "$BUILD_DIR/tools" || fail "XcodeGen 압축 해제에 실패했습니다."
    chmod +x "$XCODEGEN"
  fi
fi
"$XCODEGEN" --version >/dev/null 2>&1 || fail "XcodeGen을 실행할 수 없습니다: $XCODEGEN"
ok "XcodeGen $("$XCODEGEN" --version 2>/dev/null | tail -1)"

# ────────────────────────────────────────────────
step "2/6 서명 설정"
LOCAL_XC="$ROOT/Config/Local.xcconfig"

detect_team_id() {
  # ① Xcode에 로그인한 계정의 팀 목록
  local id
  id="$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
        | grep -o 'teamID = [A-Z0-9]\{10\}' | head -1 | awk '{print $3}')"
  if [ -z "$id" ]; then
    id="$(defaults read com.apple.dt.Xcode IDEProvisioningTeams 2>/dev/null \
          | grep -o 'teamID = [A-Z0-9]\{10\}' | head -1 | awk '{print $3}')"
  fi
  # ② 키체인의 Apple Development 인증서 (OU = 팀 ID)
  if [ -z "$id" ]; then
    id="$(security find-certificate -c "Apple Development" -p 2>/dev/null \
          | openssl x509 -noout -subject 2>/dev/null \
          | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -1)"
  fi
  echo "$id"
}

existing_value() { [ -f "$LOCAL_XC" ] && sed -n "s/^$1 *= *//p" "$LOCAL_XC" | head -1; }

TEAM_ID="${TEAM_ID:-$(existing_value DEVELOPMENT_TEAM)}"
[ "$TEAM_ID" = "ABCDE12345" ] && TEAM_ID=""
[ -n "$TEAM_ID" ] || TEAM_ID="$(detect_team_id)"
if [ -z "$TEAM_ID" ]; then
  warn "Xcode에 로그인된 Apple ID를 찾지 못했습니다."
  echo "    Xcode를 열고 Xcode > Settings > Accounts 에서 + 를 눌러 Apple ID로 로그인해 주세요."
  [ "$NONINTERACTIVE" = 1 ] && fail "자동 재설치 중: Xcode에 로그인된 Apple ID가 없습니다. Xcode > Settings > Accounts 에서 로그인해 주세요."
  open -a Xcode 2>/dev/null || true
  read -r -p "    로그인을 마쳤으면 Enter 를 누르세요… " _
  TEAM_ID="$(detect_team_id)"
fi
if [ -z "$TEAM_ID" ]; then
  read -r -p "    팀 ID(10자리)를 직접 입력해 주세요: " TEAM_ID
fi
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || fail "팀 ID 형식이 올바르지 않습니다: '$TEAM_ID'"
ok "팀 ID $TEAM_ID"

BUNDLE_ID="${BUNDLE_ID:-$(existing_value LC_BUNDLE_ID)}"
[ "$BUNDLE_ID" = "com.yourname.listenclear" ] && BUNDLE_ID=""
if [ -z "$BUNDLE_ID" ]; then
  SAFE_USER="$(id -un | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')"
  BUNDLE_ID="com.${SAFE_USER:-user}.listenclear"
fi
ok "번들 ID $BUNDLE_ID"

cat > "$LOCAL_XC" <<EOF
#include? "Secrets.xcconfig"
// tools/setup-mac.sh 가 생성한 파일입니다 (Git에 올라가지 않음)
DEVELOPMENT_TEAM = $TEAM_ID
LC_BUNDLE_ID = $BUNDLE_ID
EOF

# ────────────────────────────────────────────────
step "3/6 API 키 (Deepgram 음성 인식 · DeepL 번역 · Anthropic AI 풀이)"

# Mac 키체인에서 키를 읽고, 없으면 입력받아 저장한다.
#   ask_key <키체인 이름> <표시 이름> <다시 입력 여부> <발급 주소> <없을 때 안내>
ask_key() {
  local service="$1" label="$2" reset="$3" url="$4" fallback="$5" value
  # 키 없이 진행하기로 한 적이 있으면(Enter) 다시 묻지 않는다. --reset-… 으로 다시 물을 수 있다.
  local skip_marker="$BUILD_DIR/.no-key-$service"
  if [ "$reset" = 1 ]; then
    security delete-generic-password -s "$service" >/dev/null 2>&1
    rm -f "$skip_marker"
  fi
  value="$(security find-generic-password -s "$service" -w 2>/dev/null || true)"
  if [ -z "$value" ] && [ "$NONINTERACTIVE" != 1 ] && [ ! -f "$skip_marker" ]; then
    echo "    $label API 키를 붙여 넣어 주세요 (입력 내용은 화면에 보이지 않습니다)." >&2
    echo "    키가 없으면 그냥 Enter → $fallback (발급: $url)" >&2
    read -r -s -p "    키: " value; echo >&2
    value="$(printf '%s' "$value" | tr -d '[:space:]')"
    if [ -n "$value" ]; then
      security add-generic-password -U -a "$(id -un)" -s "$service" -w "$value" \
        || warn "Mac 키체인 저장에 실패했습니다 (다음 실행 때 다시 묻습니다)." >&2
    else
      : > "$skip_marker"
    fi
  fi
  printf '%s' "$value"
}

DEEPGRAM_KEY="$(ask_key "$KEYCHAIN_SERVICE" "Deepgram" "$RESET_KEY" "https://console.deepgram.com" "Apple 온디바이스 엔진만 사용합니다.")"
CLAUDE_KEY="$(ask_key "$CLAUDE_KEYCHAIN_SERVICE" "Anthropic(AI 풀이)" "$RESET_CLAUDE" "https://console.anthropic.com/settings/keys" "사전 결과만 사용합니다. iPhone 설정 > AI 풀이에서 직접 입력할 수도 있습니다.")"
DEEPL_KEY="$(ask_key "$DEEPL_KEYCHAIN_SERVICE" "DeepL(번역)" "$RESET_DEEPL" "https://www.deepl.com/your-account/keys" "번역 없이 진행합니다. iPhone 설정 > 번역에서 직접 입력할 수도 있습니다.")"

SECRETS="$ROOT/Config/Secrets.xcconfig"
printf '// 자동 생성 — Git에 올라가지 않음\n' > "$SECRETS"
if [ -n "$DEEPGRAM_KEY" ]; then
  [[ "$DEEPGRAM_KEY" =~ ^[A-Za-z0-9_-]+$ ]] || fail "Deepgram 키에 허용되지 않는 문자가 있습니다. --reset-key 로 다시 입력해 주세요."
  printf 'DEEPGRAM_API_KEY = %s\n' "$DEEPGRAM_KEY" >> "$SECRETS"
  ok "Deepgram 키 확인 (••••${DEEPGRAM_KEY: -4})"
else
  warn "Deepgram 키 없이 진행합니다. 나중에 --reset-key 로 추가할 수 있습니다."
fi
if [ -n "$DEEPL_KEY" ]; then
  [[ "$DEEPL_KEY" =~ ^[A-Za-z0-9:_-]+$ ]] || fail "DeepL 키에 허용되지 않는 문자가 있습니다. --reset-deepl 로 다시 입력해 주세요."
  printf 'DEEPL_API_KEY = %s\n' "$DEEPL_KEY" >> "$SECRETS"
  ok "DeepL 키 확인 (••••${DEEPL_KEY: -4})"
else
  warn "DeepL 키 없이 진행합니다. 나중에 --reset-deepl 로 추가할 수 있습니다."
fi
if [ -n "$CLAUDE_KEY" ]; then
  [[ "$CLAUDE_KEY" =~ ^[A-Za-z0-9_-]+$ ]] || fail "Anthropic 키에 허용되지 않는 문자가 있습니다. --reset-claude 로 다시 입력해 주세요."
  printf 'ANTHROPIC_API_KEY = %s\n' "$CLAUDE_KEY" >> "$SECRETS"
  ok "Anthropic 키 확인 (••••${CLAUDE_KEY: -4})"
else
  warn "Anthropic 키 없이 진행합니다. 나중에 --reset-claude 로 추가할 수 있습니다."
fi
ok "앱 첫 실행 때 키가 iPhone 키체인에 자동 저장됩니다."

# ────────────────────────────────────────────────
step "4/6 프로젝트 생성·단위 테스트"
run "$XCODEGEN" generate || fail "Xcode 프로젝트 생성에 실패했습니다."
ok "ListenClear.xcodeproj 생성"
if [ "$SKIP_TESTS" = 0 ]; then
  (cd Packages/ListenCore && echo "\$ swift test" >> "$LOG" && swift test >> "$LOG" 2>&1) \
    || fail "공용 로직 단위 테스트가 실패했습니다."
  ok "단위 테스트 통과"
else
  warn "단위 테스트 생략"
fi

# ────────────────────────────────────────────────
step "5/6 기기 확인"
DEVICES_JSON="$BUILD_DIR/devices.json"
IPHONE_ID="${IPHONE_ID:-}"; WATCH_ID="${WATCH_ID:-}"
# 설치할 기기 목록 ("udid 이름"). 본인·아내 기기처럼 여러 대면 고르거나 모두 설치한다 (2026-10-28).
IPHONES=(); WATCHES=()
[ -n "$IPHONE_ID" ] && IPHONES=("$IPHONE_ID iPhone")
[ -n "$WATCH_ID" ] && WATCHES=("$WATCH_ID Apple_Watch")

# 같은 종류 기기가 여러 대일 때 고르기. 결과는 CHOSEN 배열에 담는다.
# 인자: 종류 이름, 설치 안 함 허용 여부(0/1), 기기 목록…
choose_devices() {
  local kind="$1" allow_none="$2"; shift 2
  local list=("$@") n=$# i answer
  CHOSEN=("${list[@]}")
  [ "$n" -le 1 ] && return 0
  # 자동 재설치·--all 은 묻지 않고 모두 설치한다
  { [ "$NONINTERACTIVE" = 1 ] || [ "$ALL_DEVICES" = 1 ]; } && return 0
  echo "    ${kind}이(가) ${n}대 연결되어 있습니다. 설치할 기기를 고르세요:"
  for i in $(seq 1 "$n"); do
    printf "      %d) %s\n" "$i" "$(echo "${list[$((i - 1))]}" | cut -d' ' -f2 | tr '_' ' ')"
  done
  echo "      a) 모두"
  [ "$allow_none" = 1 ] && echo "      0) 설치 안 함"
  read -r -p "    번호 입력 [a]: " answer
  case "${answer:-a}" in
    a|A) ;;
    0) [ "$allow_none" = 1 ] && CHOSEN=() ;;
    *)
      if [[ "$answer" =~ ^[0-9]+$ ]] && [ "$answer" -ge 1 ] && [ "$answer" -le "$n" ]; then
        CHOSEN=("${list[$((answer - 1))]}")
      else
        warn "잘못된 입력이라 모두 설치합니다."
      fi ;;
  esac
}

if [ "$BUILD_ONLY" = 0 ] && [ -z "$IPHONE_ID$WATCH_ID" ]; then
  run xcrun devicectl list devices --json-output "$DEVICES_JSON" || warn "기기 목록을 가져오지 못했습니다."
  if [ -f "$DEVICES_JSON" ]; then
    FOUND_I=(); FOUND_W=()
    while read -r platform udid name _state; do
      [ -n "$udid" ] || continue
      case "$platform" in
        iOS) FOUND_I+=("$udid $name") ;;
        watchOS) FOUND_W+=("$udid $name") ;;
      esac
    done < <(/usr/bin/python3 "$ROOT/tools/pick_devices.py" "$DEVICES_JSON" --list 2>>"$LOG" || true)
    if [ "${#FOUND_I[@]}" -gt 0 ]; then choose_devices "iPhone" 0 "${FOUND_I[@]}"; IPHONES=(${CHOSEN[@]+"${CHOSEN[@]}"}); fi
    if [ "${#FOUND_W[@]}" -gt 0 ]; then choose_devices "Apple Watch" 1 "${FOUND_W[@]}"; WATCHES=(${CHOSEN[@]+"${CHOSEN[@]}"}); fi
  fi
fi
# 첫 기기는 예전 변수 이름으로도 쓴다 (앱 실행 등)
[ "${#IPHONES[@]}" -gt 0 ] && IPHONE_ID="$(echo "${IPHONES[0]}" | cut -d' ' -f1)"
[ "${#WATCHES[@]}" -gt 0 ] && WATCH_ID="$(echo "${WATCHES[0]}" | cut -d' ' -f1)"
if [ "$BUILD_ONLY" = 0 ]; then
  if [ -z "$IPHONE_ID" ] && [ "$WATCH_ONLY" = 0 ]; then
    fail "iPhone을 찾지 못했습니다. USB로 연결하고 iPhone에서 '이 컴퓨터를 신뢰'를 누른 뒤, 설정 > 개인정보 보호 및 보안 > 개발자 모드를 켜고 다시 실행해 주세요."
  fi
  for entry in ${IPHONES[@]+"${IPHONES[@]}"}; do
    ok "iPhone: $(echo "$entry" | cut -d' ' -f2 | tr '_' ' ') ($(echo "$entry" | cut -d' ' -f1))"
  done
  if [ "${#WATCHES[@]}" -gt 0 ]; then
    for entry in "${WATCHES[@]}"; do
      ok "Apple Watch: $(echo "$entry" | cut -d' ' -f2 | tr '_' ' ') ($(echo "$entry" | cut -d' ' -f1))"
    done
  else
    warn "Apple Watch를 찾지 못했습니다. iPhone 앱만 설치합니다 (Watch에서 개발자 모드를 켠 뒤 다시 실행하면 함께 설치됩니다)."
  fi
fi

# 서명 파일의 만료 시각(초). 읽지 못하면 실패.
profile_expiry() {
  local exp
  exp="$(/usr/bin/security cms -D -i "$1" 2>/dev/null | /usr/bin/plutil -extract ExpirationDate raw -o - - 2>/dev/null)" || return 1
  date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s
}

# 무료 계정 만료 연장: Xcode는 Mac에 저장된 서명 파일이 아직 유효하면 그대로 다시 쓰므로
# 다시 설치해도 만료일이 늘지 않는다(2026-10-22 확인). 이 앱의 서명 파일만 지워 새 7일 서명을 받게 한다.
renew_profiles() {
  local removed=0 dir f appid backup_dir="$BUILD_DIR/profile-backup"
  # 지우지 않고 build/profile-backup 으로 옮긴다. 새 서명을 받지 못하면 restore_profiles 가 되돌린다.
  rm -rf "$backup_dir"; mkdir -p "$backup_dir"
  for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
    [ -d "$dir" ] || continue
    for f in "$dir"/*.mobileprovision "$dir"/*.provisionprofile; do
      [ -f "$f" ] || continue
      appid="$(/usr/bin/security cms -D -i "$f" 2>/dev/null \
               | /usr/bin/plutil -extract Entitlements.application-identifier raw -o - - 2>/dev/null)" || continue
      # 형식: 팀ID.번들ID (iPhone 앱, Watch 앱 .watchkitapp, 위젯 .watchkitapp.widgets)
      case "$appid" in
        *".$BUNDLE_ID"|*".$BUNDLE_ID."*)
          if mv "$f" "$backup_dir/$removed-$(basename "$f")"; then
            printf '%s\t%s\n' "$f" "$backup_dir/$removed-$(basename "$f")" >> "$backup_dir/manifest"
            removed=$((removed + 1))
          fi ;;
      esac
    done
  done
  echo "$removed"
}

OLD_EXPIRY="$(profile_expiry "$BUILD_DIR/installed-iphone.mobileprovision" 2>/dev/null || echo 0)"

# ────────────────────────────────────────────────
step "6/6 빌드·설치"
# 빌드 설정 기록(어떤 서명 파일을 쓸지 포함)을 지운다. 서명 파일을 옮긴 뒤 이 기록이 남아 있으면
# 없어진 옛 서명 파일을 찾다가 "unable to read input file …mobileprovision"으로 실패한다 (2026-10-28 실측).
clear_build_description() { rm -rf "$BUILD_DIR/DerivedData/Build/Intermediates.noindex/XCBuildData"; }
missing_profile_error() { grep -q "unable to read input file .*mobileprovision" "$LOG"; }

if [ "$RENEW" = 1 ]; then
  ok "옛 서명 파일 $(renew_profiles)개를 옮겨 두었습니다 (새 7일 서명을 받습니다)"
  clear_build_description
fi
XB=(xcodebuild -project ListenClear.xcodeproj -configuration Debug -derivedDataPath "$BUILD_DIR/DerivedData"
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration)

if [ "$BUILD_ONLY" = 1 ]; then
  run "${XB[@]}" -scheme ListenClear -destination 'generic/platform=iOS' build \
    || fail "빌드에 실패했습니다."
  rm -rf "$BUILD_DIR/profile-backup"
  ok "빌드 완료 (설치 생략)"
  exit 0
fi

# 로그에서 이번 단계의 오류 줄만 골라 보여 준다
show_errors_since() {
  tail -n +"$1" "$LOG" | grep -E "error:|warning: .*(provisioning|signing|Signing)|Developer Mode|not (connected|available|paired)|Unable to|failed" \
    | grep -v "^\$ " | sort -u | head -n 15 | sed 's/^/      /'
}

# 기기마다 그 기기를 대상으로 빌드한다. 처음 보는 기기(아내 iPhone 등)는 이때 무료 계정에 등록되고
# 서명 파일에 추가된다. 두 번째 기기부터는 바뀐 것만 다시 빌드하므로 빠르다.
build_iphone() {
  run "${XB[@]}" -scheme ListenClear -destination "platform=iOS,id=$1" build
}

if [ "$WATCH_ONLY" = 0 ]; then
IPHONE_OK=0
for entry in "${IPHONES[@]}"; do
  DEV_ID="$(echo "$entry" | cut -d' ' -f1)"; DEV_NAME="$(echo "$entry" | cut -d' ' -f2 | tr '_' ' ')"
  echo "    iPhone용 빌드 중: $DEV_NAME (처음에는 몇 분 걸립니다)"
  DEV_LOG_START=$(( $(wc -l < "$LOG") + 1 ))
  if ! build_iphone "$DEV_ID"; then
    if missing_profile_error; then
      # 옮겨진 옛 서명 파일을 찾다가 실패했으면 빌드 기록을 비우고 한 번 더 시도한다
      warn "없어진 옛 서명 파일을 찾다가 실패했습니다. 빌드 기록을 비우고 다시 빌드합니다…"
      rm -rf "$BUILD_DIR/DerivedData"
      : > "$LOG"; DEV_LOG_START=1
      build_iphone "$DEV_ID"
    else
      false
    fi
  fi || {
    # 한 대만 설치하는 경우(평소)에는 지금처럼 멈추고 원인을 보여 준다
    [ "${#IPHONES[@]}" -le 1 ] && fail "iPhone 앱 빌드에 실패했습니다."
    warn "$DEV_NAME 빌드에 실패했습니다. 원인으로 보이는 줄:"
    show_errors_since "$DEV_LOG_START"
    explain_signing
    continue
  }
  APP="$BUILD_DIR/DerivedData/Build/Products/Debug-iphoneos/ListenClear.app"
  [ -d "$APP" ] || fail "빌드 결과물을 찾지 못했습니다: $APP"
  rm -rf "$BUILD_DIR/profile-backup"   # 새 서명을 받았으므로 옮겨 둔 옛 서명은 필요 없다
  if run xcrun devicectl device install app --device "$DEV_ID" "$APP"; then
    ok "iPhone에 설치: $DEV_NAME"
    IPHONE_OK=$((IPHONE_OK + 1))
    # 자동 재설치가 만료일을 판단할 수 있도록 실제로 설치한 앱의 서명 정보를 남긴다.
    # 여러 대일 때는 새 기기 등록으로 서명이 바뀔 수 있으므로 가장 빨리 만료되는 것을 남긴다.
    THIS_EXPIRY="$(profile_expiry "$APP/embedded.mobileprovision" 2>/dev/null || echo 0)"
    if [ "$IPHONE_OK" = 1 ] || [ "$THIS_EXPIRY" -lt "${RECORDED_EXPIRY:-0}" ]; then
      cp "$APP/embedded.mobileprovision" "$BUILD_DIR/installed-iphone.mobileprovision" 2>/dev/null || true
      RECORDED_EXPIRY="$THIS_EXPIRY"
    fi
  else
    [ "${#IPHONES[@]}" -le 1 ] && fail "iPhone 설치에 실패했습니다. iPhone 잠금을 풀고 다시 실행해 주세요."
    warn "$DEV_NAME 설치에 실패했습니다. 그 iPhone 잠금을 풀고 다시 실행해 주세요."
  fi
done
[ "$IPHONE_OK" -gt 0 ] || fail "어느 iPhone에도 설치하지 못했습니다."
if NEW_EXPIRY="$(profile_expiry "$BUILD_DIR/installed-iphone.mobileprovision")"; then
  ok "다음 만료: $(date -r "$NEW_EXPIRY" '+%m월 %d일 %H:%M')"
  if [ "$RENEW" = 1 ] && [ "$NEW_EXPIRY" -le "$OLD_EXPIRY" ]; then
    warn "만료일이 늘지 않았습니다. Xcode > Settings > Accounts 에서 Apple ID 로그인 상태를 확인해 주세요."
  fi
fi
fi

if [ "$WATCH_ONLY" = 1 ] && [ -z "$WATCH_ID" ]; then
  fail "Apple Watch를 찾지 못했습니다. Watch를 손목에 차고 잠금을 푼 뒤, Watch의 설정 > 개인정보 보호 및 보안 > 개발자 모드를 켜고 다시 실행해 주세요."
fi

for entry in ${WATCHES[@]+"${WATCHES[@]}"}; do
  WATCH_ID="$(echo "$entry" | cut -d' ' -f1)"; DEV_NAME="$(echo "$entry" | cut -d' ' -f2 | tr '_' ' ')"
  echo "    Watch용 빌드 중: $DEV_NAME"
  WATCH_LOG_START=$(( $(wc -l < "$LOG") + 1 ))
  if run "${XB[@]}" -scheme ListenClearWatch -destination "platform=watchOS,id=$WATCH_ID" build; then
    WATCH_APP="$BUILD_DIR/DerivedData/Build/Products/Debug-watchos/ListenClearWatch.app"
    if run xcrun devicectl device install app --device "$WATCH_ID" "$WATCH_APP"; then
      ok "Apple Watch에 설치: $DEV_NAME"
      cp "$WATCH_APP/embedded.mobileprovision" "$BUILD_DIR/installed-watch.mobileprovision" 2>/dev/null || true
    else
      warn "$DEV_NAME 설치에 실패했습니다. 원인으로 보이는 줄:"
      show_errors_since "$WATCH_LOG_START"
      echo "      Watch를 손목에 차고 잠금을 푼 뒤 ./tools/setup-mac.sh --watch-only 로 다시 시도해 주세요."
    fi
  else
    warn "$DEV_NAME 앱 빌드에 실패했습니다. 원인으로 보이는 줄:"
    show_errors_since "$WATCH_LOG_START"
    echo "      위 내용을 Claude에게 보내 주세요. (전체 로그: $LOG)"
  fi
done

if [ "$WATCH_ONLY" = 1 ] || [ "$NONINTERACTIVE" = 1 ]; then
  ok "설치 완료"
  exit 0
fi

if run xcrun devicectl device process launch --device "$IPHONE_ID" "$BUNDLE_ID"; then
  ok "iPhone에서 앱 실행"
else
  warn "앱을 자동으로 실행하지 못했습니다. 아래 '처음 한 번만' 항목을 확인해 주세요."
fi

cat <<EOF

────────────────────────────────────────
설치가 끝났습니다.

처음 한 번만 iPhone에서 해 주세요:
  • 앱이 열리지 않으면: 설정 > 일반 > VPN 및 기기 관리 > 내 Apple ID > 신뢰
  • 마이크·음성 인식 권한 요청이 나오면 '허용'

무료 계정은 7일 후 앱이 만료됩니다. 그때 ./tools/setup-mac.sh --skip-tests --renew 로 다시 설치하면 데이터를 유지한 채 7일이 늘어납니다.
(앱을 iPhone에서 지우지 마세요. 만료되어 열리지 않아도 위에 다시 설치하면 기록·노트가 그대로 남습니다.)
자동으로 하려면 한 번만: ./tools/auto-reinstall/install-agent.sh  (Mac이 6시간마다 확인해 만료 2일 전부터 재설치)
로그: $LOG
────────────────────────────────────────
EOF
