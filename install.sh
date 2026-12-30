#!/bin/bash
# planning-git 스킬 설치. 다시 실행하면 새 버전으로 바뀐다.
#   ./install.sh              스킬만
#   ./install.sh --auto-pull  스킬 + 매일 8시·로그인할 때 planning 자동 받기(Mac)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
AUTO=0
case "${1:-}" in
  "") ;;
  --auto-pull) AUTO=1 ;;
  *) echo "사용법: ./install.sh [--auto-pull]"; exit 1 ;;
esac

command -v python3 >/dev/null || { echo "python3 가 없습니다. 먼저 설치해 주세요."; exit 1; }
BACKUP="$HOME/.local/state/planning-git/backup/$(date +%Y%m%d-%H%M%S)"
keep() { if [ -e "$1" ]; then mkdir -p "$BACKUP"; cp -pR "$1" "$BACKUP/"; fi; }

DEST="$HOME/.claude/skills/planning-git"
keep "$DEST"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -R "$HERE/skill/." "$DEST/"
echo "스킬 설치 완료: $DEST"

if [ "$AUTO" = 1 ]; then
  [ "$(uname)" = Darwin ] || { echo "자동 받기는 Mac 에서만 됩니다. 스킬만 설치했습니다."; exit 0; }
  [ -d "$HOME/Project/planning/.git" ] || { echo "~/Project/planning 이 없어 자동 받기는 건너뜁니다."; exit 1; }
  LABEL=planning-daily-pull
  BIN="$HOME/.local/bin/planning-daily-pull.sh"
  PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
  keep "$BIN"
  keep "$PLIST"
  mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  cp "$HERE/auto-pull/planning-daily-pull.sh" "$BIN"
  chmod +x "$BIN"
  sed "s|__HOME__|$HOME|g" "$HERE/auto-pull/$LABEL.plist" > "$PLIST"
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  sleep 1
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  echo "자동 받기 등록 완료: 매일 8시, 로그인할 때"
fi
echo "Claude 를 새로 열고 \"뭐 바뀌었어?\" 라고 말해 보세요."
