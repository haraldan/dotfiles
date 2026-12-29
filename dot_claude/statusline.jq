# Claude Code status line: model, effort, context, and 5h/7d usage bars.
# Run as `jq -jf ~/.claude/statusline.jq`: a single jq process does everything,
# so it stays cheap at refreshInterval on Windows, where every extra Git Bash
# subshell is a slow fork plus a Defender scan. Works the same on Linux.
# Width comes from $COLUMNS; the right side is shed when it would overflow
# (an overflowing line isn't shown at all).

def lav:   "\u001b[38;2;177;185;249m";
def peach: "\u001b[38;2;250;179;135m";
def rst:   "\u001b[0m";

# Token counts: 84000 -> "84k", 1000000 -> "1M".
def fmt:
  if . >= 1000000 then ((. / 100000 | floor) / 10 | tostring) + "M"
  elif . >= 1000 then ((. / 1000 | round) | tostring) + "k"
  else tostring end;

# A reset time (epoch seconds, or an ISO-8601 string with optional fraction
# and Z/offset) as epoch seconds; null if missing or unparseable.
def epoch:
  if type == "number" then floor
  elif type != "string" or . == "" then null
  elif test("^[0-9]+(\\.[0-9]+)?$") then tonumber | floor
  else (capture("^(?<t>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?(?<z>Z|(?<s>[+-])(?<h>[0-9]{2}):?(?<m>[0-9]{2}))?$")
        | (.t + "Z" | fromdateiso8601)
          - (if .s then (if .s == "+" then 1 else -1 end) * ((.h | tonumber) * 3600 + (.m | tonumber) * 60) else 0 end))
       // null
  end;

# Reset time as a local-time label ("19:20", "Fri 13:00"), else the window name.
def reset_label($fmt; $fallback):
  (epoch | if . == null then null else (try strflocaltime($fmt) catch null) end) // $fallback;

# 10-cell bar for an integer percentage.
def bar: (((. * 10 + 50) / 100) | floor) as $n
  | [range(10) | if . < $n then "█" else "░" end] | join("");

(.context_window // {}) as $c
| ($c.current_usage // null) as $u
| (if $u != null and ($c.context_window_size // 0) > 0 then
     (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0)
      + ($u.cache_read_input_tokens // 0) | fmt) + "/" + ($c.context_window_size | fmt)
   elif $c.used_percentage != null then ($c.used_percentage | round | tostring) + "%"
   else "" end) as $ctx
| ([(.model.display_name // .model.id // "?"), (.effort.level // ""), $ctx]
   | map(select(. != "")) | join(" · ")) as $left
| [ {win: "5h", fmt: "%H:%M",    col: peach, r: .rate_limits.five_hour},
    {win: "7d", fmt: "%a %H:%M", col: lav,   r: .rate_limits.seven_day} ]
| map(select(.r.used_percentage != null and .r.used_percentage != "")
      | (.r.used_percentage | tonumber | round | if . < 0 then 0 elif . > 100 then 100 else . end) as $p
      | .fmt as $f | .win as $w
      | (.r.resets_at | reset_label($f; $w)) as $l
      | ($p | bar) as $b
      | {plain: "\($p)% \($b) \($l)", colored: "\($p)% \(.col)\($b)\(rst) \($l)", short: "\($p)% \($l)"})
| (map(.plain) | join("  ")) as $right
| (map(.colored) | join("  ")) as $colored
| (map(.short) | join("  ")) as $short
| ($ENV.COLUMNS // "0" | if test("^[0-9]+$") then tonumber else 0 end) as $cols
| ($cols - 4) as $avail
| ($avail - ($left | length) - ($right | length)) as $pad
| lav + $left + rst
  + if $right == "" then ""
    elif $cols == 0 then " · " + $colored
    elif $pad >= 2 then (" " * $pad) + $colored
    elif ($left | length) + 3 + ($short | length) <= $avail then " · " + $short
    else "" end
