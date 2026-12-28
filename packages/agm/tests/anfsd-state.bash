# anfsd's state as agm reads it (anfs-1e99h Q7): the copy agm's watch keeps of anfsd's keys
# ($ANFS_AGM_STATE_HOME/anfsd/<key>, the host's token out), made here from fixture directories shaped as
# anfsd leaves them, the way anfsd publishes them (runtime's internal/land, state.go): a test
# writes $ST/runs/<id>/ and $ST/approvals/<id>/ and calls published (the wrappers do) before agm
# reads. Never anfsd's own code: its rules are runtime's tests'; this is their fixture.
#
#   load anfsd-state        after setup's ST (anfsd's state directory, the fixtures' root)
#   published               the copy made again from $ST: run.<id>, approval.<id>, unhandled,
#                           anfsd (from $ST/anfsd.pid: a live pid); summary is the test's own
#                           (summary_is)
#   summary_is <json>       the summary key's copy

_copy_dir() { printf '%s\n' "$HOME/.local/state/anfs/tools/agm/anfsd"; }

summary_is() {
  local c; c=$(_copy_dir)
  mkdir -p "$c"
  printf '%s\n' "$1" > "$c/summary"
}

published() {
  local c d id f v vt pend sz cur
  c=$(_copy_dir)
  mkdir -p "$c"
  rm -f "$c"/run.* "$c"/approval.* "$c/unhandled" "$c/anfsd"
  for d in "${ST:?}"/runs/*/; do
    [[ -f "$d/run.json" ]] || continue
    d="${d%/}" id="${d##*/}"
    # the bytes of its spool not ingested: every file's size less its cursor
    pend=0
    if [[ -d "$d/events" ]]; then
      for f in "$d"/events/*/*.jsonl; do
        [[ -f "$f" ]] || continue
        sz=$(wc -c < "$f" | tr -d ' ')
        cur=$(K="${f#"$d/events/"}" yq -p json -oy -r '.[strenv(K)] // 0' "$d/cursors.json" 2>/dev/null || echo 0)
        pend=$(( pend + sz - cur ))
      done
    fi
    vt="[]"
    [[ ! -f "$d/verify.log" ]] || vt=$(V="$(tail -n 20 "$d/verify.log")" yq -n -o json -I0 'strenv(V) | split("\n")')
    v=$(D="$d" L="$([[ -f "$d/out.log" ]] && echo true || echo false)" P="$pend" VT="$vt" \
      TR="$(cat "$d/event.json" 2>/dev/null || echo null)" DI="$(cat "$d/dismissed.json" 2>/dev/null || echo null)" \
      yq -p json -o json -I0 '.dir = strenv(D) | .has_log = (strenv(L) == "true") | .pending = (strenv(P) | tonumber) |
        .trigger = (strenv(TR) | from_json) | .dismissed = (strenv(DI) | from_json) | .verify_tail = (strenv(VT) | from_json) |
        del(select(.trigger == null).trigger) | del(select(.dismissed == null).dismissed) |
        del(select((.verify_tail | length) == 0).verify_tail) |
        .argv = ((.argv // []) | map(select(length > 200) |= .[0:197] + "...")) | del(select((.argv | length) == 0).argv)' "$d/run.json")
    printf '%s\n' "$v" > "$c/run.$id"
  done
  for d in "$ST"/approvals/*/; do
    [[ -f "$d/approval.json" ]] || continue
    d="${d%/}" id="${d##*/}"
    vt="[]"
    [[ ! -f "$d/verify.log" ]] || vt=$(V="$(tail -n 20 "$d/verify.log")" yq -n -o json -I0 'strenv(V) | split("\n")')
    v=$(D="$d" VT="$vt" CO="$(cat "$d/commits.txt" 2>/dev/null)" DS="$(cat "$d/diffstat.txt" 2>/dev/null)" \
      HC="$([[ -f "$d/commits.txt" ]] && echo 1)" HD="$([[ -f "$d/diffstat.txt" ]] && echo 1)" \
      yq -p json -o json -I0 '.dir = strenv(D) | .verify_tail = (strenv(VT) | from_json) |
        del(select((.verify_tail | length) == 0).verify_tail) |
        (select(strenv(HC) == "1") | .commits) = strenv(CO) + "\n" | (select(strenv(HD) == "1") | .diffstat) = strenv(DS) + "\n"' "$d/approval.json")
    printf '%s\n' "$v" > "$c/approval.$id"
  done
  _published_unhandled > "$c/unhandled"
  if [[ -f "$ST/anfsd.pid" ]] && kill -0 "$(cat "$ST/anfsd.pid")" 2>/dev/null; then
    printf '{"pid":%s,"started":"%s","version":"dev","host":"testhost"}\n' "$(cat "$ST/anfsd.pid")" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$c/anfsd"
  fi
}

# unhandled's value as anfsd makes it (land.UnhandledRuns): per space, rule and event the newest
# record, when it is work for the person
_published_unhandled() {
  local id state reason rule sid ev held out k dis sep="" json=""
  local -A last=() row=()
  local -a keys=() files=()
  for f in "$ST"/runs/*/run.json; do [[ -f "$f" ]] && files+=("$f"); done
  if (( ${#files[@]} )); then
    while IFS=$'\t' read -r id state reason rule sid ev held out; do
      [[ -n "$id" && "$ev" != - ]] || continue
      k="$sid/$rule|$ev"
      [[ -n "${last[$k]:-}" ]] || keys+=("$k")
      last[$k]="$id" row[$k]="$id"$'\t'"$state"$'\t'"$reason"$'\t'"$held"$'\t'"$out"
    done < <(yq -p json -o tsv '[.id, .state, (.reason // ""), .route, (.space_id // ""), (.event // ""), (.held // ""),
      (.outcome // "")] | map(. // "" | tostring | sub("^$"; "-"))' "${files[@]}" | LC_ALL=C sort)
  fi
  for k in "${keys[@]}"; do
    IFS=$'\t' read -r id state reason held out <<< "${row[$k]}"
    case "$state/$reason" in
      rejected/stale|rejected/loop|rejected/queue|rejected/rate) ;;
      submitted/*) [[ "$held" != - ]] || continue ;;
      canceled/*) [[ -f "$ST/runs/$id/dismissed.json" ]] || continue ;;
      completed/*|failed/*) [[ "$out" == inbox ]] || continue ;;
      *) continue ;;
    esac
    dis=false
    [[ ! -f "$ST/runs/$id/dismissed.json" ]] || dis=true
    json+="$sep{\"id\":\"$id\",\"dismissed\":$dis}" sep=","
  done
  printf '{"runs":[%s]}\n' "$json"
}

# A fake bus for agm's requests (kv.sh's nats CLI, _ANFS_NATS_KV: never this machine's NATS): a
# key is a file, $KV/<bucket>/<key>; put, get --raw, del and ls answer from them, each call in
# $KV/calls. Usage: kv_fake (after HOME and T)
kv_fake() {
  local ns="$HOME/.local/state/anfs/tools/nats"
  KV="$T/kv"
  mkdir -p "$ns/users" "$KV"
  echo 1 > "$ns/port"
  for u in agm anfsd wsm ppm; do echo "pw-$u" > "$ns/users/$u"; done
  cat > "$T/nats" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$KV/calls"
while [[ "$1" == --* ]]; do shift; done
[[ "$1" == kv ]] || { echo "nats: error: not faked: $*" >&2; exit 1; }
case "$2" in
  put) mkdir -p "$KV/$3"; printf '%s\n' "$5" > "$KV/$3/$4"; echo "$5" ;;
  add) mkdir -p "$KV/$3" ;;
  get) [[ -f "$KV/$3/$4" ]] || { echo "nats: error: nats: key not found" >&2; exit 1; }; cat "$KV/$3/$4" ;;
  del) rm -f "$KV/$3/$4" ;;
  ls) [[ -d "$KV/$3" ]] || { echo "nats: error: nats: bucket not found" >&2; exit 1; }; ls "$KV/$3" ;;
  *) echo "nats: error: not faked: $*" >&2; exit 1 ;;
esac
SH
  chmod +x "$T/nats"
  export _ANFS_NATS_KV="$T/nats" KV ANFS_HOST=testhost
}
