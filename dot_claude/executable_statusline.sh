#!/usr/bin/env bash
# Claude Code status line: active model and reasoning effort.
# One jq call: this runs every second (refreshInterval) so resizes re-align.
# tr strips the CRs some Windows jq builds emit, which would skew the width math.
# ctx is preformatted as "used/max" tokens (e.g. 84k/200k), or "NN%" as a fallback.
{ read -r model; read -r effort; read -r pct; read -r week; read -r ctx; read -r pct_reset; read -r week_reset; } < <(jq -r '
  def fmt: if . >= 1000000 then ((. / 100000 | floor) / 10 | tostring) + "M"
           elif . >= 1000 then ((. / 1000 | round) | tostring) + "k"
           else tostring end;
  (.model.display_name // .model.id // "?"),
  (.effort.level // ""),
  (.rate_limits.five_hour.used_percentage // ""),
  (.rate_limits.seven_day.used_percentage // ""),
  (.context_window as $c
   | ($c.current_usage // null) as $u
   | if $u != null and ($c.context_window_size // 0) > 0 then
       (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0)
        + ($u.cache_read_input_tokens // 0) | fmt) + "/" + ($c.context_window_size | fmt)
     elif $c.used_percentage != null then ($c.used_percentage | round | tostring) + "%"
     else "" end),
  (.rate_limits.five_hour.resets_at // ""),
  (.rate_limits.seven_day.resets_at // "")' | tr -d '\r')
export LC_ALL=C.UTF-8

# Build a 10-cell bar into $BAR and a clamped integer into $PCT.
mkbar() {
  PCT=$(printf '%.0f' "$1")
  [ "$PCT" -lt 0 ] && PCT=0
  [ "$PCT" -gt 100 ] && PCT=100
  local filled=$(( (PCT * 10 + 50) / 100 )) i
  BAR=""
  for ((i = 0; i < 10; i++)); do
    if [ "$i" -lt "$filled" ]; then BAR+="█"; else BAR+="░"; fi
  done
}

# Reset time as a label: epoch seconds or an ISO string -> "19:20" (5h) / "Fri 13:00" (7d).
# Falls back to the window name if the reset time is missing or unparseable.
reset_label() {
  local ts=$1 fmt=$2 fallback=$3 out=""
  if [[ "$ts" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then ts="@${ts%.*}"; fi
  [ -n "$ts" ] && out=$(date -d "$ts" +"$fmt" 2>/dev/null)
  printf '%s' "${out:-$fallback}"
}

left="$model"
[ -n "$effort" ] && left+=" · $effort"
[ -n "$ctx" ] && left+=" · $ctx"

# Right side: 5h and 7d usage bars (absent for non-subscribers).
right=""      # plain text, for width math
colored=""    # with escape codes
short=""      # percentages only
lav=$'\e[38;2;177;185;249m'; peach=$'\e[38;2;250;179;135m'; rst=$'\e[0m'
for spec in "5h|%H:%M|$pct_reset|$pct|$peach" "7d|%a %H:%M|$week_reset|$week|$lav"; do
  IFS='|' read -r win fmt ts val col <<< "$spec"
  label=$(reset_label "$ts" "$fmt" "$win")
  [ -z "$val" ] && continue
  mkbar "$val"
  sep=""; [ -n "$right" ] && sep="  "
  right+="${sep}${PCT}% ${BAR} ${label}"
  colored+="${sep}${PCT}% ${col}${BAR}${rst} ${label}"
  short+="${sep}${PCT}% ${label}"
done

if [ -z "$right" ]; then
  printf '%s' "${lav}${left}${rst}"
  exit 0
fi

margin=4
cols=${COLUMNS:-0}
[[ "$cols" =~ ^[0-9]+$ ]] || cols=0
avail=$(( cols - margin ))
pad=$(( avail - ${#left} - ${#right} ))

# Right-align when it fits; otherwise shed the bars, then everything on the
# right, so the line never overflows (an overflowing line isn't shown at all).
if (( cols == 0 )); then
  printf '%s · %s' "${lav}${left}${rst}" "$colored"
elif (( pad >= 2 )); then
  printf '%s%*s%s' "${lav}${left}${rst}" "$pad" "" "$colored"
elif (( ${#left} + 3 + ${#short} <= avail )); then
  printf '%s · %s' "${lav}${left}${rst}" "$short"
else
  printf '%s' "${lav}${left}${rst}"
fi
