#!/bin/zsh
# Claude Code 훅을 Notchly 스크립트로 연결한다.
# - 스크립트를 ~/.claude/notchly-hook.sh 로 복사
# - ~/.claude/settings.json 을 백업한 뒤 UserPromptSubmit·PermissionRequest·PostToolUse(Failure)·Notification·Stop·SessionEnd 에
#   항목 하나씩만 추가(이미 있으면 그대로, 다른 훅은 건드리지 않음)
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
  def add(name):
    .hooks[name] //= []
    | if any(.hooks[name][]?.hooks[]?; .command == $cmd) then .
      else .hooks[name] += [{hooks: [{type: "command", command: $cmd}]}] end;
  .hooks //= {}
  | add("UserPromptSubmit") | add("PermissionRequest") | add("PostToolUse") | add("PostToolUseFailure")
  | add("Notification") | add("Stop") | add("SessionEnd")
' "$SETTINGS" > "$tmp"
mv "$tmp" "$SETTINGS"
echo "연결 완료: $TARGET (백업: $SETTINGS.notchly-hook-backup)"
echo "이미 열려 있는 Claude Code 세션은 새로 시작해야 적용됩니다."
