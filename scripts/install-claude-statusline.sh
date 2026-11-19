#!/bin/zsh
# Claude Code 상태 표시줄을 Notchly 스크립트로 연결한다.
# - 스크립트를 ~/.claude/notchly-statusline.sh 로 복사
# - ~/.claude/settings.json 을 백업한 뒤 statusLine 항목만 추가(다른 설정은 그대로)
# - 이미 다른 상태 표시줄이 있으면 --force 없이는 바꾸지 않는다
set -euo pipefail
cd "$(dirname "$0")"

TARGET="$HOME/.claude/notchly-statusline.sh"
SETTINGS="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"
install -m 755 claude-statusline.sh "$TARGET"

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
current=$(jq -r '.statusLine.command // empty' "$SETTINGS")
if [ -n "$current" ] && [ "$current" != "$TARGET" ] && [ "${1:-}" != "--force" ]; then
  echo "이미 다른 상태 표시줄이 설정돼 있습니다: $current"
  echo "바꾸려면 --force 를 붙여 다시 실행하세요."
  exit 1
fi

cp "$SETTINGS" "$SETTINGS.notchly-backup"
tmp=$(mktemp)
jq --arg cmd "$TARGET" '.statusLine = {type: "command", command: $cmd}' "$SETTINGS" > "$tmp"
mv "$tmp" "$SETTINGS"
echo "연결 완료: $TARGET (백업: $SETTINGS.notchly-backup)"
