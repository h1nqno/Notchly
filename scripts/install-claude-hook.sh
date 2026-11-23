#!/bin/zsh
# Claude Code 작업 완료(Stop) 훅을 Notchly 스크립트로 연결한다.
# - 스크립트를 ~/.claude/notchly-hook.sh 로 복사
# - ~/.claude/settings.json 을 백업한 뒤 hooks.Stop 에 항목 하나만 추가(이미 있으면 그대로)
set -euo pipefail
cd "$(dirname "$0")"

TARGET="$HOME/.claude/notchly-hook.sh"
SETTINGS="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"
install -m 755 claude-hook.sh "$TARGET"

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.notchly-hook-backup"
tmp=$(mktemp)
jq --arg cmd "$TARGET" '
  .hooks //= {}
  | .hooks.Stop //= []
  | if any(.hooks.Stop[]?.hooks[]?; .command == $cmd) then .
    else .hooks.Stop += [{hooks: [{type: "command", command: $cmd}]}] end
' "$SETTINGS" > "$tmp"
mv "$tmp" "$SETTINGS"
echo "연결 완료: $TARGET (백업: $SETTINGS.notchly-hook-backup)"
echo "이미 열려 있는 Claude Code 세션은 새로 시작해야 적용됩니다."
