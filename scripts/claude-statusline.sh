#!/bin/sh
# Notchly용 Claude Code 상태 표시줄.
# Claude Code가 stdin으로 넘겨 주는 rate_limits(5시간·주간 사용률)를 Notchly가 읽는 파일에 저장하고,
# 터미널 상태 표시줄에는 모델과 사용률을 한 줄로 출력한다.
input=$(cat)
# jq: macOS 기본(/usr/bin/jq, macOS 15 이상) → Homebrew → PATH 순으로 찾는다.
JQ=jq
for candidate in /usr/bin/jq /opt/homebrew/bin/jq /usr/local/bin/jq; do
  if [ -x "$candidate" ]; then JQ=$candidate; break; fi
done

dir="$HOME/Library/Application Support/Notchly"
limits=$(printf '%s' "$input" | "$JQ" -c '.rate_limits // empty' 2>/dev/null)
if [ -n "$limits" ] && [ "$limits" != "{}" ]; then
  mkdir -p "$dir"
  printf '{"updated_at":%s,"rate_limits":%s}\n' "$(date +%s)" "$limits" > "$dir/claude-limits.json.tmp" \
    && mv -f "$dir/claude-limits.json.tmp" "$dir/claude-limits.json"
fi

printf '%s' "$input" | "$JQ" -r '
  [ (.model.display_name // empty),
    (if .rate_limits.five_hour then "5h \(.rate_limits.five_hour.used_percentage | floor)%" else empty end),
    (if .rate_limits.seven_day then "7d \(.rate_limits.seven_day.used_percentage | floor)%" else empty end)
  ] | join(" · ")' 2>/dev/null
