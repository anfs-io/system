#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and items.sh's (I_*, U_*, R_*, WM_*)
# wim validate: the rules of FORMAT.md that are the work's (its items, units, catalogs, the graph
# of blocked_by_ids:, the units' decisions, what git says of done items), a row per finding (anfs_finding,
# the validate group's). The store's own rules (its files and directories, front matter, ids
# unique, renames, links, refs, the glossaries, documents, aliases) are dsm validate's. Sourced by
# wim for validate only, after wim.sh, items.sh and graph.sh.

# A unit's own rules, those no other file is needed for, into LINT: by reflection over Quire's
# document type (core's anfs_quire_record_rules: its type and kind, the fields its kind has and
# requires, their values: its lifecycle's), its kind unit (a document of another kind is no unit),
# its id (validate unit's). One written before Quire 3 (type: unit) is a warning, wim migrate's to
# move (its other rules read it as moved): its store's commits are not refused for it
_wim_lint_unit() {
  local u="$1" rel f rule lvl msg fm
  rel="${U_FILE[$u]}" fm="${U_FM[$u]:-"{}"}"
  _wim_quire_document
  if [[ "${U_FTYPE[$u]}" == unit ]]; then
    _lint "$rel" 1 type warning "type: unit is Quire 2's: a unit is type: document, kind: unit (wim migrate moves the store's)"
    fm=$(jq -c '.type = "document" | .kind = (.kind // "unit")' <<< "$fm")
  fi
  while IFS="$US" read -r f rule lvl msg; do
    [[ -n "$f" ]] || continue
    _lint "$rel" 1 "$rule" "$lvl" "$msg"
  done < <(anfs_quire_record_rules "$WM_TYPES" "$fm")
  if [[ "${U_FTYPE[$u]}" == document && -n "${U_KIND[$u]}" && "${U_KIND[$u]}" != unit ]]; then
    _lint "$rel" 1 kind error "kind: ${U_KIND[$u]} in $WM_UDIR/: a unit is kind: unit"
  fi
  # its id (its file's name): unit validate's alone, for pre-commit (WM_LINT_IDS); a store's ids
  # are dsm validate's
  if [[ -n "${WM_LINT_IDS:-}" ]]; then
    local stem="${rel##*/}"; stem="${stem%.md}"
    REPLY="${U_FID[$u]}"
    if [[ -z "$REPLY" ]]; then _lint "$rel" 1 required error "no id: a unit's id is its file's name ($stem)"
    elif [[ "$REPLY" != "$stem" ]]; then _lint "$rel" 1 id error "id $REPLY is not the file's name ($stem)"; fi
  fi
}

# An item's own rules, those no other file is needed for, into LINT: its type, its id (validate
# item's), title, kind and state, its fields (validate's, and item validate's alone)
_wim_lint_item() {
  local id="$1" rel title kind st key
  [[ -z "${WM_LINT_IDS:-}" ]] || _wim_id_grammar
  rel="${I_FILE[$id]}"
  REPLY="${I_FTYPE[$id]}"
  if [[ -z "$REPLY" ]]; then _lint "$rel" 1 type error "no type: an item has type: item"
  elif [[ "$REPLY" != item ]]; then _lint "$rel" 1 type error "type: $REPLY in $WM_IDIR/: an item has type: item"; fi
  # its id (there, its pattern, the store's prefix, its file's name): item validate's alone, for
  # pre-commit (WM_LINT_IDS); a store's ids are dsm validate's
  if [[ -n "${WM_LINT_IDS:-}" ]]; then
    local stem="${rel##*/}"; stem="${stem%.md}"
    REPLY="${I_FID[$id]}"
    if [[ -z "$REPLY" ]]; then _lint "$rel" 1 required error "no id: the id its file starts with"
    else
      [[ "$REPLY" =~ $WM_ID_RE ]] || _lint "$rel" 1 id error "id $REPLY is not <prefix>-<4 to 8 of 0-9a-z>"
      [[ -z "${_WM_PREFIX:-}" || "${REPLY%-*}" == "$_WM_PREFIX" ]] || _lint "$rel" 1 id warning "id $REPLY: the project's prefix is $_WM_PREFIX"
      [[ "$stem" == "$REPLY" || "$stem" == "$REPLY"-* ]] || _lint "$rel" 1 id error "id $REPLY: the file does not start with it"
    fi
  fi
  title="${I_TITLE[$id]}"
  if [[ -z "$title" ]]; then _lint "$rel" 1 required error "no title"
  elif [[ ${#title} -gt 100 ]]; then _lint "$rel" 1 title warning "the title is ${#title} characters: at most 100"; fi
  kind="${I_KIND[$id]}"
  if [[ -z "$kind" ]]; then _lint "$rel" 1 required error "no kind: one of $WM_KINDS"
  elif [[ " $WM_KINDS " != *" $kind "* ]]; then _lint "$rel" 1 enum error "kind: $kind is not one of $WM_KINDS"; fi
  st="${I_STATE[$id]}"
  if [[ -z "$st" ]]; then _lint "$rel" 1 required error "no state: one of $WM_STATES"
  elif [[ " $WM_STATES " != *" $st "* ]]; then _lint "$rel" 1 enum error "state: $st is not one of $WM_STATES"; fi
  # every key declared (Quire's item, or the store's quire.yml item.fields) but an x- key, OKF's
  # extension (kept, never checked); an error once the type is closed (spigot Q13)
  for key in ${I_KEYS[$id]}; do
    [[ "$key" != x-* && " $WM_ITEM_FIELDS " != *" $key "* ]] || continue
    if [[ "${QQ_OPEN[item]:-open}" == closed ]]; then
      _lint "$rel" 1 field error "unknown field: $key (undeclared: Quire's item has none, nor the store's quire.yml item.fields; an extension is x-$key)"
    else
      _lint "$rel" 1 field warning "unknown field: $key"
    fi
  done
}

# The feature catalogs (FORMAT.md 2.7), [lint: features]: an item a row names exists, belongs to
# the catalog's unit and is named by no other row; a done item's row shows ✓, and a ✓ row's item is
# done; a row's priority is its item's; a Deferred row's item is tagged deferred; slugs are unique
# in a unit and plain; an Area cell is an area the unit declares (when it declares any)
_wim_lint_catalogs() {
  local r id u rel st slug area
  local -A by=() slugs=()
  _wim_rows_load
  for u in "${WM_CAT_BOTH[@]}"; do
    _lint "${U_FILE[$u]%.md}.features.md" 0 features warning "${U_FILE[$u]} has a ## Features section too: only the section is read"
  done
  for r in "${ROWS[@]}"; do
    rel="${R_FILE[$r]}" u="${R_UNIT[$r]}" id="${R_ITEM[$r]}" slug="${R_SLUG[$r]#*#}"
    if [[ -n "${slugs[$u#$slug]:-}" ]]; then
      _lint "$rel" "${R_LINE[$r]}" features error "$u#$slug again (line ${slugs[$u#$slug]}): a row's slug is unique in its unit (a Slug column sets one)"
    else
      slugs[$u#$slug]="${R_LINE[$r]}"
    fi
    [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
      _lint "$rel" "${R_LINE[$r]}" features error "slug '$slug': lowercase words of a-z and 0-9 joined by -"
    [[ -z "${R_P[$r]}" || -n "${R_PRIO[$r]}" || -n "${R_DONE[$r]}" || -n "${R_DEFER[$r]}" || "${R_P[$r]}" == - ]] ||
      _lint "$rel" "${R_LINE[$r]}" features warning "P '${R_P[$r]}': P0-P4, ✓ (done), Deferred, or -"
    area="${R_AREATAG[$r]}"
    if [[ -n "${R_AREACOL[$r]}" && -n "$area" ]] && [[ " ${U_TAGS[$u]:-} " == *" area/"* ]]; then
      _wim_in "$area" "${U_TAGS[$u]}" ||
        _lint "$rel" "${R_LINE[$r]}" features warning "area ${R_AREA[$r]}: ${U_FILE[$u]} declares no $area (its tags)"
    fi
    [[ -n "$id" ]] || continue
    if [[ -z "${I_FILE[$id]:-}" ]]; then
      _lint "$rel" "${R_LINE[$r]}" features error "$id: no such item"
      continue
    fi
    if [[ -n "${by[$id]:-}" ]]; then
      _lint "$rel" "${R_LINE[$r]}" features error "$id is row ${by[$id]}'s item too: an item is one row's"
    else
      by[$id]="${R_SLUG[$r]}"
    fi
    [[ -z "${I_UNIT[$id]}" || "${I_UNIT[$id]}" == "$u" ]] ||
      _lint "$rel" "${R_LINE[$r]}" features warning "$id is unit ${I_UNIT[$id]}'s, in $u's catalog"
    st="${I_STATE[$id]}"
    if [[ "${WM_CATEGORY[${st:-?}]:-}" == done && -z "${R_DONE[$r]}" ]]; then
      _lint "$rel" "${R_LINE[$r]}" features warning "$id is done: its row's P shows ✓"
    elif [[ -n "${R_DONE[$r]}" && "${WM_CATEGORY[${st:-?}]:-}" != done ]]; then
      _lint "$rel" "${R_LINE[$r]}" features warning "the row shows ✓, and $id is ${st:-in no state}"
    fi
    if [[ -n "${R_PRIO[$r]}" && "${I_PRIORITY[$id]}" != "${R_PRIO[$r]}" ]]; then
      _lint "$rel" "${R_LINE[$r]}" features warning "the row is P${R_PRIO[$r]}, $id's priority ${I_PRIORITY[$id]:-is unset} (wim update $id priority=${R_PRIO[$r]})"
    fi
    if [[ -n "${R_DEFER[$r]}" ]] && ! _wim_in deferred "${I_TAGS[$id]}"; then
      _lint "$rel" "${R_LINE[$r]}" features warning "the row is Deferred, and $id has no tag deferred"
    fi
  done
}

# Tags with a meaning (FORMAT.md 2.8), [lint: tags]: an item's area/<x> is one its unit declares;
# deferred is on an item not yet to start only (a state of the open category but the queue's:
# draft); with the store's tags declared (its quire.yml's item.tags: egret Q5), a tag none of
# them matches (a word as written, <namespace>/<x> any of that namespace) is a warning
_wim_lint_tags() {
  local id t u d m
  local -a decl=()
  [[ -z "$WM_TAGS" ]] || mapfile -t decl <<< "$WM_TAGS"
  for id in "${ITEMS[@]}"; do
    u="${I_UNIT[$id]}"
    for t in ${I_TAGS[$id]}; do
      if (( ${#decl[@]} )); then
        m=false
        for d in "${decl[@]}"; do
          if [[ "$d" == */\<*\> ]]; then [[ "$t" == "${d%%/*}/"?* ]] && { m=true; break; }
          elif [[ "$t" == "$d" ]]; then m=true; break
          fi
        done
        $m || _lint "${I_FILE[$id]}" 1 tags warning "tag $t: none of quire.yml's tags (item.tags: ${decl[*]})"
      fi
      if [[ "$t" == area/* && -n "$u" && -n "${U_FILE[$u]:-}" ]] && ! _wim_in "$t" "${U_TAGS[$u]:-}"; then
        _lint "${I_FILE[$id]}" 1 tags warning "tag $t: ${U_FILE[$u]} does not declare it (its tags: the unit's areas)"
      elif [[ "$t" == deferred && -n "${I_STATE[$id]}" ]] &&
           { [[ "${WM_CATEGORY[${I_STATE[$id]}]:-}" != open ]] || [[ "${I_STATE[$id]}" == "$WM_QUEUE" ]]; }; then
        _lint "${I_FILE[$id]}" 1 tags warning "tag deferred on a ${I_STATE[$id]} item: deferred is an item put off before it can start (state: $WM_STATE_DEFAULT), else take the tag out"
      fi
    done
  done
}

# The store's validations (its quire.yml's item.validates, crag Q15), [lint: validates]: over the
# items' front matter (dsm record list's, read only when the store declares some), a fail for
# each rule an item breaks, naming the item, the field and the rule
_wim_lint_validates() {
  local f id file field msg rule
  [[ "$WM_VALIDATES" != "{}" ]] || return 0
  _wim_records items ""; f="$REPLY"
  while IFS="$US" read -r id file field msg rule; do
    [[ -n "$id" ]] || continue
    _lint "$file" 1 validates error "$id: $field $msg (quire.yml: item.validates.$field, $rule): wim update $id $field=<value>"
  done < <(_wim_validates "$f")
}

# What the item type's declarations derive, over the loaded store (_wim_derive): [lint: inherit]
# an item whose own value of an inherited field (x-quire-inherit: epic_id) is not the one its
# parent has (its subtasks inherit its own: a warning); [lint: rollup] a rollup record (an epic)
# written done that is not done by what is under it (done is derived, never written: a warning)
_wim_lint_derived() {
  local id f via p own up
  _wim_derive
  for id in "${ITEMS[@]}"; do
    for f in "${!WM_INHERIT[@]}"; do
      via="${WM_INHERIT[$f]}"
      _wim_link_of "$id" "$f"; own="$REPLY"
      [[ -n "$own" ]] || continue
      _wim_link_of "$id" "$via"; p="$REPLY"
      [[ -n "$p" && -n "${I_FILE[$p]:-}" ]] || continue
      _wim_value_of "$p" "$f"; up="$REPLY"
      [[ -z "$up" || "$up" == "$own" ]] ||
        _lint "${I_FILE[$id]}" 1 inherit warning "$f: $own, not its $via $p's ($up): its own stands; wim update $id $f=- to inherit it"
    done
    [[ -n "${RU_TOTAL[$id]+x}" ]] || continue
    [[ "${WM_CATEGORY[${I_STATE[$id]}]:-}" == "done" ]] || continue
    (( RU_TOTAL[$id] > 0 && RU_DONE[$id] == RU_TOTAL[$id] )) && continue
    _lint "${I_FILE[$id]}" 1 rollup warning "state: ${I_STATE[$id]}, written; a ${I_KIND[$id]}'s done is derived (${RU_DONE[$id]} of ${RU_TOTAL[$id]} under it done or dropped): wim update $id state=<an open state>"
  done
}

# The store's quire.yml (egret, anfs-ucbxp), [lint: quire]: what _wim_quire found wrong in it, an
# error each (that key is not applied: Quire's own values stand)
_wim_lint_quire() {
  local p
  local -A said=()
  _wim_quire_document
  for p in "${WM_QPROB[@]}" "${WM_DOC_PROB[@]}"; do
    [[ -z "${said[$p]:-}" ]] || continue
    said[$p]=1
    _lint quire.yml 1 quire error "$p"
  done
}

# A unit's decision heading: <file> <line> "<n> <supersedes or ->"
_wim_lint_decision() {
  local rel="$1" ln="$2" n="${3%% *}" sup="${3#* }"
  if [[ -n "${_WIM_DSEEN[$rel:$n]:-}" ]]; then
    _lint "$rel" "$ln" decisions error "D$n again: a decision's number is never reused"
  elif [[ -n "${_WIM_DLAST[$rel]:-}" ]] && (( n < _WIM_DLAST[$rel] )); then
    _lint "$rel" "$ln" decisions error "D$n after D${_WIM_DLAST[$rel]}: numbers increase"
  fi
  _WIM_DSEEN[$rel:$n]=1
  (( n <= ${_WIM_DLAST[$rel]:-0} )) || _WIM_DLAST[$rel]=$n
  if [[ "$sup" != - && -z "${_WIM_DSEEN[$rel:$sup]:-}" ]]; then
    _lint "$rel" "$ln" decisions error "D$n supersedes D$sup, which is not above it"
  fi
}
declare -gA _WIM_DSEEN=() _WIM_DLAST=()

# [lint: ref] a blocked_by_ids: entry <a> of <rel> that is not one of the store's items: another store's
# item (2.11: <store id>:<id>, or an id whose prefix is another store's) resolves (a store not on
# this machine, or an id found in several: a warning; it reads as blocked), else no item (error).
# As dsm record resolve says it (_gr_resolve's, run for every entry at once)
_wim_lint_blocked_by_ref() {
  local rel="$1" a="$2" st="${GRR_STATUS[$2]:-missing}" bare="${2#*:}"
  case "$st" in
    found)
      [[ "${GRR_OWN[$a]}" != true ]] || { [[ -n "${I_FILE[${GRR_ID[$a]}]:-}" ]] || _lint "$rel" 1 ref error "blocked_by_ids: $a is no item"; return; }
      [[ "${GRR_TYPE[$a]}" == items ]] || _lint "$rel" 1 ref error "blocked_by_ids: $a is no item of store ${GRR_STORE[$a]} (a ${GRR_TYPE[$a]})" ;;
    ambiguous) _lint "$rel" 1 ref warning "blocked_by_ids: $a is in several stores: qualify it, <store id>:$bare (it reads as blocked)" ;;
    nostore) _lint "$rel" 1 ref warning "blocked_by_ids: $a: store ${a%%:*} is not on this machine (dsm store list): it reads as blocked" ;;
    noprefix) _lint "$rel" 1 ref error "blocked_by_ids: $a is no item (no store here has the prefix ${bare%-*})" ;;
    *) if [[ -n "${GRR_STORE[$a]:-}" ]]; then _lint "$rel" 1 ref error "blocked_by_ids: $a is no item of store ${GRR_STORE[$a]}"
       else _lint "$rel" 1 ref error "blocked_by_ids: $a is no item"
       fi ;;
  esac
}

# The bodies of the units and items (their files, as dsm read them: WM_TREE), [lint: waiting]
# (a Waiting on naming an item blocked_by_ids does not hold), [lint: retired] (done said in an open item's
# body), [lint: decisions] (a unit's D<n>), [lint: needs] (needs: person and its marker agree, on
# open items)
_wim_lint_bodies() {
  local id rel t file ln rest a u
  local -a files=()
  _wim_id_grammar
  local -A open=() needs=() marked=() by=()
  for u in "${UNITS[@]}"; do [[ ! -f "$WM_TREE/${U_FILE[$u]}" ]] || files+=("$WM_TREE/${U_FILE[$u]}"); done
  for id in "${ITEMS[@]}"; do
    _wim_closed "${I_STATE[$id]}" || open["${I_FILE[$id]}"]=1
    [[ " ${I_NEEDS[$id]} " != *" person "* ]] || needs["${I_FILE[$id]}"]=1
    by["${I_FILE[$id]}"]=" ${I_BLOCKED_BY[$id]} "
    [[ -n "${B_NEEDS_AT[$id]:-}" ]] && marked["${I_FILE[$id]}"]=1
    [[ ! -f "$WM_TREE/${I_FILE[$id]}" ]] || files+=("$WM_TREE/${I_FILE[$id]}")
  done
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS=$'\t' read -r t file ln rest; do
      rel="${file#"$WM_TREE"/}"
      case "$t" in
        B) [[ -n "${open[$rel]:-}" ]] || continue
           for a in $(grep -oE "$WM_ID_PAT" <<< "$rest"); do
             [[ "${by[$rel]:-}" == *" $a "* ]] || _lint "$rel" "$ln" waiting warning "Waiting on $a, an item, and blocked_by_ids does not hold it: an item it waits on is in blocked_by_ids"
           done ;;
        R) [[ -n "${open[$rel]:-}" ]] || continue
           _lint "$rel" "$ln" retired warning "$rest in an open item: done is state (a done part is its own item, or said in words)" ;;
        D) [[ -z "${open[$rel]+x}" && -z "${by[$rel]+x}" ]] || continue
           _wim_lint_decision "$rel" "$ln" "$rest" ;;
      esac
    done < <(awk "$_WIM_AWK_BODIES" "${files[@]}")
  fi
  # needs: person agrees with the marker, on open items
  for rel in "${!open[@]}"; do
    if [[ -n "${needs[$rel]:-}" && -z "${marked[$rel]:-}" ]]; then
      _lint "$rel" 1 needs warning "needs: person, and no **Needs the person:** line says what the step is"
    elif [[ -z "${needs[$rel]:-}" && -n "${marked[$rel]:-}" ]]; then
      _lint "$rel" 1 needs warning "**Needs the person:** in the body, and no needs: person"
    fi
  done
}

# The bodies' records (tab-separated) for _wim_lint_bodies: B (a **Waiting on:** marker: its
# text), R (a retired marker), D (a decision heading: n, then supersedes m). Front matter and
# fenced code are not read
# shellcheck disable=SC2016
_WIM_AWK_BODIES='
function out(k, t) { gsub(/\t/, " ", t); printf "%s\t%s\t%s\t%s\n", k, FILENAME, FNR, t }
FNR == 1 { fm = ($0 ~ /^---[ \t]*$/); fence = 0; dnum = ""; if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
(index($0, "```") || index($0, "~~~")) && /^[ \t]*(```|~~~)/ { fence = !fence; next }
fence { next }
{
  line = $0
  # (the id line under a decision heading, <!-- id: X -->, is not its text)
  if (dnum != "" && line !~ /^[ \t]*$/ && substr(line, 1, 9) != "<!-- id: ") {
    sup = "-"
    if (match(line, /supersedes D[0-9]+/)) sup = substr(line, RSTART + 12, RLENGTH - 12)
    printf "D\t%s\t%s\t%s %s\n", FILENAME, dline, dnum, sup
    dnum = ""
  }
  if (substr(line, 1, 5) == "### D" && match(line, /^### D[0-9]+\. /)) { dnum = substr(line, 6, RLENGTH - 7); dline = FNR }
  if (index(line, "**Waiting on:**")) {
    s = line; sub(/^[ \t]*([-*+] |[0-9]+\. )?[ \t]*/, "", s)
    if (s ~ /^\*\*Waiting on:\*\*/) out("B", s)
  }
  if (index(line, "**Done") && line ~ /\*\*Done(\*\*|:)/) out("R", "**Done**")
  else if (index(line, "~~") && line ~ /~~[^~]+~~/) out("R", "struck-through text")
}
END { if (dnum != "") printf "D\t%s\t%s\t%s -\n", FILENAME, dline, dnum }
'

# [lint: unmerged] a done item whose commits (Dsm-Item: <id>) are on a branch not merged: what
# git says of it (PG_OPEN), in a space's store (one with repos)
_wim_lint_git() {
  local id
  _wim_store
  $WM_HASPI || return 0
  for id in "${ITEMS[@]}"; do
    [[ "${WM_CATEGORY[${I_STATE[$id]:-?}]:-}" == done ]] && (( ${PG_OPEN[$id]:-0} > 0 )) || continue
    _lint "${I_FILE[$id]}" 1 unmerged error "state: done, but ${PG_OPEN[$id]} of its commits ($DSM_TRAILER: $id) are on a branch not merged"
  done
}

# Every work rule over the store, into LINT (rows: file line rule severity message)
_wim_lint() {
  local id u rel v a
  LINT=()
  _wim_quire
  _wim_load text
  _wim_store
  # units: their own rules, the generated list
  local -a ufiles=()
  for u in "${UNITS[@]}"; do [[ ! -r "$WM_TREE/${U_FILE[$u]}" ]] || ufiles+=("$WM_TREE/${U_FILE[$u]}"); done
  _wim_unit_currents "${ufiles[@]}"
  for u in "${UNITS[@]}"; do
    rel="${U_FILE[$u]}"
    _wim_lint_unit "$u"
    if [[ -n "${WM_UCUR["$WM_TREE/$rel"]+x}" ]]; then
      _wim_unit_block "$u"; v="$REPLY"
      while [[ "$v" == *$'\n' ]]; do v="${v%$'\n'}"; done
      [[ "${WM_UCUR["$WM_TREE/$rel"]}" == "$v" ]] ||
        _lint "$rel" 0 items-list warning "its list of items is out of date: wim render"
    else
      _lint "$rel" 0 items-list warning "no generated list of its items: wim render"
    fi
  done
  # items: their own rules, the unit and needs they name
  for id in "${ITEMS[@]}"; do
    rel="${I_FILE[$id]}"
    _wim_lint_item "$id"
    u="${I_UNIT[$id]}"
    [[ -z "$u" || -n "${U_FILE[$u]:-}" ]] || _lint "$rel" 1 ref error "unit_id: $u is no unit of the store (wim list --kind unit)"
    for a in ${I_NEEDS[$id]}; do
      [[ "$a" == person || -n "${I_FILE[$a]:-}" ]] || _lint "$rel" 1 enum error "needs: $a is neither person nor an item"
    done
    # its references to items the schema declares (epic_id, parent_id: by reflection), [lint:
    # ref], a same-kind chain back to it [lint: cycle]
    for a in ${I_LINKS[$id]:-}; do
      [[ -n "${WM_REF[${a%%=*}]+x}" ]] || continue
      _wim_ref_check "$id" "${I_KIND[$id]}" "${a%%=*}" "${a#*=}" && continue
      if [[ "$WM_REF_WHY" == "a cycle"* ]]; then _lint "$rel" 1 cycle error "${a%%=*}: $WM_REF_WHY"
      else _lint "$rel" 1 ref error "${a%%=*}: $WM_REF_WHY"
      fi
    done
  done
  # what Quire's declarations derive (crag Q2, Q5), [lint: inherit] and [lint: rollup], warnings
  _wim_lint_derived
  # the store's model (its quire.yml's item.validates), [lint: validates]: each item that breaks a
  # rule, a fail naming it
  _wim_lint_validates
  # the graph of blocked_by_ids: (graph.sh): the entries of other stores resolved at once, [lint: ref],
  # [lint: cycle], [lint: blocked-by]
  _gr_derive
  for id in "${ITEMS[@]}"; do
    for a in ${I_BLOCKED_BY[$id]}; do
      [[ -n "${I_FILE[$a]:-}" ]] || _wim_lint_blocked_by_ref "${I_FILE[$id]}" "$a"
    done
  done
  _gr_lint
  # the feature catalogs, tags with a meaning
  _wim_lint_catalogs
  _wim_lint_tags
  _wim_lint_quire
  _wim_lint_bodies
  _wim_lint_git
}

# LINT's rows as the validate group's (anfs_finding), sorted by file and line: THING and file= the
# file (the store's path), line= its line (none for 0), STATUS fail for an error, warn for a
# warning, ok for an info; fix= the command that puts it right, where one does. 1 when a row is
# not ok
_wim_findings() {
  local file ln rule sev msg st fix bad=0
  local -a at
  (( ${#LINT[@]} )) || return 0
  while IFS="$US" read -r file ln rule sev msg; do
    at=(file="$file") fix=""
    [[ "$ln" == 0 || -z "$ln" ]] || at+=(line="$ln")
    case "$sev" in
      error) st=fail bad=1 ;;
      warning) st=warn bad=1 ;;
      *) st=ok ;;
    esac
    [[ "$rule" != items-list ]] || fix="wim render"
    [[ "$rule" != type || "$msg" != *"wim migrate"* ]] || fix="wim migrate"
    anfs_finding "$file" "$rule" "$st" "$msg" "${at[@]}" ${fix:+fix="$fix"}
  done < <(printf '%s\n' "${LINT[@]}" | LC_ALL=C sort -t"$US" -k1,1 -k2,2n)
  return "$bad"
}

# wim validate [dir] (the validate group's default): every work rule over the store, a row
# per finding; a clean one, an ok row of its counts
_wim_validate_store() {
  (( $# <= 1 )) || cli_usage_err "validate: one store (a directory), or --store or --space"
  _wim_source "${1:-}"
  _wim_lint
  _wim_findings && anfs_finding "$(anfs_display "$WM_SRC")" store ok "clean (${#UNITS[@]} units, ${#ITEMS[@]} items)"
  return 0
}

# The front matter of files <file>... (absolute; those with none, or one never closed, said into
# WM_NODOC and WM_OPEN: their rel) as dsm record list's JSON rows (type: items for an item's front
# matter, type: item; units for a unit's, type: document and kind: unit, or Quire 2's type: unit;
# any other file left out: a store's records are in one directory, FORMAT.md 1), relative to
# <root>, into the file REPLY names
_wim_files_json() {
  local root="$1" f rel fm t first
  shift
  _wim_id_grammar
  _wim_tmpdir
  local out="$WM_TMP/files.$RANDOM.json"
  WM_NODOC=() WM_OPEN=()
  {
    printf '['
    first=true
    for f in "$@"; do
      rel="${f#"$root"/}"
      if ! IFS= read -r t < "$f" || [[ ! "$t" =~ ^---[[:space:]]*$ ]]; then WM_NODOC+=("$rel"); continue; fi
      awk 'NR > 1 && /^(---|\.\.\.)[ \t]*$/ { found = 1; exit } END { exit !found }' "$f" || { WM_OPEN+=("$rel"); continue; }
      fm=$(yq --front-matter=extract -o=json -I0 '.' "$f" 2>/dev/null) || fm=null
      [[ "$fm" == \{* ]] || fm='{}'
      t=$(jq -r 'if .type == "item" or .type == null then "items" elif (.type == "document" and .kind == "unit") or .type == "unit" then "units" else "" end' <<< "$fm")
      [[ -n "$t" ]] || continue
      $first || printf ','
      first=false
      jq -c --arg t "$t" --arg rel "$rel" --arg path "$f" --arg idp "$WM_ID_PAT" --argjson fm "$fm" -n '
        ($rel | split("/") | last | sub("\\.md$"; "")) as $stem
        | {type: $t, file: $rel, path: $path, fields: $fm,
           id: (($fm.id // null | if . == null then null else tostring end) //
                (if $t == "units" then $stem else ($stem | capture("^(?<i>" + $idp + ")(-|$)").i // $stem) end)),
           name: ($fm.name // null | if . == null then null else tostring end)}'
    done
    printf ']\n'
  } > "$out"
  REPLY="$out"
}

# wim item|unit validate [ref...], and pre-commit's (--staged: the records the index changes, as
# staged, in a temp tree): each record's own rules, those no other file is needed for (its front
# matter, type, id, title, kind, state, objective, fields: _wim_lint_item, _wim_lint_unit), so a
# commit's check reads only what it commits. What needs the store (a unit or item named, the
# prefix, the graph, git, the lists) is validate's. A ref is a file (an item's or a unit's:
# its store the directory above) or an id or unit of the current directory's store; none: every
# one of it. An attachment or sidecar given is not one: left out
_wim_validate_records() {
  local noun="$1" dir ref f root rel base stem what="its front matter, type, id, title, kind, state and fields"
  local WM_LINT_IDS=1
  shift
  _wim_kinds
  dir="$WM_IDIR"
  [[ "$noun" == item ]] || { dir="$WM_UDIR" what="its front matter, type, id, objective, state and fields"; }
  local -A files=()
  local -a roots=()
  if (( $# == 0 )); then
    _wim_source ""
    _wim_load
    _wim_lint_records "$noun" "$what" "$WM_SRC"
    return 0
  fi
  for ref in "$@"; do
    if [[ -f "$ref" ]]; then
      f=$(cd -P "$(dirname "$ref")" && pwd -P)/${ref##*/}
      base="${f##*/}" stem="${base%.md}"
      [[ "$base" == *.md && "$stem" != *.* ]] || continue
      [[ "${f%/*}" == */"$dir" ]] || cli_usage_err "validate $noun: $ref is not in a store's $dir/"
      # a record of the other kind (both in records/): the other validate's
      _wim_is_noun "$f" "$noun" || continue
      root="${f%/"$dir"/*}"
    else
      [[ -n "${WM_LOADED:-}" ]] || { _wim_source ""; _wim_load; }
      _wim_find "$ref" && [[ "$FOUND" == "$noun" ]] ||
        anfs_fail_next "$EX_NOTFOUND" "wim list" "$ref: no $noun in $(anfs_display "$WM_SRC")"
      root="$WM_SRC"
      if [[ "$noun" == item ]]; then f="$WM_SRC/${I_FILE[$REPLY]}"; else f="$WM_SRC/${U_FILE[$REPLY]}"; fi
    fi
    [[ -n "${files[$root]+x}" ]] || roots+=("$root")
    files[$root]+="$f$US"
  done
  local -a these
  for root in "${roots[@]}"; do
    IFS="$US" read -ra these <<< "${files[$root]}"
    (( ${#these[@]} )) || continue
    _wim_files_json "$root" "${these[@]}"
    _wim_eval_records "$REPLY" false
    _wim_lint_records "$noun" "$what" "$root" "${these[@]}"
  done
  return 0
}

# 0 when file <f>'s front matter is of <noun> (item: type: item, or none: an item's error; unit: type: document, kind:
# unit, or Quire 2's type: unit)
_wim_is_noun() {
  local t k
  t=$(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1 && /^type:/ { sub(/^type:[ \t]*/, ""); gsub(/["\047]/, ""); print; exit }' "$1")
  k=$(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1 && /^kind:/ { sub(/^kind:[ \t]*/, ""); gsub(/["\047]/, ""); print; exit }' "$1")
  if [[ "$2" == item ]]; then [[ "$t" == item || -z "$t" ]]; else [[ "$t" == unit || ( "$t" == document && "$k" == unit ) ]]; fi
}

# The loaded records' own rules (item|unit validate's), their rows; each file's ok row when it had
# no finding. <files>: the files given (absolute; else every record's)
_wim_lint_records() {
  local noun="$1" what="$2" root="$3" ref rel
  shift 3
  LINT=() _WM_PREFIX=""
  for rel in "${WM_NODOC[@]}"; do
    _lint "$rel" 1 frontmatter error "no front matter: the file opens with --- and its fields"
  done
  for rel in "${WM_OPEN[@]}"; do
    _lint "$rel" 1 frontmatter error "the front matter never closes (no second ---)"
  done
  local -a rels=()
  if [[ "$noun" == item ]]; then
    # the store's values (its quire.yml): the store's root (a staged tree's: the repository's)
    if (( ${#ITEMS[@]} )); then
      if [[ -z "${WM_SRC:-}" || "$WM_SRC" != "${ANFS_VALIDATE_REAL:-$root}" ]]; then
        WM_SRC="${ANFS_VALIDATE_REAL:-$root}" WM_KINDS=""
      fi
      _wim_quire
    fi
    for ref in "${ITEMS[@]}"; do _wim_lint_item "$ref"; rels+=("${I_FILE[$ref]}"); done
  else
    for ref in "${UNITS[@]}"; do _wim_lint_unit "$ref"; rels+=("${U_FILE[$ref]}"); done
  fi
  rels+=("${WM_NODOC[@]}" "${WM_OPEN[@]}")
  _wim_findings || true
  for rel in "${rels[@]}"; do
    [[ " ${LINT[*]} " == *"$rel$US"* ]] || anfs_finding "$rel" "$noun" ok "$what" file="$rel"
  done
  WM_NODOC=() WM_OPEN=()
}
