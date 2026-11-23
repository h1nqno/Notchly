#!/bin/sh
# Notchly용 Claude Code Stop 훅.
# Claude Code가 응답을 마치면 프로젝트 이름과 마지막 응답 첫 줄을 알림 파일로 남긴다.
# Notchly가 이 폴더를 지켜보다가 노치에 "작업 완료" 알림을 띄운다.
input=$(cat)
JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=jq

dir="$HOME/Library/Application Support/Notchly/events"
mkdir -p "$dir" || exit 0

cwd=$(printf '%s' "$input" | "$JQ" -r '.cwd // ""' 2>/dev/null)
transcript=$(printf '%s' "$input" | "$JQ" -r '.transcript_path // ""' 2>/dev/null)

# 마지막 응답의 첫 줄(최근 300줄에서 찾는다).
summary=""
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
  summary=$(tail -n 300 "$transcript" | "$JQ" -rR '
    fromjson? | select(.type == "assistant") | .message.content[]?
    | select(.type == "text") | .text | split("\n") | map(select(test("\\S"))) | first // empty' 2>/dev/null \
    | tail -n 1 | cut -c1-200)
fi

ts=$(date +%s)
tmp="$dir/.claude-$ts-$$.tmp"
"$JQ" -nc --arg cwd "$cwd" --arg summary "$summary" --argjson time "$ts" \
  '{event: "stop", cwd: $cwd, summary: $summary, time: $time}' > "$tmp" \
  && mv -f "$tmp" "$dir/claude-$ts-$$.json"
exit 0
