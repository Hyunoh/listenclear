#!/usr/bin/env bash
# 자동 재설치를 끈다 (유료 계정으로 바뀌면 reinstall.sh 가 스스로 실행한다).
set -uo pipefail
LABEL="com.listenclear.reinstall"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
rm -f "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
[ "${1:-}" = "--quiet" ] || echo "✓ 자동 재설치를 껐습니다. 다시 켜려면: ./tools/auto-reinstall/install-agent.sh"
