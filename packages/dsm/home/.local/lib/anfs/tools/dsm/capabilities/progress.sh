#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's progress capability (beret, 1z8u88k7lm; caddy Q12): what git says of a record, never
# written (FORMAT.md 7): the commits whose Dsm-Item: trailer names it, merged on a default branch or
# not, the branches named for it; a catalog row's commits (<unit>#<slug>) counted for the row's item.
# A done refused while commits naming it are unmerged (workflow.sh asks _itm_unmerged_branches).

# The units' commits (IM_UCOMMITS: a trailer naming a catalog's row, <unit>#<slug>) counted for
# the row's item (its Item cell, or an item whose alias is the slug), else under the slug
_itm_progress() {
  local rec id repo sha m subj ref k
  [[ ${#IM_UCOMMITS[@]} -gt 0 ]] || return 0
  _itm_rows_load
  for rec in "${IM_UCOMMITS[@]}"; do
    IFS="$US" read -r id repo sha m subj ref <<< "$rec"
    _itm_trailer_key "$ref" || continue
    k="$REPLY"
    _itm_repo_of "$k" "$repo" || continue
    if [[ "$m" == true ]]; then PG_MERGED[$k]=$(( ${PG_MERGED[$k]:-0} + 1 )) m=merged
    else PG_OPEN[$k]=$(( ${PG_OPEN[$k]:-0} + 1 )) m=open
    fi
    PG_COMMITS[$k]+="$repo$US$sha$US$m$US$subj$GS"
    PG_WORDS[$k]+="${PG_WORDS[$k]:+ }$repo@$sha"
  done
}

# Whether repo <label> counts for item <id>: its repo_names: names it, or it names none
_itm_repo_of() {
  [[ -z "${IT_REPOS[$1]:-}" ]] || _itm_in "$2" "${IT_REPOS[$1]}"
}

# A trailer's value as the key progress is counted under, into REPLY; 1 when it is none: an item's
# id; a row's slug (<unit>#<slug>: its item when its row names one, else the slug)
_itm_trailer_key() {
  local v="$1" r
  REPLY=""
  _itm_id_grammar
  if [[ "$v" =~ $IM_ID_RE ]]; then REPLY="$v"; return 0; fi
  [[ "$v" == *#* ]] || return 1
  if [[ -n "${IT_NAMED[$v]:-}" ]]; then REPLY="${IT_NAMED[$v]}"; return 0; fi
  r="${IROW_OF[$v]:-}"
  [[ -n "$r" ]] || return 1
  REPLY="${R_ITEM[$r]:-$v}"
}

# An item's progress word into REPLY: active (a branch named for it, or trailered commits not
# merged), merged (trailered commits, all on a default branch), - (git knows nothing of it)
_itm_progress_of() {
  local id="$1"
  if [[ -n "${PG_BRANCH[$id]:-}" || ${PG_OPEN[$id]:-0} -gt 0 ]]; then REPLY=active
  elif [[ ${PG_MERGED[$id]:-0} -gt 0 ]]; then REPLY=merged
  else REPLY=-
  fi
}

# The branches holding item <id>'s commits not merged ("repo:branch", comma-separated) into REPLY
# (dsm git branch list <id>: its UNMERGED)
_itm_unmerged_branches() {
  REPLY=$(_dsm_self git branch list "$1" "${IM_SARGS[@]}" --json 2>/dev/null |
    jq -r --arg id "$1" '[.[] | select((.unmerged // []) | index($id)) | "\(.repository):\(.branch)"] | join(", ")' 2>/dev/null) || REPLY=""
}
