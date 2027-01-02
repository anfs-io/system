#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and items.sh's (I_*, U_*, R_*, IM_*)
# wim validate: the rules of FORMAT.md that are the work's (its items, units, catalogs, the graph
# of blocked_by_ids:, the units' decisions, what git says of done items), a row per finding (anfs_finding,
# the validate group's). The store's own rules (its files and directories, front matter, ids
# unique, renames, links, refs, the glossaries, documents, aliases) are dsm validate's. Sourced by
# wim for validate only, after wim.sh, items.sh and graph.sh.

# A unit's own rules, those no other file is needed for, into ILINT: by reflection over Quire's
# document type (core's dsm_schema_record_rules: its type and kind, the fields its kind has and
# requires, their values: its lifecycle's), its kind unit (a document of another kind is no unit),
# its id (validate unit's). One written before Quire 3 (type: unit) is a warning, wim migrate's to
# move (its other rules read it as moved): its store's commits are not refused for it
_itm_lint_unit() {
  local u="$1" rel f rule lvl msg fm
  rel="${UT_FILE[$u]}" fm="${UT_FM[$u]:-"{}"}"
  _itm_schema_document
  if [[ "${UT_FTYPE[$u]}" == unit ]]; then
    _ilint "$rel" 1 type warning "type: unit is Quire 2's: a unit is type: document, kind: unit (write it type: document, kind: unit)"
    fm=$(jq -c '.type = "document" | .kind = (.kind // "unit")' <<< "$fm")
  fi
  while IFS="$US" read -r f rule lvl msg; do
    [[ -n "$f" ]] || continue
    _ilint "$rel" 1 "$rule" "$lvl" "$msg"
  done < <(dsm_schema_record_rules "$IM_TYPES" "$fm")
  if [[ "${UT_FTYPE[$u]}" == document && -n "${UT_KIND[$u]}" && "${UT_KIND[$u]}" != unit ]]; then
    _ilint "$rel" 1 kind error "kind: ${UT_KIND[$u]} in $IM_UDIR/: a unit is kind: unit"
  fi
  # its id (its file's name): unit validate's alone, for pre-commit (IM_LINT_IDS); a store's ids
  # are dsm validate's
  if [[ -n "${IM_LINT_IDS:-}" ]]; then
    local stem="${rel##*/}"; stem="${stem%.md}"
    REPLY="${UT_FID[$u]}"
    if [[ -z "$REPLY" ]]; then _ilint "$rel" 1 required error "no id: a unit's id is its file's name ($stem)"
    elif [[ "$REPLY" != "$stem" ]]; then _ilint "$rel" 1 id error "id $REPLY is not the file's name ($stem)"; fi
  fi
}

# An item's own rules, those no other file is needed for, into ILINT: its type, its id (validate
# item's), title, kind and state, its fields (validate's, and item validate's alone)
_itm_lint_item() {
  local id="$1" rel title kind st key
  [[ -z "${IM_LINT_IDS:-}" ]] || _itm_id_grammar
  rel="${IT_FILE[$id]}"
  REPLY="${IT_FTYPE[$id]}"
  if [[ -z "$REPLY" ]]; then _ilint "$rel" 1 type error "no type: an item has type: item"
  elif [[ "$REPLY" != item ]]; then _ilint "$rel" 1 type error "type: $REPLY in $IM_IDIR/: an item has type: item"; fi
  # its id (there, its pattern, the store's prefix, its file's name): item validate's alone, for
  # pre-commit (IM_LINT_IDS); a store's ids are dsm validate's
  if [[ -n "${IM_LINT_IDS:-}" ]]; then
    local stem="${rel##*/}"; stem="${stem%.md}"
    REPLY="${IT_FID[$id]}"
    if [[ -z "$REPLY" ]]; then _ilint "$rel" 1 required error "no id: the id its file starts with"
    else
      [[ "$REPLY" =~ $IM_ID_RE ]] || _ilint "$rel" 1 id error "id $REPLY is not <prefix>-<4 to 8 of 0-9a-z>"
      [[ -z "${_IM_PREFIX:-}" || "${REPLY%-*}" == "$_IM_PREFIX" ]] || _ilint "$rel" 1 id warning "id $REPLY: the project's prefix is $_IM_PREFIX"
      [[ "$stem" == "$REPLY" || "$stem" == "$REPLY"-* ]] || _ilint "$rel" 1 id error "id $REPLY: the file does not start with it"
    fi
  fi
  title="${IT_TITLE[$id]}"
  if [[ -z "$title" ]]; then _ilint "$rel" 1 required error "no title"
  elif [[ ${#title} -gt 100 ]]; then _ilint "$rel" 1 title warning "the title is ${#title} characters: at most 100"; fi
  kind="${IT_KIND[$id]}"
  if [[ -z "$kind" ]]; then _ilint "$rel" 1 required error "no kind: one of $IM_KINDS"
  elif [[ " $IM_KINDS " != *" $kind "* ]]; then _ilint "$rel" 1 enum error "kind: $kind is not one of $IM_KINDS"; fi
  st="${IT_STATE[$id]}"
  if [[ -z "$st" ]]; then _ilint "$rel" 1 required error "no state: one of $IM_STATES"
  elif [[ " $IM_STATES " != *" $st "* ]]; then _ilint "$rel" 1 enum error "state: $st is not one of $IM_STATES"; fi
  # every key declared (Quire's item, or the store's quire.yml item.fields) but an x- key, OKF's
  # extension (kept, never checked); an error once the type is closed (spigot Q13)
  for key in ${IT_KEYS[$id]}; do
    [[ "$key" != x-* && " $IM_ITEM_FIELDS " != *" $key "* ]] || continue
    if [[ "${DS_OPEN[item]:-open}" == closed ]]; then
      _ilint "$rel" 1 field error "unknown field: $key (undeclared: the store's item schemas have none; an extension is x-$key)"
    else
      _ilint "$rel" 1 field warning "unknown field: $key"
    fi
  done
}

# The feature catalogs (FORMAT.md 2.7), [lint: features]: an item a row names exists, belongs to
# the catalog's unit and is named by no other row; a done item's row shows ✓, and a ✓ row's item is
# done; a row's priority is its item's; a Deferred row's item is tagged deferred; slugs are unique
# in a unit and plain; an Area cell is an area the unit declares (when it declares any)
_itm_lint_catalogs() {
  local r id u rel st slug area
  local -A by=() slugs=()
  _itm_rows_load
  for u in "${IM_CAT_BOTH[@]}"; do
    _ilint "${UT_FILE[$u]%.md}.features.md" 0 features warning "${UT_FILE[$u]} has a ## Features section too: only the section is read"
  done
  for r in "${ROWS[@]}"; do
    rel="${R_FILE[$r]}" u="${R_UNIT[$r]}" id="${R_ITEM[$r]}" slug="${R_SLUG[$r]#*#}"
    if [[ -n "${slugs[$u#$slug]:-}" ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features error "$u#$slug again (line ${slugs[$u#$slug]}): a row's slug is unique in its unit (a Slug column sets one)"
    else
      slugs[$u#$slug]="${R_LINE[$r]}"
    fi
    [[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
      _ilint "$rel" "${R_LINE[$r]}" features error "slug '$slug': lowercase words of a-z and 0-9 joined by -"
    [[ -z "${R_P[$r]}" || -n "${R_PRIO[$r]}" || -n "${R_DONE[$r]}" || -n "${R_DEFER[$r]}" || "${R_P[$r]}" == - ]] ||
      _ilint "$rel" "${R_LINE[$r]}" features warning "P '${R_P[$r]}': P0-P4, ✓ (done), Deferred, or -"
    area="${R_AREATAG[$r]}"
    if [[ -n "${R_AREACOL[$r]}" && -n "$area" ]] && [[ " ${UT_TAGS[$u]:-} " == *" area/"* ]]; then
      _itm_in "$area" "${UT_TAGS[$u]}" ||
        _ilint "$rel" "${R_LINE[$r]}" features warning "area ${R_AREA[$r]}: ${UT_FILE[$u]} declares no $area (its tags)"
    fi
    [[ -n "$id" ]] || continue
    if [[ -z "${IT_FILE[$id]:-}" ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features error "$id: no such item"
      continue
    fi
    if [[ -n "${by[$id]:-}" ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features error "$id is row ${by[$id]}'s item too: an item is one row's"
    else
      by[$id]="${R_SLUG[$r]}"
    fi
    [[ -z "${IT_UNIT[$id]}" || "${IT_UNIT[$id]}" == "$u" ]] ||
      _ilint "$rel" "${R_LINE[$r]}" features warning "$id is unit ${IT_UNIT[$id]}'s, in $u's catalog"
    st="${IT_STATE[$id]}"
    if [[ "${IM_CATEGORY[${st:-?}]:-}" == done && -z "${R_DONE[$r]}" ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features warning "$id is done: its row's P shows ✓"
    elif [[ -n "${R_DONE[$r]}" && "${IM_CATEGORY[${st:-?}]:-}" != done ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features warning "the row shows ✓, and $id is ${st:-in no state}"
    fi
    if [[ -n "${R_PRIO[$r]}" && "${IT_PRIORITY[$id]}" != "${R_PRIO[$r]}" ]]; then
      _ilint "$rel" "${R_LINE[$r]}" features warning "the row is P${R_PRIO[$r]}, $id's priority ${IT_PRIORITY[$id]:-is unset} (dsm item update $id priority=${R_PRIO[$r]})"
    fi
    if [[ -n "${R_DEFER[$r]}" ]] && ! _itm_in deferred "${IT_TAGS[$id]}"; then
      _ilint "$rel" "${R_LINE[$r]}" features warning "the row is Deferred, and $id has no tag deferred"
    fi
  done
}

# Tags with a meaning (FORMAT.md 2.8), [lint: tags]: an item's area/<x> is one its unit declares;
# deferred is on an item not yet to start only (a state of the open category but the queue's:
# draft); with the store's tags declared (its quire.yml's item.tags: egret Q5), a tag none of
# them matches (a word as written, <namespace>/<x> any of that namespace) is a warning
_itm_lint_tags() {
  local id t u d m
  local -a decl=()
  [[ -z "$IM_TAGS" ]] || mapfile -t decl <<< "$IM_TAGS"
  for id in "${IT_IDS[@]}"; do
    u="${IT_UNIT[$id]}"
    for t in ${IT_TAGS[$id]}; do
      if (( ${#decl[@]} )); then
        m=false
        for d in "${decl[@]}"; do
          if [[ "$d" == */\<*\> ]]; then [[ "$t" == "${d%%/*}/"?* ]] && { m=true; break; }
          elif [[ "$t" == "$d" ]]; then m=true; break
          fi
        done
        $m || _ilint "${IT_FILE[$id]}" 1 tags warning "tag $t: none of the store's tags (store.yml schemas: anfs/item tags: ${decl[*]})"
      fi
      if [[ "$t" == area/* && -n "$u" && -n "${UT_FILE[$u]:-}" ]] && ! _itm_in "$t" "${UT_TAGS[$u]:-}"; then
        _ilint "${IT_FILE[$id]}" 1 tags warning "tag $t: ${UT_FILE[$u]} does not declare it (its tags: the unit's areas)"
      elif [[ "$t" == deferred && -n "${IT_STATE[$id]}" ]] &&
           { [[ "${IM_CATEGORY[${IT_STATE[$id]}]:-}" != open ]] || [[ "${IT_STATE[$id]}" == "$IM_QUEUE" ]]; }; then
        _ilint "${IT_FILE[$id]}" 1 tags warning "tag deferred on a ${IT_STATE[$id]} item: deferred is an item put off before it can start (state: $IM_STATE_DEFAULT), else take the tag out"
      fi
    done
  done
}

# The store's validations (its quire.yml's item.validates, crag Q15), [lint: validates]: over the
# items' front matter (dsm record list's, read only when the store declares some), a fail for
# each rule an item breaks, naming the item, the field and the rule
_itm_lint_validates() {
  local f id file field msg rule
  [[ "$IM_VALIDATES" != "{}" ]] || return 0
  _itm_records items ""; f="$REPLY"
  while IFS="$US" read -r id file field msg rule; do
    [[ -n "$id" ]] || continue
    _ilint "$file" 1 validates error "$id: $field $msg (store.yml schemas: anfs/item validates.$field, $rule): dsm item update $id $field=<value>"
  done < <(_itm_validates "$f")
}

# What the item type's declarations derive, over the loaded store (_itm_derive): [lint: inherit]
# an item whose own value of an inherited field (x-quire-inherit: epic_id) is not the one its
# parent has (its subtasks inherit its own: a warning); [lint: rollup] a rollup record (an epic)
# written done that is not done by what is under it (done is derived, never written: a warning)
_itm_lint_derived() {
  local id f via p own up
  _itm_derive
  for id in "${IT_IDS[@]}"; do
    for f in "${!IM_INHERIT[@]}"; do
      via="${IM_INHERIT[$f]}"
      _itm_link_of "$id" "$f"; own="$REPLY"
      [[ -n "$own" ]] || continue
      _itm_link_of "$id" "$via"; p="$REPLY"
      [[ -n "$p" && -n "${IT_FILE[$p]:-}" ]] || continue
      _itm_value_of "$p" "$f"; up="$REPLY"
      [[ -z "$up" || "$up" == "$own" ]] ||
        _ilint "${IT_FILE[$id]}" 1 inherit warning "$f: $own, not its $via $p's ($up): its own stands; dsm item update $id $f=- to inherit it"
    done
    [[ -n "${RU_TOTAL[$id]+x}" ]] || continue
    [[ "${IM_CATEGORY[${IT_STATE[$id]}]:-}" == "done" ]] || continue
    (( RU_TOTAL[$id] > 0 && RU_DONE[$id] == RU_TOTAL[$id] )) && continue
    _ilint "${IT_FILE[$id]}" 1 rollup warning "state: ${IT_STATE[$id]}, written; a ${IT_KIND[$id]}'s done is derived (${RU_DONE[$id]} of ${RU_TOTAL[$id]} under it done or dropped): dsm item update $id state=<an open state>"
  done
}

# The store's declarations over its schemas (store.yml schemas:, egret anfs-ucbxp), [lint:
# schemas]: what _itm_schema found wrong in them, an error each (that key is not applied: the
# schema's own values stand)
_itm_lint_schema() {
  local p
  local -A said=()
  _itm_schema_document
  for p in "${IM_SPROB[@]}" "${IM_DOC_SPROB[@]}"; do
    [[ -z "${said[$p]:-}" ]] || continue
    said[$p]=1
    _ilint "$DSM_STORE_FILE" 1 schemas error "$p"
  done
}

# A unit's decision heading: <file> <line> "<n> <supersedes or ->"
_itm_lint_decision() {
  local rel="$1" ln="$2" n="${3%% *}" sup="${3#* }"
  if [[ -n "${_ITM_DSEEN[$rel:$n]:-}" ]]; then
    _ilint "$rel" "$ln" decisions error "D$n again: a decision's number is never reused"
  elif [[ -n "${_ITM_DLAST[$rel]:-}" ]] && (( n < _ITM_DLAST[$rel] )); then
    _ilint "$rel" "$ln" decisions error "D$n after D${_ITM_DLAST[$rel]}: numbers increase"
  fi
  _ITM_DSEEN[$rel:$n]=1
  (( n <= ${_ITM_DLAST[$rel]:-0} )) || _ITM_DLAST[$rel]=$n
  if [[ "$sup" != - && -z "${_ITM_DSEEN[$rel:$sup]:-}" ]]; then
    _ilint "$rel" "$ln" decisions error "D$n supersedes D$sup, which is not above it"
  fi
}
declare -gA _ITM_DSEEN=() _ITM_DLAST=()

# [lint: ref] a blocked_by_ids: entry <a> of <rel> that is not one of the store's items: another store's
# item (2.11: <store id>:<id>, or an id whose prefix is another store's) resolves (a store not on
# this machine, or an id found in several: a warning; it reads as blocked), else no item (error).
# As dsm record resolve says it (_gr_resolve's, run for every entry at once)
_itm_lint_blocked_by_ref() {
  local rel="$1" a="$2" st="${GRR_STATUS[$2]:-missing}" bare="${2#*:}"
  case "$st" in
    found)
      [[ "${GRR_OWN[$a]}" != true ]] || { [[ -n "${IT_FILE[${GRR_ID[$a]}]:-}" ]] || _ilint "$rel" 1 ref error "blocked_by_ids: $a is no item"; return; }
      [[ "${GRR_TYPE[$a]}" == items ]] || _ilint "$rel" 1 ref error "blocked_by_ids: $a is no item of store ${GRR_STORE[$a]} (a ${GRR_TYPE[$a]})" ;;
    ambiguous) _ilint "$rel" 1 ref warning "blocked_by_ids: $a is in several stores: qualify it, <store id>:$bare (it reads as blocked)" ;;
    nostore) _ilint "$rel" 1 ref warning "blocked_by_ids: $a: store ${a%%:*} is not on this machine (dsm store list): it reads as blocked" ;;
    noprefix) _ilint "$rel" 1 ref error "blocked_by_ids: $a is no item (no store here has the prefix ${bare%-*})" ;;
    *) if [[ -n "${GRR_STORE[$a]:-}" ]]; then _ilint "$rel" 1 ref error "blocked_by_ids: $a is no item of store ${GRR_STORE[$a]}"
       else _ilint "$rel" 1 ref error "blocked_by_ids: $a is no item"
       fi ;;
  esac
}

# The bodies of the units and items (their files, as dsm read them: IM_TREE), [lint: waiting]
# (a Waiting on naming an item blocked_by_ids does not hold), [lint: retired] (done said in an open item's
# body), [lint: decisions] (a unit's D<n>), [lint: needs] (needs: person and its marker agree, on
# open items)
_itm_lint_bodies() {
  local id rel t file ln rest a u
  local -a files=()
  _itm_id_grammar
  local -A open=() needs=() marked=() by=()
  for u in "${UT_IDS[@]}"; do [[ ! -f "$IM_TREE/${UT_FILE[$u]}" ]] || files+=("$IM_TREE/${UT_FILE[$u]}"); done
  for id in "${IT_IDS[@]}"; do
    _itm_closed "${IT_STATE[$id]}" || open["${IT_FILE[$id]}"]=1
    [[ " ${IT_NEEDS[$id]} " != *" person "* ]] || needs["${IT_FILE[$id]}"]=1
    by["${IT_FILE[$id]}"]=" ${IT_BLOCKED_BY[$id]} "
    [[ -n "${B_NEEDS_AT[$id]:-}" ]] && marked["${IT_FILE[$id]}"]=1
    [[ ! -f "$IM_TREE/${IT_FILE[$id]}" ]] || files+=("$IM_TREE/${IT_FILE[$id]}")
  done
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS=$'\t' read -r t file ln rest; do
      rel="${file#"$IM_TREE"/}"
      case "$t" in
        B) [[ -n "${open[$rel]:-}" ]] || continue
           for a in $(grep -oE "$IM_ID_PAT" <<< "$rest"); do
             [[ "${by[$rel]:-}" == *" $a "* ]] || _ilint "$rel" "$ln" waiting warning "Waiting on $a, an item, and blocked_by_ids does not hold it: an item it waits on is in blocked_by_ids"
           done ;;
        R) [[ -n "${open[$rel]:-}" ]] || continue
           _ilint "$rel" "$ln" retired warning "$rest in an open item: done is state (a done part is its own item, or said in words)" ;;
        D) [[ -z "${open[$rel]+x}" && -z "${by[$rel]+x}" ]] || continue
           _itm_lint_decision "$rel" "$ln" "$rest" ;;
      esac
    done < <(awk "$_ITM_AWK_BODIES" "${files[@]}")
  fi
  # needs: person agrees with the marker, on open items
  for rel in "${!open[@]}"; do
    if [[ -n "${needs[$rel]:-}" && -z "${marked[$rel]:-}" ]]; then
      _ilint "$rel" 1 needs warning "needs: person, and no **Needs the person:** line says what the step is"
    elif [[ -z "${needs[$rel]:-}" && -n "${marked[$rel]:-}" ]]; then
      _ilint "$rel" 1 needs warning "**Needs the person:** in the body, and no needs: person"
    fi
  done
}

# The bodies' records (tab-separated) for _itm_lint_bodies: B (a **Waiting on:** marker: its
# text), R (a retired marker), D (a decision heading: n, then supersedes m). Front matter and
# fenced code are not read
# shellcheck disable=SC2016
_ITM_AWK_BODIES='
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
_itm_lint_git() {
  local id
  _itm_store
  $IM_HASPI || return 0
  for id in "${IT_IDS[@]}"; do
    [[ "${IM_CATEGORY[${IT_STATE[$id]:-?}]:-}" == done ]] && (( ${PG_OPEN[$id]:-0} > 0 )) || continue
    _ilint "${IT_FILE[$id]}" 1 unmerged error "state: done, but ${PG_OPEN[$id]} of its commits ($DSM_TRAILER: $id) are on a branch not merged"
  done
}

# Every work rule over the store, into ILINT (rows: file line rule severity message)
_itm_lint() {
  local id u rel v a
  ILINT=()
  _itm_schema
  _itm_load text
  _itm_store
  # units: their own rules, the generated list
  local -a ufiles=()
  for u in "${UT_IDS[@]}"; do [[ ! -r "$IM_TREE/${UT_FILE[$u]}" ]] || ufiles+=("$IM_TREE/${UT_FILE[$u]}"); done
  _itm_unit_currents "${ufiles[@]}"
  for u in "${UT_IDS[@]}"; do
    rel="${UT_FILE[$u]}"
    _itm_lint_unit "$u"
    if [[ -n "${IM_UCUR["$IM_TREE/$rel"]+x}" ]]; then
      _itm_unit_block "$u"; v="$REPLY"
      while [[ "$v" == *$'\n' ]]; do v="${v%$'\n'}"; done
      [[ "${IM_UCUR["$IM_TREE/$rel"]}" == "$v" ]] ||
        _ilint "$rel" 0 items-list warning "its list of items is out of date: dsm document render"
    else
      _ilint "$rel" 0 items-list warning "no generated list of its items: dsm document render"
    fi
  done
  # items: their own rules, the unit and needs they name
  for id in "${IT_IDS[@]}"; do
    rel="${IT_FILE[$id]}"
    _itm_lint_item "$id"
    u="${IT_UNIT[$id]}"
    [[ -z "$u" || -n "${UT_FILE[$u]:-}" ]] || _ilint "$rel" 1 ref error "unit_id: $u is no unit of the store (dsm document list --kind unit)"
    for a in ${IT_NEEDS[$id]}; do
      [[ "$a" == person || -n "${IT_FILE[$a]:-}" ]] || _ilint "$rel" 1 enum error "needs: $a is neither person nor an item"
    done
    # its references to items the schema declares (epic_id, parent_id: by reflection), [lint:
    # ref], a same-kind chain back to it [lint: cycle]
    for a in ${IT_LINKS[$id]:-}; do
      [[ -n "${IM_REF[${a%%=*}]+x}" ]] || continue
      _itm_ref_check "$id" "${IT_KIND[$id]}" "${a%%=*}" "${a#*=}" && continue
      if [[ "$IM_REF_WHY" == "a cycle"* ]]; then _ilint "$rel" 1 cycle error "${a%%=*}: $IM_REF_WHY"
      else _ilint "$rel" 1 ref error "${a%%=*}: $IM_REF_WHY"
      fi
    done
  done
  # what Quire's declarations derive (crag Q2, Q5), [lint: inherit] and [lint: rollup], warnings
  _itm_lint_derived
  # the store's model (its quire.yml's item.validates), [lint: validates]: each item that breaks a
  # rule, a fail naming it
  _itm_lint_validates
  # the graph of blocked_by_ids: (graph.sh): the entries of other stores resolved at once, [lint: ref],
  # [lint: cycle], [lint: blocked-by]
  _gr_derive
  for id in "${IT_IDS[@]}"; do
    for a in ${IT_BLOCKED_BY[$id]}; do
      [[ -n "${IT_FILE[$a]:-}" ]] || _itm_lint_blocked_by_ref "${IT_FILE[$id]}" "$a"
    done
  done
  _gr_lint
  # the feature catalogs, tags with a meaning
  _itm_lint_catalogs
  _itm_lint_tags
  _itm_lint_schema
  _itm_lint_bodies
  _itm_lint_git
}

# ILINT's rows as the validate group's (anfs_finding), sorted by file and line: THING and file= the
# file (the store's path), line= its line (none for 0), STATUS fail for an error, warn for a
# warning, ok for an info; fix= the command that puts it right, where one does. 1 when a row is
# not ok
_itm_findings() {
  local file ln rule sev msg st fix bad=0
  local -a at
  (( ${#ILINT[@]} )) || return 0
  while IFS="$US" read -r file ln rule sev msg; do
    at=(file="$file") fix=""
    [[ "$ln" == 0 || -z "$ln" ]] || at+=(line="$ln")
    case "$sev" in
      error) st=fail bad=1 ;;
      warning) st=warn bad=1 ;;
      *) st=ok ;;
    esac
    [[ "$rule" != items-list ]] || fix="dsm document render"
    anfs_finding "$file" "$rule" "$st" "$msg" "${at[@]}" ${fix:+fix="$fix"}
  done < <(printf '%s\n' "${ILINT[@]}" | LC_ALL=C sort -t"$US" -k1,1 -k2,2n)
  return "$bad"
}

# wim validate [dir] (the validate group's default): every work rule over the store, a row
# per finding; a clean one, an ok row of its counts
_itm_validate_store() {
  (( $# <= 1 )) || cli_usage_err "validate: one store (a directory), or --store or --space"
  _itm_source "${1:-}"
  _itm_lint
  # the store's row: its directory (a store with no records: the one named, else this one)
  _itm_findings && anfs_finding "$(anfs_display "${IM_SRC:-${1:-$PWD}}")" store ok "clean (${#UT_IDS[@]} units, ${#IT_IDS[@]} items)"
  return 0
}

# The front matter of files <file>... (absolute; those with none, or one never closed, said into
# IM_NODOC and IM_OPEN: their rel) as dsm record list's JSON rows (type: items for an item's front
# matter, type: item; units for a unit's, type: document and kind: unit, or Quire 2's type: unit;
# any other file left out: a store's records are in one directory, FORMAT.md 1), relative to
# <root>, into the file REPLY names
_itm_files_json() {
  local root="$1" f rel fm t first
  shift
  _itm_id_grammar
  _itm_tmpdir
  local out="$IM_TMP/files.$RANDOM.json"
  IM_NODOC=() IM_OPEN=()
  {
    printf '['
    first=true
    for f in "$@"; do
      rel="${f#"$root"/}"
      if ! IFS= read -r t < "$f" || [[ ! "$t" =~ ^---[[:space:]]*$ ]]; then IM_NODOC+=("$rel"); continue; fi
      awk 'NR > 1 && /^(---|\.\.\.)[ \t]*$/ { found = 1; exit } END { exit !found }' "$f" || { IM_OPEN+=("$rel"); continue; }
      fm=$(yq --front-matter=extract -o=json -I0 '.' "$f" 2>/dev/null) || fm=null
      [[ "$fm" == \{* ]] || fm='{}'
      t=$(jq -r 'if .type == "item" or .type == null then "items" elif (.type == "document" and .kind == "unit") or .type == "unit" then "units" else "" end' <<< "$fm")
      [[ -n "$t" ]] || continue
      $first || printf ','
      first=false
      jq -c --arg t "$t" --arg rel "$rel" --arg path "$f" --arg idp "$IM_ID_PAT" --argjson fm "$fm" -n '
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
# matter, type, id, title, kind, state, objective, fields: _itm_lint_item, _itm_lint_unit), so a
# commit's check reads only what it commits. What needs the store (a unit or item named, the
# prefix, the graph, git, the lists) is validate's. A ref is a file (an item's or a unit's:
# its store the directory above) or an id or unit of the current directory's store; none: every
# one of it. An attachment or sidecar given is not one: left out
_itm_validate_records() {
  local noun="$1" dir ref f root rel base stem what="its front matter, type, id, title, kind, state and fields"
  local IM_LINT_IDS=1
  shift
  _itm_kinds
  dir="$IM_IDIR"
  [[ "$noun" == item ]] || { dir="$IM_UDIR" what="its front matter, type, id, objective, state and fields"; }
  local -A files=()
  local -a roots=()
  if (( $# == 0 )); then
    _itm_source ""
    _itm_load
    _itm_lint_records "$noun" "$what" "$IM_SRC"
    return 0
  fi
  for ref in "$@"; do
    if [[ -f "$ref" ]]; then
      f=$(cd -P "$(dirname "$ref")" && pwd -P)/${ref##*/}
      base="${f##*/}" stem="${base%.md}"
      [[ "$base" == *.md && "$stem" != *.* ]] || continue
      [[ "${f%/*}" == */"$dir" ]] || cli_usage_err "validate $noun: $ref is not in a store's $dir/"
      # a record of the other kind (both in records/): the other validate's
      _itm_is_noun "$f" "$noun" || continue
      root="${f%/"$dir"/*}"
    else
      [[ -n "${IM_LOADED:-}" ]] || { _itm_source ""; _itm_load; }
      _itm_find "$ref" && [[ "$FOUND" == "$noun" ]] ||
        anfs_fail_next "$EX_NOTFOUND" "dsm item list" "$ref: no $noun in $(anfs_display "$IM_SRC")"
      root="$IM_SRC"
      if [[ "$noun" == item ]]; then f="$IM_SRC/${IT_FILE[$REPLY]}"; else f="$IM_SRC/${UT_FILE[$REPLY]}"; fi
    fi
    [[ -n "${files[$root]+x}" ]] || roots+=("$root")
    files[$root]+="$f$US"
  done
  local -a these
  for root in "${roots[@]}"; do
    IFS="$US" read -ra these <<< "${files[$root]}"
    (( ${#these[@]} )) || continue
    _itm_files_json "$root" "${these[@]}"
    _itm_eval_records "$REPLY" false
    _itm_lint_records "$noun" "$what" "$root" "${these[@]}"
  done
  return 0
}

# 0 when file <f>'s front matter is of <noun> (item: type: item, or none: an item's error; unit: type: document, kind:
# unit, or Quire 2's type: unit)
_itm_is_noun() {
  local t k
  t=$(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1 && /^type:/ { sub(/^type:[ \t]*/, ""); gsub(/["\047]/, ""); print; exit }' "$1")
  k=$(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1 && /^kind:/ { sub(/^kind:[ \t]*/, ""); gsub(/["\047]/, ""); print; exit }' "$1")
  if [[ "$2" == item ]]; then [[ "$t" == item || -z "$t" ]]; else [[ "$t" == unit || ( "$t" == document && "$k" == unit ) ]]; fi
}

# The loaded records' own rules (item|unit validate's), their rows; each file's ok row when it had
# no finding. <files>: the files given (absolute; else every record's)
_itm_lint_records() {
  local noun="$1" what="$2" root="$3" ref rel
  shift 3
  ILINT=() _IM_PREFIX=""
  for rel in "${IM_NODOC[@]}"; do
    _ilint "$rel" 1 frontmatter error "no front matter: the file opens with --- and its fields"
  done
  for rel in "${IM_OPEN[@]}"; do
    _ilint "$rel" 1 frontmatter error "the front matter never closes (no second ---)"
  done
  local -a rels=()
  if [[ "$noun" == item ]]; then
    # the store's values (its quire.yml): the store's root (a staged tree's: the repository's)
    if (( ${#IT_IDS[@]} )); then
      if [[ -z "${IM_SRC:-}" || "$IM_SRC" != "${ANFS_VALIDATE_REAL:-$root}" ]]; then
        IM_SRC="${ANFS_VALIDATE_REAL:-$root}" IM_KINDS=""
      fi
      _itm_schema
    fi
    for ref in "${IT_IDS[@]}"; do _itm_lint_item "$ref"; rels+=("${IT_FILE[$ref]}"); done
  else
    for ref in "${UT_IDS[@]}"; do _itm_lint_unit "$ref"; rels+=("${UT_FILE[$ref]}"); done
  fi
  rels+=("${IM_NODOC[@]}" "${IM_OPEN[@]}")
  _itm_findings || true
  for rel in "${rels[@]}"; do
    [[ " ${ILINT[*]} " == *"$rel$US"* ]] || anfs_finding "$rel" "$noun" ok "$what" file="$rel"
  done
  IM_NODOC=() IM_OPEN=()
}
