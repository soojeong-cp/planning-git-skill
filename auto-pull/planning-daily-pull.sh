#!/bin/zsh
# Daily fast-forward pull of ~/Project/planning. Changes nothing unless main is clean.
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export GIT_TERMINAL_PROMPT=0
REPO="$HOME/Project/planning"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $1"; }
stop() {
  log "$1"
  osascript -e "display notification \"$2\" with title \"planning 자동 업데이트\"" >/dev/null 2>&1
  exit "$3"
}

cd "$REPO" || stop "FAIL: repo not found" "저장소 폴더를 찾을 수 없습니다" 1
[ "$(git branch --show-current)" = "main" ] || stop "SKIP: not on main" "main 브랜치가 아니라서 건너뛰었습니다" 0
changes="$(git status --porcelain --untracked-files=all)" || stop "FAIL: git status" "git 상태 확인에 실패했습니다" 1
[ -z "$changes" ] || stop "SKIP: uncommitted changes" "커밋 안 된 변경이 있어 건너뛰었습니다" 0
unpushed="$(git rev-list origin/main..HEAD)" || stop "FAIL: git rev-list" "git 상태 확인에 실패했습니다" 1
[ -z "$unpushed" ] || stop "SKIP: unpushed commits" "push 안 된 커밋이 있어 건너뛰었습니다" 0

# Right after login the network may not be up yet: retry for about 2 minutes.
fetched=0
for try in 1 2 3 4 5 6 7 8; do
  git fetch -q origin main && { fetched=1; break; }
  sleep 15
done
[ "$fetched" = 1 ] || stop "FAIL: git fetch" "업데이트에 실패했습니다. 인터넷이나 GitHub 로그인을 확인하세요" 1

before="$(git rev-parse --short HEAD)"
count="$(git rev-list --count --no-merges HEAD..origin/main)"
git merge -q --ff-only origin/main || stop "FAIL: fast-forward" "업데이트에 실패했습니다. 로그를 확인하세요" 1
after="$(git rev-parse --short HEAD)"
[ "$before" != "$after" ] || { log "OK: already up to date ($after)"; exit 0; }
stop "OK: $before -> $after ($count commits)" "새로 올라온 기록 ${count}건을 받았습니다. Claude에게 '뭐 바뀌었어?'라고 물어보세요" 0
