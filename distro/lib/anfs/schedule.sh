#!/usr/bin/env bash
# anfs: a schedule a tool's resource declares (cxm's context.schedule, rsm's reports: schedule),
# and whether it is due. anfsd only asks often (a package's meta.schedule runs `<tool> ... --due`);
# the tool decides what is due with these. Functions only, the bash floor.
#
#   none (or empty)        never: only by hand
#   every <n>m|h|d         once that long has passed since the last run
#   daily HH:MM            every day at that local time
#   weekly <day> HH:MM     mon .. sun, at that local time
#
#   anfs_schedule_valid <schedule>             0 when it is one of the above
#   anfs_schedule_due_at <schedule> <now> <last>   the latest time it fell due, into REPLY
#   anfs_schedule_due <schedule> <now> <last>      0 when it is due (<last>: 0 never ran)

ANFS_SCHEDULE_RE='^(none|every [0-9]+[mhd]|daily ([01][0-9]|2[0-3]):[0-5][0-9]|weekly (mon|tue|wed|thu|fri|sat|sun) ([01][0-9]|2[0-3]):[0-5][0-9])$'
ANFS_SCHEDULE_HELP="none, every <n>m|h|d, daily HH:MM or weekly <day> HH:MM"

anfs_schedule_valid() { [[ -z "$1" || "$1" =~ $ANFS_SCHEDULE_RE ]]; }

# The latest time <schedule> fell due at or before <now> into REPLY (epoch); for every <n>: <last> +
# n (0 when it never ran). 1 for none, or a schedule that is none of the above
anfs_schedule_due_at() {
  local s="$1" now="$2" last="${3:-0}" h m s0 mid wd want back n u
  case "$s" in
    none|"") return 1 ;;
    "every "*)
      [[ "${s#every }" =~ ^([0-9]+)([mhd])$ ]] || return 1
      n=$(( 10#${BASH_REMATCH[1]} ))
      case "${BASH_REMATCH[2]}" in m) u=60 ;; h) u=3600 ;; d) u=86400 ;; esac
      REPLY=$(( last > 0 ? last + n * u : 0 )); return 0 ;;
  esac
  local re='^(daily|weekly (mon|tue|wed|thu|fri|sat|sun)) ([0-2][0-9]):([0-5][0-9])$'
  [[ "$s" =~ $re ]] || return 1
  local kind="${BASH_REMATCH[1]}" day="${BASH_REMATCH[2]}"
  h=$(( 10#${BASH_REMATCH[3]} )) m=$(( 10#${BASH_REMATCH[4]} ))
  (( h < 24 )) || return 1
  local LC_ALL=C th tm ts
  printf -v th '%(%H)T' "$now"; printf -v tm '%(%M)T' "$now"; printf -v ts '%(%S)T' "$now"
  mid=$(( now - 10#$th * 3600 - 10#$tm * 60 - 10#$ts ))
  s0=$(( mid + h * 3600 + m * 60 ))
  if [[ "$kind" == daily ]]; then
    (( s0 <= now )) || s0=$(( s0 - 86400 ))
  else
    printf -v wd '%(%u)T' "$now"
    case "$day" in mon) want=1 ;; tue) want=2 ;; wed) want=3 ;; thu) want=4 ;; fri) want=5 ;; sat) want=6 ;; sun) want=7 ;; esac
    back=$(( (wd - want + 7) % 7 ))
    s0=$(( s0 - back * 86400 ))
    (( s0 <= now )) || s0=$(( s0 - 7 * 86400 ))
  fi
  REPLY="$s0"
}

# True when <schedule> is due at <now>, the last run at <last> (0: never): never run, or the latest
# time it fell due is after the last run (every: that long has passed since it)
anfs_schedule_due() {
  local s="$1" now="$2" last="${3:-0}"
  anfs_schedule_due_at "$s" "$now" "$last" || return 1
  (( last == 0 )) && return 0
  if [[ "$s" == "every "* ]]; then (( now >= REPLY )); else (( REPLY > last )); fi
}
