#!/usr/bin/env bash
# 자동 재설치를 켠다: launchd에 등록해 Mac이 6시간마다 reinstall.sh 를 실행한다.
# 끄기: ./tools/auto-reinstall/uninstall-agent.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LABEL="com.listenclear.reinstall"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
mkdir -p "$HOME/Library/LaunchAgents" "$ROOT/build"
chmod +x "$ROOT/tools/auto-reinstall/"*.sh "$ROOT/tools/setup-mac.sh"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$ROOT/tools/auto-reinstall/reinstall.sh</string>
  </array>
  <key>StartInterval</key><integer>21600</integer>
  <key>RunAtLoad</key><true/>
  <key>WorkingDirectory</key><string>$ROOT</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StandardOutPath</key><string>$ROOT/build/auto-reinstall-launchd.log</string>
  <key>StandardErrorPath</key><string>$ROOT/build/auto-reinstall-launchd.log</string>
</dict>
</plist>
PLIST

launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

cat <<MSG

✓ 자동 재설치를 켰습니다.
  • Mac이 6시간마다 남은 기간을 확인하고, 만료 2일 전부터 iPhone·Watch 앱을 다시 설치합니다.
  • 지금 한 번 바로 확인합니다(남은 기간이 충분하면 아무것도 하지 않습니다).
  • 결과는 Mac 알림과 build/auto-reinstall.log 에 남습니다.

재설치가 성공하려면 그 시각에:
  • Mac이 켜져 있고(잠자기 중이면 깨어난 뒤 실행), 이 계정으로 로그인되어 있어야 합니다.
  • iPhone·Watch가 Mac과 같은 Wi-Fi에 있어야 합니다 (iPhone 잠금은 풀려 있는 편이 안전합니다).
  실패해도 6시간 뒤 다시 시도하므로, 만료 전 2일 동안 여러 번 기회가 있습니다.

끄기: ./tools/auto-reinstall/uninstall-agent.sh
MSG
