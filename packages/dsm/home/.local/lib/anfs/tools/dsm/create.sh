#!/usr/bin/env bash
# dsm store create <space> [<repo>] (judge, anfs-836z7 Q3, Q7, Q8; spigot, 43zj1tmiuo Q3, Q8,
# Q14): a space's document store made. Its repository declared through wsm (wsm repo create: the
# entry in the space's space.yml, its clone, an empty repository on main), unless the space has it
# already (a repository of the space that is no store yet is made one in place); in it what makes a
# directory a store (FORMAT.md 1): store.yml (its id, the engine's; its format, 5; its prefix when
# one is given or the space's name is one; its schemas: anfs/unit, beret Q5, and --schemas'),
# index.md (OKF's bundle: its fields and license),
# GLOSSARY.md (its developers' glossary) and records/, one commit; then the space's dsm block
# names it (wsm section set: wsm alone writes space.yml, judge Q5). Its remote is named by its id,
# store-<id>, on the space's source's host and owner (--url another); nothing is sent to it.
# Sourced by dsm for store create only.

# The remote a new store is given: the space's source's (its space.yml's clone's origin) host and
# owner, the name store-<id> (<origin> <id>), into REPLY; 1 when the origin is no URL of a host and
# an owner
_sc_url() {
  local o="$1" id="$2" base
  case "$o" in
    *://*) base="${o%/*}" ;;              # https://host/owner/name(.git), ssh://git@host/owner/name
    *:*/*) base="${o%/*}" ;;              # git@host:owner/name(.git)
    *:*) base="${o%%:*}:${o#*:}"; base="${base%/*}" ;;
    *) return 1 ;;
  esac
  [[ -n "$base" && "$base" != "$o" ]] || return 1
  [[ "$base" == *://*/* || ( "$base" != *://* && "$base" == *:* ) ]] || return 1
  REPLY="$base/store-$id.git"
}

_sc_cmd() {
  local space="$1" repo="${2:-store}" url="${CLI_OPT[url]:-}" dry=${CLI_OPT[dry-run]:-false}
  local license="${CLI_OPT[license]:-proprietary}" prefix="${CLI_OPT[prefix]:-}"
  local row spdir file block docs d id gid origin srcdir existing=false i
  [[ "$repo" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || cli_usage_err "'$repo' is not a repository's name (letters, digits, . _ -)"
  [[ "$repo" != "$DSM_RECORDS_DIR" ]] || cli_usage_err "$repo: records is the name of a store's records' directory (FORMAT.md 1)"
  [[ -z "$prefix" || "$prefix" =~ ^$DSM_PREFIX_PAT$ ]] ||
    cli_usage_err "--prefix $prefix: not a store prefix (lowercase letters and digits, a letter first, at most $DSM_ID_PREFIX_MAX, never $DSM_ID_LEN)"
  command -v wsm >/dev/null 2>&1 || anfs_fail_next 69 "ppm install anfs/wsm" "wsm is not installed: it declares the store's repository and writes the space's dsm block"
  # the space, as wsm ls says it: its directory, its space.yml and its dsm block
  _dsm_ls
  row=$(jq -c --arg s "$space" '[.[] | select(.space == $s or .id == $s)][0] // empty' <<< "$REPLY")
  [[ -n "$row" ]] || anfs_fail_next "$EX_NOSTORE" "wsm ls" "no space $space (wsm ls)"
  space=$(jq -r '.space' <<< "$row")
  spdir=$(jq -r '.dir // empty' <<< "$row") file=$(jq -r '.file // empty' <<< "$row")
  [[ -n "$spdir" && -d "$spdir" ]] || anfs_fail_next "$EX_NOSTORE" "wsm install $space" "$space is not installed here: its store's clone would be made in it"
  [[ -n "$file" ]] || file="$spdir/space.yml"
  block=$(jq -c '.sections.dsm // {}' <<< "$row")
  [[ "$block" != null ]] || block='{}'
  docs=$(jq -r '.stores.docs // empty | if type == "string" then . else tojson end' <<< "$block")
  [[ -z "$docs" || "$docs" == "$repo" ]] ||
    anfs_fail_next 73 "dsm store show --space $space" "$space has a document store already: $docs (its dsm block's stores.docs)"
  d="$spdir/$repo"
  if [[ -e "$d" || -L "$d" ]]; then
    # a repository the space has, no store yet: made one in place
    [[ ! -f "$d/$DSM_STORE_FILE" ]] || anfs_fail_next 73 "dsm store show --space $space" "$(anfs_display "$d") is a store already ($DSM_STORE_FILE)"
    [[ ! -f "$d/$DSM_OLD_FILE" ]] || anfs_fail_next 73 "dsm migrate --to 4 $(anfs_display "$d")" "$(anfs_display "$d") is a store before format 4 ($DSM_OLD_FILE): migrate it"
    git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || anfs_fail 1 "$(anfs_display "$d") is there and is no git repository"
    i=$(wsm repo list --json </dev/null 2>/dev/null | jq -r --arg s "$space" --arg p "$repo" '[.[] | select(.space == $s and .path == $p)] | length' 2>/dev/null)
    [[ "${i:-0}" -gt 0 ]] || anfs_fail_next 1 "wsm repo list" "$(anfs_display "$d") is no repository of $space (wsm repo list): give another name, or declare it"
    [[ -z "$(git -C "$d" status --porcelain 2>/dev/null)" ]] || anfs_fail 1 "$(anfs_display "$d") has changes not committed: commit or put them aside first"
    [[ -z "$url" ]] || anfs_fail 2 "--url: $space/$repo is there already, its remote its own"
    existing=true
  fi
  # its id, the engine's (FORMAT.md 2.4), no store's here; then its glossary's (no other's)
  _stores_load
  local -a try=()
  read -ra try <<< "${_DSM_ID_TRY:-}"
  FMT_SRC="$d"
  while :; do
    _fmt_new_id; id="$REPLY"
    [[ ${#try[@]} -eq 0 ]] || { try=("${try[@]:1}"); _DSM_ID_TRY="${try[*]}"; }
    for i in "${!P_NAME[@]}"; do [[ "${P_STORE[$i]:-}" != "$id" ]] || continue 2; done
    break
  done
  while :; do
    _fmt_new_id; gid="$REPLY"
    [[ ${#try[@]} -eq 0 ]] || { try=("${try[@]:1}"); _DSM_ID_TRY="${try[*]}"; }
    [[ "$gid" == "$id" ]] || break
  done
  # its remote: the space's source's host and owner, store-<id>
  if ! $existing && [[ -z "$url" ]]; then
    # (its space.yml: in its source, linked into the spaces tree, anfs-mtsyn)
    srcdir=$(dirname -- "$(readlink -f -- "$file" 2>/dev/null || printf '%s' "$file")")
    origin=$(git -C "$srcdir" remote get-url origin 2>/dev/null) || origin=""
    _sc_url "$origin" "$id" ||
      anfs_fail_next 2 "dsm store create $space $repo --url <its remote>" "$space's source has no remote to name the store's from (${origin:-no origin}): give --url"
    url="$REPLY"
  fi
  # its prefix: --prefix, else the space's name when it is one (a store is named by its prefix)
  if [[ -z "$prefix" ]]; then
    prefix="${space##*/}" prefix="${prefix,,}"
    [[ "$prefix" =~ ^$DSM_PREFIX_PAT$ ]] || prefix=""
  fi
  # its schemas (beret Q5): anfs/unit, and --schemas' (a comma list), each found in the catalog
  # with what it needs before anything is written; the core is every store's, never named
  local a x
  local -a schemas=("${SCH_DEFAULT[@]}")
  local list="${CLI_OPT[schemas]:-}"
  for a in ${list//,/ }; do
    for x in "${SCH_CORE[@]}"; do [[ "$x" != "$a" ]] || continue 2; done
    _sch_find "$a" || anfs_fail_next 1 "dsm schema list" "--schemas: $SCH_WHY"
    _sch_resolve "$a" || anfs_fail 1 "--schemas: $a: $SCH_WHY"
    [[ " ${schemas[*]} " == *" $a "* ]] || schemas+=("$a")
  done
  local value
  value=$(jq -c --arg r "$repo" '.stores = ((.stores // {}) + {docs: $r})' <<< "$block")
  if $dry; then
    if $existing; then anfs_item "$space/$repo" "would write" "made a store in place ($(anfs_display "$d"))"
    else anfs_item "$space/$repo" "would write" "wsm repo create $space $repo --url $url --commit"; fi
    anfs_item "$repo/$DSM_STORE_FILE" "would write" "id: $id${prefix:+, prefix: $prefix}, format: \"5\", schemas: ${schemas[*]}"
    anfs_item "$repo/index.md" "would write" "OKF's bundle: okf_version, title, description, license: $license"
    anfs_item "$repo/GLOSSARY.md" "would write" "the developers' glossary (id: $gid)"
    anfs_item "$repo/$DSM_RECORDS_DIR/" "would write" "every record's directory"
    anfs_item "$space" "would write" "wsm section set $space dsm --value $value --commit"
    if anfs_json_on; then anfs_result space "$space" repo "$repo" id "$id" url "${url:-}" dir "$d" existing? "$existing"; fi
    anfs_summary "would make $space's document store $repo ($id)"
    return 0
  fi
  # the repository: declared, its clone made (wsm's)
  if ! $existing; then
    wsm repo create "$space" "$repo" --url "$url" --commit </dev/null >&2 ||
      anfs_fail 1 "wsm repo create $space $repo failed: nothing of the store written"
    git -C "$d" rev-parse --git-dir >/dev/null 2>&1 ||
      anfs_fail_next 1 "wsm repo list" "wsm repo create made no clone at $(anfs_display "$d")"
  fi
  # what makes it a store
  local title="$space: its document store"
  {
    printf '# The document store'"'"'s id and its own settings (dsm, FORMAT.md 2.6)\n'
    printf 'id: %s\n' "$id"
    [[ -z "$prefix" ]] || printf 'prefix: %s\n' "$prefix"
    printf 'format: "5"\n'
    printf '# the schemas of its records, each with its declarations over it (dsm schema add; FORMAT.md 2.6.1)\n'
  } > "$d/$DSM_STORE_FILE" || anfs_fail 1 "cannot write $(anfs_display "$d/$DSM_STORE_FILE")"
  _sch_store_write "$d/$DSM_STORE_FILE" "${schemas[@]}" || anfs_fail 1 "cannot write $(anfs_display "$d/$DSM_STORE_FILE")"
  T="$title" L="$license" S="$space" yq -n '.okf_version = "0.3" | .title = strenv(T)
    | .description = "The records (items, units, questions, notices) and documents of " + strenv(S) + ", as dsm keeps them (FORMAT.md)."
    | .license = strenv(L)' > "$d/index.tmp" || anfs_fail 1 "cannot write $(anfs_display "$d/index.md")"
  { printf -- '---\n'; cat -- "$d/index.tmp"; printf -- '---\n\n# %s\n\nThe records (items, units, questions, notices) and documents of %s, as dsm keeps them\n(FORMAT.md). Its lists are dsm'"'"'s and wim'"'"'s (`dsm list`, `wim list`).\n' "$title" "$space"; } > "$d/index.md"
  rm -f -- "$d/index.tmp"
  [[ -f "$d/GLOSSARY.md" ]] || printf -- '---\ntype: document\nkind: glossary\nid: %s\nname: glossary\ntitle: "%s: the glossary"\ndescription: "The developers'"'"' words for %s, one per concept (FORMAT.md 2.13)"\n---\n\n# Glossary\n\nThe words of %s'"'"'s work, one per concept, with where each was settled.\n' \
    "$gid" "$space" "$space" "$space" > "$d/GLOSSARY.md"
  mkdir -p -- "$d/$DSM_RECORDS_DIR" && : > "$d/$DSM_RECORDS_DIR/.keep" || anfs_fail 1 "cannot make $(anfs_display "$d/$DSM_RECORDS_DIR")"
  git -C "$d" add -- "$DSM_STORE_FILE" index.md GLOSSARY.md "$DSM_RECORDS_DIR/.keep" || anfs_fail 1 "git add failed in $(anfs_display "$d")"
  local -a args=(-q -m "dsm store create: $space's document store ($DSM_STORE_FILE, index.md, GLOSSARY.md, $DSM_RECORDS_DIR/)")
  local tr; tr=$(_sc_trailers)
  [[ -z "$tr" ]] || args+=(-m "$tr")
  git -C "$d" commit "${args[@]}" -- "$DSM_STORE_FILE" index.md GLOSSARY.md "$DSM_RECORDS_DIR/.keep" ||
    anfs_fail 1 "git commit failed in $(anfs_display "$d")"
  anfs_item "$(anfs_display "$d")" committed "$(git -C "$d" log -1 --format='%h %s' | cut -c1-80)"
  # the space names it: its dsm block's stores.docs (wsm writes space.yml)
  wsm section set "$space" dsm --value "$value" --commit </dev/null >&2 ||
    anfs_fail_next 1 "wsm section set $space dsm --value '$value' --commit" "the store is made; $space's dsm block could not be set: set it"
  rm -f -- "$ANFS_DSM_CACHE_HOME/stores.tsv"
  if anfs_json_on; then anfs_result space "$space" repo "$repo" id "$id" url "${url:-}" dir "$d" existing? "$existing"; fi
  anfs_summary "made $space's document store $repo ($id) at $(anfs_display "$d")"
  if $existing; then anfs_next "dsm validate $(anfs_display "$d")"
  else anfs_next "make its remote ($url), then git -C $(anfs_display "$d") push -u origin main"
  fi
}

# The commit's trailers: --item's (Dsm-Item:) and --trailer's, one a line
_sc_trailers() {
  local t
  while IFS= read -r t; do [[ -z "$t" ]] || printf '%s: %s\n' "$DSM_TRAILER" "$t"; done <<< "${CLI_OPT[item]:-}"
  while IFS= read -r t; do [[ -z "$t" ]] || printf '%s\n' "$t"; done <<< "${CLI_OPT[trailer]:-}"
}
