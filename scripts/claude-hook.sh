#!/bin/sh
# Notchly용 Claude Code 훅.
# 요청 시작(UserPromptSubmit), 알림(Notification: 권한 대기 등), 응답 완료(Stop), 세션 종료(SessionEnd)를
# 알림 파일로 남긴다. Notchly가 이 폴더를 지켜보다가 노치에 작업 상태와 완료 알림을 띄운다.
input=$(cat)
JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=jq

dir="$HOME/Library/Application Support/Notchly/events"
mkdir -p "$dir" || exit 0

field() { printf '%s' "$input" | "$JQ" -r "$1 // \"\"" 2>/dev/null; }

hook=$(field '.hook_event_name')
cwd=$(field '.cwd')
session=$(field '.session_id')

case "$hook" in
  UserPromptSubmit) event="prompt" ;;
  Notification) event="notify" ;;
  Stop) event="stop" ;;
  SessionEnd) event="end" ;;
  *) event="stop" ;;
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
fi

ts=$(date +%s)
tmp="$dir/.claude-$ts-$$.tmp"
"$JQ" -nc --arg event "$event" --arg cwd "$cwd" --arg session "$session" \
  --arg summary "$summary" --arg notice "$notice" --argjson time "$ts" \
  '{event: $event, cwd: $cwd, session: $session, summary: $summary, notice: $notice, time: $time}' > "$tmp" \
  && mv -f "$tmp" "$dir/claude-$ts-$$.json"
exit 0
