#!/bin/sh
# Notchly용 Claude Code 훅.
# 요청 시작(UserPromptSubmit), 권한 확인(PermissionRequest), 권한 뒤 도구 실행(PostToolUse),
# 알림(Notification), 응답 완료(Stop), 세션 종료(SessionEnd)를 알림 파일로 남긴다.
# 권한 결정에 끼어들지 않도록 아무것도 출력하지 않는다. Notchly가 이 폴더를 지켜보다가 노치에 작업 상태와 완료 알림을 띄운다.
input=$(cat)
# jq: macOS 기본(/usr/bin/jq, macOS 15 이상) → Homebrew → PATH 순으로 찾는다.
JQ=jq
for candidate in /usr/bin/jq /opt/homebrew/bin/jq /usr/local/bin/jq; do
  if [ -x "$candidate" ]; then JQ=$candidate; break; fi
done

dir="$HOME/Library/Application Support/Notchly/events"
mkdir -p "$dir" || exit 0

field() { printf '%s' "$input" | "$JQ" -r "$1 // \"\"" 2>/dev/null; }

hook=$(field '.hook_event_name')
cwd=$(field '.cwd')
session=$(field '.session_id')

# 권한 확인 창이 떠 있는 세션 표시(도구가 실행되면 "작업 중"으로 되돌리는 데 쓴다).
marker="$dir/.waiting-$(printf '%s' "$session" | tr -c 'A-Za-z0-9-' '_')"

case "$hook" in
  UserPromptSubmit) event="prompt"; rm -f "$marker" ;;
  Notification) event="notify" ;;
  PermissionRequest) event="permission"; : > "$marker" ;;
  PostToolUse|PostToolUseFailure)
    # 권한을 기다리던 세션만 알린다(모든 도구 호출마다 알리지 않도록).
    [ -f "$marker" ] || exit 0
    rm -f "$marker"
    event="resume" ;;
  Stop) event="stop"; rm -f "$marker" ;;
  SessionEnd) event="end"; rm -f "$marker" ;;
  *) exit 0 ;;
esac

summary=""
notice=""
if [ "$event" = "stop" ]; then
  # 응답의 첫 줄. 입력에 마지막 응답이 있으면 그걸 쓰고, 없으면 대화 기록 끝부분에서 찾는다.
  summary=$(printf '%s' "$input" | "$JQ" -r '.last_assistant_message // empty
    | if type == "string" then . else (.content // [] | map(select(.type == "text") | .text) | join("\n")) end
    | split("\n") | map(select(test("\\S"))) | first // empty' 2>/dev/null | cut -c1-200)
  transcript=$(field '.transcript_path')
  if [ -z "$summary" ] && [ -n "$transcript" ] && [ -f "$transcript" ]; then
    summary=$(tail -n 300 "$transcript" | "$JQ" -rR '
      fromjson? | select(.type == "assistant") | .message.content[]?
      | select(.type == "text") | .text | split("\n") | map(select(test("\\S"))) | first // empty' 2>/dev/null \
      | tail -n 1 | cut -c1-200)
  fi
elif [ "$event" = "notify" ]; then
  notice=$(field '.notification_type')
  summary=$(field '.message' | cut -c1-200)
elif [ "$event" = "permission" ]; then
  # 어떤 도구의 권한인지(예: "Bash: git push", "Write: notes.md")
  summary=$(printf '%s' "$input" | "$JQ" -r '
    (.tool_name // "도구") + (
      if .tool_input.command then ": " + (.tool_input.command | tostring | split("\n")[0])
      elif .tool_input.file_path then ": " + (.tool_input.file_path | tostring | split("/") | last)
      elif .tool_input.url then ": " + (.tool_input.url | tostring)
      else "" end
    )' 2>/dev/null | cut -c1-120)
fi

ts=$(date +%s)
tmp="$dir/.claude-$ts-$$.tmp"
"$JQ" -nc --arg event "$event" --arg cwd "$cwd" --arg session "$session" \
  --arg summary "$summary" --arg notice "$notice" --argjson time "$ts" \
  '{event: $event, cwd: $cwd, session: $session, summary: $summary, notice: $notice, time: $time}' > "$tmp" \
  && mv -f "$tmp" "$dir/claude-$ts-$$.json"
exit 0
