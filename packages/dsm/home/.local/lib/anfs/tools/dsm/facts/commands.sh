#!/usr/bin/env bash
# dsm's fact commands (beret, 1z8u88k7lm, Decided 29: rsm's facts, reconcile and activity moved):
# dsm fact list and dsm fact reconcile (rsm activity show is fact list with no entry). Sourced by dsm (_facts_lib) after
# facts/facts.sh and facts/window.sh. The bash floor.

# The facts of FA_ENTRY's window [FA_START, FA_END) into <file>, with the misses: the last
# report's window reconciled again, its findings that the last report did not list
_fa_gather() {
  local out="$1" prev pf ps pe pfrom missed
  _fa_facts "$FA_START" "$FA_END" "$FA_FROM" > "$out" || anfs_fail 1 "$FA_ENTRY: the facts could not be gathered"
  [[ -n "${FA_PREV:-}" ]] || return 0
  prev="$FA_PREV"
  ps=$(jq -r '.fm.window_from_at // ""' <<< "$prev") pe=$(jq -r '.fm.window_to_at // ""' <<< "$prev")
  [[ -n "$ps" && -n "$pe" ]] || return 0
  _fa_when "$ps" || return 0; ps="$REPLY"
  _fa_when "$pe" || return 0; pe="$REPLY"
  (( ps < pe )) || return 0
  pfrom=$(jq -c '.fm.window_from_commits // {}' <<< "$prev")
  pf=$(_fa_facts "$ps" "$pe" "$pfrom" 2>/dev/null) || return 0
  # the facts go to jq as files, never as arguments: a release's window is past ARG_MAX
  printf '%s' "$pf" > "$out.now" && printf '%s' "$prev" > "$out.was" || return 0
  missed=$(jq -cn --slurpfile now "$out.now" --slurpfile was "$out.was" '
    ($was[0].fm.findings // [] | map("\(.check):\(.subject)")) as $had |
    $now[0].reconcile.findings | map(.key) | map(select(. as $k | $had | index([$k]) | not))')
  rm -f -- "$out.now" "$out.was"
  jq -c --argjson m "$missed" '.reconcile.missed = $m | .reconcile.scores.misses = ($m | length)' "$out" > "$out.m" && mv -- "$out.m" "$out"
}



# The facts of FA_ENTRY's window into <file>: gathered (_fa_gather), then what a report of them
# needs: nothing (nothing done), id_pattern (the store's id grammar), release (--release's), and the draft (_fa_draft: report, heading,
# appendix)
_fa_all() {
  local out="$1" d
  _fa_gather "$out"
  d=$(_fa_draft "$out") || anfs_fail 1 "the report's draft could not be made"
  printf '%s' "$d" > "$out.d"
  local nothing=false
  ! _fa_nothing "$(cat "$out")" || nothing=true
  # the id grammar too (dsm's, anfs-89xei): the trace check reads an item's id by it
  jq -c --slurpfile d "$out.d" --argjson n "$nothing" --argjson r "${FA_RELEASE:-null}" --arg idp "^$FA_ID_PAT\$" \
    '. + {nothing:$n, id_pattern:$idp} + (if $r != null then {release:$r} else {} end) + $d[0]' "$out" > "$out.a" && mv -- "$out.a" "$out"
  rm -f -- "$out.d"
}

_fa_cmd_list() {

  _fa_settings
  _fa_store
  _fa_window
  local tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/dsm-facts.XXXXXX")
  _fa_all "$tmp"
  if anfs_json_on; then cat -- "$tmp"; echo; else jq -r "$_FA_JQ_FACTS_TEXT" "$tmp"; fi
  rm -f -- "$tmp"
}

# dsm fact reconcile: the window's reconcile alone (claims, findings, counts, scores) and its
# window; exit 1 on a finding --fail-on counts (blocking, the default; all; none)
_fa_cmd_reconcile() {

  local on="${CLI_OPT[fail-on]:-blocking}" tmp n
  [[ "$on" == blocking || "$on" == all || "$on" == none ]] || cli_usage_err "--fail-on: blocking, all or none"
  _fa_settings
  _fa_store
  _fa_window
  tmp=$(mktemp "${TMPDIR:-/tmp}/dsm-facts.XXXXXX")
  _fa_gather "$tmp"
  if anfs_json_on; then
    jq -c '{space, entry, window, reconcile}' "$tmp"
  else
    jq -r '.reconcile as $R | "Window: \(.window.start) → \(.window.end)",
      "Claims: \($R.counts.claims) (\($R.counts.backed) backed); commits \($R.counts.commits) (\($R.counts.trailered) with a trailer)",
      "Findings: \($R.findings | length)", ($R.findings[] | "  \(.severity) \(.check) \(.subject): \(.detail)")' "$tmp"
  fi
  case "$on" in
    blocking) n=$(jq '.reconcile.findings | map(select(.severity == "blocking")) | length' "$tmp") ;;
    all) n=$(jq '.reconcile.findings | length' "$tmp") ;;
    none) n=0 ;;
  esac
  rm -f -- "$tmp"
  (( n == 0 ))
}

# The facts as text, for a person (facts without --json)
# shellcheck disable=SC2016
_FA_JQ_FACTS_TEXT='
def p($k): "\n" + $k;
.reconcile as $R |
"Space: \(.space) (\(.entry // "no entry"): \(.definition // "-"), for the \(.audience))",
"Window: \(.window.start) → \(.window.end)",
(if (.sources | length) > 0 then "Repos: " + ([.sources[] | "\(.repo) \(if .status == "ok" then (.commits|tostring) + " commits" else .status end)"] | join(", ")) else empty end),
(if (.groups | length) > 0 then p("Commits by item:"), (.groups[] | "  \(.group // "none")\(if .inferred then " (inferred)" else "" end): \(.commits | join(" "))") else empty end),
(if (.versions | length) > 0 then p("Versions:"), (.versions[] | "  \(.repo)/\(.package) \(.from // "new") → \(.to) (\(.sha))") else empty end),
(if (.branches | length) > 0 then p("Branches not merged:"), (.branches[] | "  \(.repo) \(.branch): \(.ahead) ahead, last \(.last)") else empty end),
(if ($R.claims.done | length) > 0 then p("Done:"), ($R.claims.done[] | "  \(.id): \((.title // "")[0:60])\(if (.commits | length) > 0 then " (" + (.commits | join(", ")) + ")" else "" end)") else empty end),
(if ($R.claims.dropped | length) > 0 then p("Dropped:"), ($R.claims.dropped[] | "  \(.id): \((.title // "")[0:60])") else empty end),
(if ($R.claims.added | length) > 0 then p("Added:"), ($R.claims.added[] | "  \(.id) \(.kind // "?"): \((.title // "")[0:56])") else empty end),
(if (.docs.decisions // [] | length) > 0 then p("Decisions:"), (.docs.decisions[] | "  \(.file): \(.text[0:60])") else empty end),
(if (.waits | length) > 0 then p("Waiting on the owner:"), (.waits[] | "  \(.id) \((.entry // "")[0:40]): \(.text[0:60])") else empty end),
(if (.subspaces // [] | length) > 0 then p("Child spaces:"), (.subspaces[] | "  \(.space): \(.reports | map(.id) | join(", ") | if . == "" then "no report" else . end)") else empty end),
p("Findings: \($R.findings | length)"),
($R.findings[] | "  \(.severity) \(.check) \(.subject): \(.detail)"),
p("Scores: claim accuracy \($R.scores.claim_accuracy // "-"), coverage \($R.scores.coverage // "-"), docs accuracy \($R.scores.docs_accuracy // "-"), misses \($R.scores.misses)")
'
