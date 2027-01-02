#!/usr/bin/env bash
# vrm: a release resource, its parts' checkouts, the docs store, the clock and the state of a
# release under way. Sourced by vrm (~/.local/bin/vrm) after lib/anfs's paths, log, cli, table,
# files, sources, resolve and resource; functions only, the bash floor.
#
# A release is a source's releases/<name>/release.yml (data only: the resource standard, core
# AGENTS.md): its version, its parts in order, its notes, its gate, its steps. A part is a repo,
# found here by its remote's address (the last two segments of its URL: owner/name), among the
# sources' checkouts, the docs store's repos and ANFS_VRM_CHECKOUTS's.
#
# The state of the release under way is one JSON file, $ANFS_VRM_STATE_HOME/<release>/current.json:
# what cut found (the window, each part's checkout and commits), the gate's outcome and every
# step's (stage, part, step, outcome, detail, at), so a stopped freeze resumes where it stopped.
# record moves it to <version>.json beside it.

VR_KIND=releases
VR_MARKER=release.yml
anfs_res_type "$VR_KIND" "$VR_MARKER" vrm release

# --- The clock --------------------------------------------------------------------------------

# Now as epoch seconds into REPLY (_VRM_NOW in tests)
_vr_now() { REPLY="${_VRM_NOW:-$EPOCHSECONDS}"; }

# <epoch> as ISO 8601 with the local offset into REPLY
_vr_iso() {
  local z
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S%z)T' "$1"
  z="${REPLY: -5}"
  REPLY="${REPLY%?????}${z:0:3}:${z:3:2}"
}

# --- The resource ---------------------------------------------------------------------------

# Release <name> (or <source>/<name>) into VR_NAME, VR_SRC, VR_DIR, VR_FILE, VR_JSON (the file as
# JSON); fails with the reason when no source has it, or it is not a valid resource
_vr_def() {
  anfs_res_parse "$VR_KIND" "$1" || anfs_fail_next 1 "vrm release definition list" "${_ANFS_RES_ERR:-no release '$1'}"
  [[ "$ANFS_RES_HOW" == link ]] || anfs_fail_next 1 "vrm release definition list" "$1: a release is a source's (releases/<name>/release.yml), not an address"
  VR_NAME="$ANFS_RES_NAME" VR_SRC="$ANFS_RES_SRC" VR_DIR="$ANFS_RES_DIR" VR_FILE="$ANFS_RES_DIR/$VR_MARKER"
  VR_SHADOWED="$_ANFS_RES_SHADOWED"
  VR_JSON=$(yq -o=json -I=0 '. // {}' "$VR_FILE" 2>/dev/null) || anfs_fail 1 "$(anfs_display "$VR_FILE"): not YAML"
  _vr_check "$VR_JSON" || anfs_fail 1 "$(anfs_display "$VR_FILE"): $REPLY (vrm help releases)"
}

# A resource's JSON is valid, else 1 with REPLY why
_vr_check() {
  REPLY=$(jq -r '
    def str: type == "string" and length > 0;
    if type != "object" then "not a map"
    elif (.parts | type) != "array" or (.parts | length) == 0 then "parts: is a list of {name, repo}, in order"
    elif any(.parts[]; type != "object" or (.name | str | not) or (.repo | str | not)) then "every part has a name and a repo (owner/name)"
    elif (.parts | map(.name) | unique | length) != (.parts | length) then "a part name is given twice"
    elif any(.parts[]; .repo | test("^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$") | not) then "a part'\''s repo is owner/name"
    elif any(.parts[]; has("pins") and (.pins | type) != "array") then "a part'\''s pins: is a list of files"
    elif any(.parts[]; has("version_file") and ((.version_file | str | not) or (.version_file | test("^/|(^|/)\\.\\.(/|$)|\\s")))) then "a part'\''s version_file: is a path in its repo (relative, no .., no spaces): the file that carries the release'\''s version"
    elif any(.parts[]; has("versions") and ((.versions | type) != "string" or (.versions | IN("release", "own") | not))) then "a part'\''s versions: is release (the default: freeze sets its resources to the release'\''s version) or own (tagged with the release, its resources keep their own versions)"
    elif any(.parts[]; .versions == "own" and has("version_file")) then "a part with versions: own has no version_file: (its resources keep their own versions)"
    elif any(.parts[]; has("releases_to") and ((.releases_to | type) != "object" or (.releases_to.sums | str | not))) then "a part'\''s releases_to: is {sums: <the URL its SHA256SUMS appears at, {web} {tag} {version} in it>}"
    elif any(.parts[]; has("formula") and ((.formula | type) != "object" or (.formula.repo | str | not) or ((.formula.file | str) or ((.formula.file | type) == "array" and (.formula.file | length) > 0 and all(.formula.file[]; str and (test("\\s") | not))) | not) or (.formula.url | str | not))) then "a part'\''s formula: is {repo: <the tap, owner/name>, file: <the formula in it, or a list of them>, url: <its tag'\''s tarball, {web} {tag} {version} in it>}"
    elif any(.parts[]; has("formula") and (.formula.file | type) == "string" and (.formula.file | test("\\s"))) then "a part'\''s formula.file has no spaces"
    elif any(.parts[]; has("formula") and (.formula.repo | test("^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$") | not)) then "a part'\''s formula.repo is owner/name"
    elif any(.parts[]; has("check") and (.check | str | not)) then "a part'\''s check: is the command the gate runs in its checkout (its exit fails the gate)"
    elif any(.parts[]; has("ci") and (.ci | IN("required", "optional") | not)) then "a part'\''s ci: is required (no CI run found at the cut stops the freeze) or optional (the default)"
    elif has("notes") and (.notes | type) == "object" and (.notes | has("items")) and (.notes.items | IN("all", "public") | not) then "notes.items: is public (the default: published notes hold only items tagged public) or all (every item of the release: a public store'\''s)"
    elif has("version") and ((.version | tostring) | test("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?$") | not) then "version: is X.Y.Z, or X.Y.Z-dev.N"
    elif has("notes") and (.notes | type) != "object" then "notes: is {report, publish, part}"
    elif has("gate") and ((.gate.waits // "blocking") | IN("none", "blocking", "all") | not) then "gate.waits: is none, blocking or all"
    elif has("perf") and ((.perf | type) != "object" or any(.perf | to_entries[]; (.key | IN("warn", "fail", "floor") | not) or (.value | type) != "number" or .value < 0)) then "perf: is {warn: <percent>, fail: <percent>, floor: <ms>} (each optional: 20, 100, 10)"
    elif has("steps") and (.steps | type) != "object" then "steps: is {gate: [...], freeze: [...], act: [...], record: [...]}"
    else "" end' <<< "$1")
  [[ -z "$REPLY" ]]
}

# The parts of VR_JSON into the VP_* arrays, in order: _NAME, _REPO, _REMOTE (origin), _BRANCH
# (empty: the remote's default), _SUMS (releases_to.sums: the URL template; empty when the part
# releases nothing), _PINS (space-separated) and _VFILE (version_file: the file in its repo that
# carries the release's version, one line, which freeze sets with the resources; empty
# when none), _VERS (versions: release, the default, or own: the part is tagged with the
# release and its resources keep their own versions, no versions step), _CHECK (check: the command
# the gate runs in its checkout; empty when none), _CI (ci: required, no CI run found a failure,
# or optional, the default); the formula a part's release updates (formula:,
# empty when none) into VP_FREPO (the tap, owner/name), _FFILE (its formulas, space-separated: one
# release sets each to the same tarball, anfs-k61py's anfs-core and anfs), _FURL (the tarball's template),
# _FREMOTE (origin), _FBRANCH (empty: the remote's default) and _FDIR (its checkout, found later)
_vr_parts() {
  local n r rm b pu pf fr ff fu frm fb vf vs ck ci
  VP_NAME=() VP_REPO=() VP_REMOTE=() VP_BRANCH=() VP_SUMS=() VP_PINS=() VP_VFILE=() VP_VERS=() VP_DIR=()
  VP_FREPO=() VP_FFILE=() VP_FURL=() VP_FREMOTE=() VP_FBRANCH=() VP_FDIR=() VP_CHECK=() VP_CI=()
  # 0x1f, not a tab: read folds empty tab-separated fields away; a check's newlines kept as 0x1e
  while IFS=$'\x1f' read -r n r rm b pu pf fr ff fu frm fb vf vs ck ci; do
    VP_NAME+=("$n") VP_REPO+=("$r") VP_REMOTE+=("${rm:-origin}") VP_BRANCH+=("$b")
    VP_SUMS+=("$pu") VP_PINS+=("$pf") VP_VFILE+=("$vf") VP_VERS+=("${vs:-release}") VP_DIR+=("")
    VP_FREPO+=("$fr") VP_FFILE+=("$ff") VP_FURL+=("$fu") VP_FREMOTE+=("${frm:-origin}") VP_FBRANCH+=("$fb") VP_FDIR+=("")
    VP_CHECK+=("${ck//$'\x1e'/$'\n'}") VP_CI+=("${ci:-optional}")
  done < <(jq -r '.parts[] | [.name, .repo, (.remote // ""), (.branch // ""), (.releases_to.sums // ""),
      ((.pins // []) | join(" ")), (.formula.repo // ""), ([.formula.file // empty] | flatten | join(" ")), (.formula.url // ""),
      (.formula.remote // ""), (.formula.branch // ""), (.version_file // ""), (.versions // ""),
      ((.check // "") | gsub("\n"; "\u001e")), (.ci // "")] | join("\u001f")' <<< "$VR_JSON")
}

# The index of part <name> into REPLY; 1 when there is none
_vr_part_index() {
  local i
  for i in "${!VP_NAME[@]}"; do [[ "${VP_NAME[$i]}" != "$1" ]] || { REPLY="$i"; return 0; }; done
  return 1
}

# The resource's settings with their defaults, into VR_TAG (the tag's form, {version} in it),
# VR_NOTES_REPORT, VR_NOTES_PUBLISH, VR_NOTES_PART, VR_NOTES_ITEMS, VR_WAITS
_vr_settings() {
  local last="${VP_NAME[${#VP_NAME[@]}-1]}"
  VR_TAG=$(jq -r '.tag // "v{version}"' <<< "$VR_JSON")
  VR_NOTES_REPORT=$(jq -r '.notes.report // "release-notes"' <<< "$VR_JSON")
  VR_NOTES_PUBLISH=$(jq -r '.notes.publish // ""' <<< "$VR_JSON")
  VR_NOTES_PART=$(jq -r --arg l "$last" '.notes.part // $l' <<< "$VR_JSON")
  # which items published notes may hold (anfs-5a2ey): public (only those tagged public) or all
  VR_NOTES_ITEMS=$(jq -r '.notes.items // "public"' <<< "$VR_JSON")
  VR_WAITS=$(jq -r '.gate.waits // "blocking"' <<< "$VR_JSON")
  VR_PERF=$(jq -r 'has("perf")' <<< "$VR_JSON")
  VR_PERF_WARN=$(jq -r '.perf.warn // 20' <<< "$VR_JSON")
  VR_PERF_FAIL=$(jq -r '.perf.fail // 100' <<< "$VR_JSON")
  VR_PERF_FLOOR=$(jq -r '.perf.floor // 10' <<< "$VR_JSON")
}

# --- The performance history (anfs-vez6n) -----------------------------------------------------
#
# perf.tsv beside the resource (releases/<name>/perf.tsv, vrm's: package.yml keeps it): one row a
# release, benchmark and size, "release date host benchmark size ms" tab-separated under a header
# of those words; # lines are notes (the baseline's). Appended by each release's freeze (its perf
# step), never rewritten, so any two releases compare. The rows are lib/anfs/bench.sh's set
# (anfs tool bench runs it by hand), measured by the gate.

# The rows of history <file>, header and notes left out: release TAB date TAB host TAB benchmark
# TAB size TAB ms, in the file's order
_vr_perf_rows() {
  [[ -f "$1" ]] || return 0
  awk -F'\t' '!/^#/ && $1 != "release" && NF >= 6' "$1"
}

# The last release in history <file> with rows of <host> (any host when empty), but <version>'s,
# into REPLY (empty: none)
_vr_perf_last() {
  REPLY=$(_vr_perf_rows "$1" | awk -F'\t' -v h="${2:-}" -v n="${3:-}" '(h == "" || $3 == h) && $1 != n { r = $1 } END { print r }')
}

# The tag of <version> into REPLY
_vr_tag() { REPLY="${VR_TAG//\{version\}/$1}"; }

# --- Where a part releases to --------------------------------------------------------------------

# The web address of a git remote <url> into REPLY: https://<host>/<path>, from the ssh forms
# (git@host:path, ssh://[user@]host[:port]/path) and the http(s) and git:// ones, its user and
# port and .git dropped. 1 when it has none (a path, file://). Nothing here names a forge
_vr_web_of() {
  local u="$1" host path
  case "$u" in
    ssh://* | git+ssh://* | git://* | http://* | https://*)
      u="${u#*://}" host="${u%%/*}" path="${u#*/}"
      [[ "$u" == */* && -n "$path" ]] || return 1
      host="${host##*@}" host="${host%%:*}" ;;
    *://* | [/.~]*) return 1 ;;
    *:*)
      host="${u%%:*}" path="${u#*:}" host="${host##*@}" ;;
    *) return 1 ;;
  esac
  path="${path%/}" path="${path%.git}" path="${path#/}"
  [[ -n "$host" && -n "$path" ]] || return 1
  REPLY="https://$host/$path"
}

# Where part <i>'s sums appear for <version>: its releases_to.sums with {web}, {tag} and {version}
# filled in, into REPLY. 1 with REPLY why when {web} is in it and the part's remote has no web
# address
_vr_sums_url() { _vr_fill "$1" "$2" "${VP_SUMS[$1]}" releases_to.sums; }

# Where part <i>'s tag tarball is for <version>, for its formula: formula.url filled in, into REPLY
_vr_tarball_url() { _vr_fill "$1" "$2" "${VP_FURL[$1]}" formula.url; }

# Template <t> of part <i> (the field <what>) with {web}, {tag} and {version} of <version> filled
# in, into REPLY; 1 with REPLY why when {web} is in it and the part's remote has no web address
_vr_fill() {
  local i="$1" v="$2" t="$3" what="$4" u web="" tag
  _vr_tag "$v"; tag="$REPLY"
  if [[ "$t" == *"{web}"* ]]; then
    u=$(git -C "${VP_DIR[$i]}" remote get-url "${VP_REMOTE[$i]}" 2>/dev/null) || u=""
    _vr_web_of "$u" || { REPLY="{web}: ${VP_REMOTE[$i]}'s address (${u:-none}) is not a host's (ssh or https): write $what out in full"; return 1; }
    web="$REPLY"
  fi
  t="${t//\{web\}/$web}" t="${t//\{tag\}/$tag}" t="${t//\{version\}/$v}"
  REPLY="$t"
}

# The pins of <file> that part <j> releases (their repo: is the part's), one name a line
_vr_pins_of() { R="${VP_REPO[$2]}" yq -r 'to_entries[] | select(.value.repo == strenv(R)) | .key' "$1" 2>/dev/null || true; }

# --- The plugin seam (anfs-s1gc3 slice 2) --------------------------------------------------------

# A resource's steps: for <stage> (gate, freeze, act, record): plugins run there, by name. Slice
# 1 has no plugin contract: a resource that names one stops the stage, rather than leave a step
# it asked for undone. This is where the contract goes.
_vr_plugin_seam() {
  local stage="$1" named
  named=$(jq -r --arg s "$stage" '(.steps // {})[$s] // [] | if type == "string" then [.] else . end | join(" ")' <<< "$VR_JSON")
  [[ -z "$named" ]] && return 0
  anfs_fail 1 "$VR_NAME: steps.$stage names $named: vrm runs no plugins yet (the plugin contract comes next); take them out to release without them"
}

# --- Parts' checkouts ---------------------------------------------------------------------------

# owner/name of a git URL or path (its last two segments, no .git) into REPLY
_vr_key() {
  local u="${1%/}"
  u="${u%.git}" u="${u//:/\/}"
  REPLY="${u%/*}" REPLY="${REPLY##*/}/${u##*/}"
}

# The directories a part may be checked out in, one a line: the sources' (anfs's lists), the docs
# store's tree and repos (dsm), ANFS_VRM_CHECKOUTS's
_vr_candidates() {
  local i d
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    d=$(gitsrc_dir "${GITSRC_NAMES[$i]}" 2>/dev/null) || continue
    [[ -d "$d" ]] && printf '%s\n' "$d"
  done
  if [[ -n "${VS_JSON:-}" ]]; then jq -r '.source, (.repos // [])[]' <<< "$VS_JSON"; fi
  local IFS=:
  for d in ${ANFS_VRM_CHECKOUTS:-}; do
    [[ "$d" != "~/"* ]] || d="$HOME/${d#\~/}"
    [[ -d "$d" ]] && printf '%s\n' "$d"
  done
}

# Each part's checkout into VP_DIR (its top), and its branch into VP_BRANCH when the resource
# gives none: the remote's HEAD, else main; the same for the tap of a part's formula (VP_FDIR,
# VP_FBRANCH). A part or tap found nowhere: its directory empty, 1 at the end
_vr_locate() {
  local i d u top miss=0
  local -A seen=() at=() fat=()
  while IFS= read -r d <&3; do
    [[ -n "$d" && -z "${seen[$d]:-}" ]] || continue
    seen[$d]=1
    top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || continue
    for i in "${!VP_NAME[@]}"; do
      if [[ -z "${at[$i]:-}" ]] && u=$(git -C "$top" remote get-url "${VP_REMOTE[$i]}" 2>/dev/null); then
        _vr_key "$u"
        if [[ "$REPLY" == "${VP_REPO[$i]}" ]]; then at[$i]=1; VP_DIR[$i]=$(cd -P "$top" && pwd -P); fi
      fi
      if [[ -n "${VP_FREPO[$i]}" && -z "${fat[$i]:-}" ]] && u=$(git -C "$top" remote get-url "${VP_FREMOTE[$i]}" 2>/dev/null); then
        _vr_key "$u"
        if [[ "$REPLY" == "${VP_FREPO[$i]}" ]]; then fat[$i]=1; VP_FDIR[$i]=$(cd -P "$top" && pwd -P); fi
      fi
    done
  done 3< <(_vr_candidates)
  for i in "${!VP_NAME[@]}"; do
    if [[ -n "${VP_FREPO[$i]}" ]]; then
      if [[ -z "${VP_FDIR[$i]}" ]]; then miss=1
      elif [[ -z "${VP_FBRANCH[$i]}" ]]; then
        u=$(git -C "${VP_FDIR[$i]}" symbolic-ref -q --short "refs/remotes/${VP_FREMOTE[$i]}/HEAD" 2>/dev/null) || u=""
        VP_FBRANCH[$i]="${u#"${VP_FREMOTE[$i]}"/}"
        [[ -n "${VP_FBRANCH[$i]}" ]] || VP_FBRANCH[$i]=main
      fi
    fi
    if [[ -z "${VP_DIR[$i]}" ]]; then miss=1; continue; fi
    [[ -z "${VP_BRANCH[$i]}" ]] || continue
    u=$(git -C "${VP_DIR[$i]}" symbolic-ref -q --short "refs/remotes/${VP_REMOTE[$i]}/HEAD" 2>/dev/null) || u=""
    VP_BRANCH[$i]="${u#"${VP_REMOTE[$i]}"/}"
    [[ -n "${VP_BRANCH[$i]}" ]] || VP_BRANCH[$i]=main
  done
  return "$miss"
}

# The parts (and taps) no checkout was found for, as a message into REPLY
_vr_missing() {
  local i out=""
  for i in "${!VP_NAME[@]}"; do
    [[ -n "${VP_DIR[$i]}" ]] || out+="${out:+, }${VP_NAME[$i]} (${VP_REPO[$i]})"
    [[ -z "${VP_FREPO[$i]}" || -n "${VP_FDIR[$i]}" ]] || out+="${out:+, }${VP_NAME[$i]}'s formula (${VP_FREPO[$i]})"
  done
  REPLY="no checkout of $out here: a source, a repo of the document store, or one ANFS_VRM_CHECKOUTS names, whose ${VP_REMOTE[0]} is it"
}

# --- Calls ------------------------------------------------------------------------------------

# Run another tool's command for <step> (what vrm was doing: "cut: the last release's record"),
# in <dir> with --in, its stdin vrm's; its stdout into REPLY. When it fails, vrm stops naming the
# step, the command, its exit status and the last lines of its stderr: a call that failed is
# never silence (be1edb93). With --soft it returns the status instead, REPLY the message.
# Usage: _vr_call [--in DIR] [--soft] <step> -- <cmd>...
_vr_call() {
  local dir="" soft=false step rc=0 err msg
  while [[ "${1:-}" == --* && "$1" != -- ]]; do
    case "$1" in
      --in) dir="$2"; shift 2 ;;
      --soft) soft=true; shift ;;
      *) break ;;
    esac
  done
  step="$1"; shift
  [[ "${1:-}" != -- ]] || shift
  err=$(mktemp "${TMPDIR:-/tmp}/vrm-call.XXXXXX") || anfs_fail 1 "$step: no temporary file for $1's stderr"
  if [[ -n "$dir" ]]; then REPLY=$(cd -- "$dir" && "$@" 2> "$err") || rc=$?
  else REPLY=$("$@" 2> "$err") || rc=$?; fi
  if (( rc == 0 )); then rm -f -- "$err"; return 0; fi
  msg="$step: $* failed (exit $rc)"
  if [[ -s "$err" ]]; then msg+=": $(tail -n 3 -- "$err" | tr '\n' ' ' | sed 's/ *$//')"; fi
  rm -f -- "$err"
  if $soft; then REPLY="$msg"; return "$rc"; fi
  anfs_fail 1 "$msg"
}

# --- The docs store (dsm's) ---------------------------------------------------------------------

# The store into VS_JSON (dsm store list --json's entry) and VS_DIR: --store's (any of its names:
# its id, its repository id, its label), the active space's (--space, ANFS_SPACE), else the one the
# current directory is in (its tree or one of its repos, else its space's), else the only one. 1
# with REPLY why when there is none
_vr_store() {
  local all want="${CLI_OPT[store]:-}" space="${CLI_OPT[space]:-}" here n
  VS_JSON="" VS_DIR=""
  command -v dsm >/dev/null 2>&1 || { REPLY="dsm is not installed (ppm install anfs/dsm): the release's record is a document of the document store"; return 1; }
  _vr_call --soft "the document store" -- dsm store list --json || return 1
  all="$REPLY"
  all=$(jq -c '[.[] | select((.kind // "docs") == "docs")]' <<< "$all")
  if [[ -n "$want" ]]; then
    # its ids first, then its label
    VS_JSON=$(jq -c --arg w "$want" '(map(select(.id == $w or .source_id == $w)) | first) // (map(select(.store == $w)) | first) // empty' <<< "$all")
  elif [[ -n "$space" || -n "${ANFS_SPACE:-}" ]]; then
    # the active space's (scope.sh's: --space, a path or a space id, else ANFS_SPACE)
    declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
    anfs_active_space || { REPLY="${_ANFS_ACTIVE_WHY:-no space ${space:-$ANFS_SPACE}}"; return 1; }
    VS_JSON=$(jq -c --arg w "$_ANFS_ACTIVE_SPACE" 'map(select(.space == $w)) | first // empty' <<< "$all")
  else
    here=$(cd -P . && pwd -P)
    VS_JSON=$(jq -c --arg h "$here" 'map(select(. as $s | ([$s.source] + ($s.repos // [])) | any(. as $d | $h == $d or ($h | startswith($d + "/"))))) | first // empty' <<< "$all")
    # else the current directory's space's (a space's subdirectory, a job's worktree)
    if [[ -z "$VS_JSON" ]]; then
      declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
      ! anfs_space_at "$PWD" || VS_JSON=$(jq -c --arg w "$_ANFS_ACTIVE_SPACE" 'map(select(.space == $w)) | first // empty' <<< "$all")
    fi
    if [[ -z "$VS_JSON" ]]; then
      n=$(jq length <<< "$all")
      [[ "$n" != 1 ]] || VS_JSON=$(jq -c '.[0]' <<< "$all")
    fi
  fi
  [[ -n "$VS_JSON" ]] || { REPLY="which document store? --store STORE, --space, or run it in the store (dsm store list)"; return 1; }
  VS_DIR=$(jq -r .source <<< "$VS_JSON")
  [[ -d "$VS_DIR" ]] || { REPLY="the store $(jq -r .store <<< "$VS_JSON") is not checked out here"; return 1; }
}

# dsm fact's options (VR_FACT_ARGS): the store found (--store, its id) and the release's repos:
# its parts' checkouts (--repos, by path), so the facts and the reconcile are of the items whose
# commits touch them, or that name them (repo_names), never the whole store's (anfs-5a2ey)
_vr_fact_args() {
  local i dirs=""
  for i in "${!VP_NAME[@]}"; do [[ -z "${VP_DIR[$i]}" ]] || dirs+="${dirs:+,}${VP_DIR[$i]}"; done
  VR_FACT_ARGS=(--store "$(jq -r .source_id <<< "$VS_JSON")")
  [[ -z "$dirs" ]] || VR_FACT_ARGS+=(--repos "$dirs")
}

# --- The record: the release schema's --------------------------------------------------------

# A release's record is a document of the store, of the kind of the release schema (anfs/release,
# vrm's: its package's meta.schemas) that vrm writes (yardstick, garden anfs-ithec; beret Decided
# 31): its fields and what it requires are the schema's, as dsm gives it (dsm schema show
# --json), never vrm's own and never dsm's library; vrm keeps only its behaviour (what the cut,
# the gate and the freeze put in it). The kind is the one whose generated capability names vrm (a
# tool binds to the capability, never to a kind's name).
VR_SCHEMA=anfs/release

# The release schema, once a process: the kind vrm writes into VQ_KIND, its fields in order into
# VQ_FIELDS and those it requires into VQ_REQUIRED (the record's, and those x-anfs-required names
# its kind on). dsm missing or failing: 69; no kind vrm's: 1
_vr_schema() {
  [[ -z "${VQ_KIND:-}" ]] || return 0
  local js
  _vr_call "the release schema" -- dsm schema show "$VR_SCHEMA" --json </dev/null
  js="$REPLY"
  VQ_KIND=$(jq -r '(.capabilities.generated.by // {}) | to_entries[] | select(.value == "vrm") | .key' <<< "$js" 2>/dev/null | head -n 1)
  [[ -n "$VQ_KIND" ]] || anfs_fail 1 "the release's record: $VR_SCHEMA has no kind vrm writes (its generated capability's by: names none: dsm schema show $VR_SCHEMA)"
  VQ_FIELDS=$(jq -r '.fields // [] | join(" ")' <<< "$js") VQ_REQUIRED=$(jq -r --arg k "$VQ_KIND" '
    [(.required // [])[], ((.schema.properties // {}) | to_entries[] | select((.value["x-anfs-required"] // []) | index([$k])) | .key)]
    | unique | join(" ")' <<< "$js")
  VQ_VERSION=$(jq -r '.version // ""' <<< "$js")
}

# A record's front matter (<JSON>: its fields, as vrm's state gives them) as the schema has it,
# into REPLY (JSON): type document and vrm's kind first, then its fields in the schema's order;
# every field the schema's and each it requires there. vrm is its writer, so a miss is a fault
# of vrm's against the schema: 1, naming the field, nothing written (dsm validate checks each
# value). <what> names it in the message
_vr_record_fm() {
  local json="$1" what="$2" bad
  _vr_schema
  json=$(jq -c --arg k "$VQ_KIND" --arg order "$VQ_FIELDS" '
    ($order | split(" ")) as $o | . as $r
    | {type: "document", kind: $k}
      + ([$o[] as $f | select($f != "type" and $f != "kind" and ($r | has($f))) | {($f): $r[$f]}] | add // {})
      + ($r | with_entries(select(.key as $x | $o | index([$x]) | not)))' <<< "$json") ||
    anfs_fail 1 "$what: its fields are not JSON"
  _vr_record_check "$json"; bad="$REPLY"
  [[ -z "$bad" ]] || anfs_fail 1 "$what: not as $VR_SCHEMA's $VQ_KIND (dsm schema show $VR_SCHEMA): $bad"
  REPLY="$json"
}

# What is wrong with a record's front matter <JSON> against the schema, into REPLY ("" nothing):
# a field it lacks that it requires, one it does not have
_vr_record_check() {
  _vr_schema
  REPLY=$(jq -r --arg f "$VQ_FIELDS" --arg q "$VQ_REQUIRED" '
    ($f | split(" ")) as $fs | ($q | split(" ")) as $qs | . as $r
    | [($qs[] | select(. as $x | $r | has($x) | not) | "\(.): required"),
       ($r | keys[] | select(. != "file" and (startswith("x-") | not) and (. as $x | $fs | index([$x]) | not)) | "\(.): no field of the schema")]
    | join("; ")' <<< "$1")
}

# Whether a record's front matter <JSON> is one written at the schema's 1.0.0 (frozen:, its parts'
# name:), which vrm migrate moves
_vr_record_old() {
  jq -e 'has("frozen") or any((.parts // [])[]; type == "object" and has("name") and (has("part") | not))' <<< "$1" >/dev/null 2>&1
}

# The store's records vrm wrote, as JSON lines of their front matter with file: (its path in the
# store), into REPLY: those of the document type and vrm's kind. dsm lists them (dsm document list
# --kind <kind> --front-matter)
_vr_records() {
  local out what="${1:-}"
  [[ -n "$what" ]] || what="the store's release records"
  _vr_schema
  _vr_call --in "$VS_DIR" "$what" -- dsm document list --kind "$VQ_KIND" --front-matter --json </dev/null
  out=$(jq -c --arg k "$VQ_KIND" '.[] | (.fields // {}) + {file: (.file // .path)}
    | select(.type == "document" and .kind == $k)' <<< "$REPLY") ||
    anfs_fail 1 "$what: dsm document list --kind $VQ_KIND --json gave no JSON list"
  REPLY="$out"
}

# The store's last record of the release: its front matter as JSON (nothing with none), the
# highest version's. One written at the schema's 1.0.0 stops it: vrm migrate moves the store's
_vr_last_record() {
  local recs old="" rec
  _vr_records "the last release's record"
  recs=$(jq -c --arg n "$VR_NAME" 'select(.release == $n)' <<< "$REPLY")
  while IFS= read -r rec; do
    [[ -n "$rec" ]] && _vr_record_old "$rec" || continue
    old+="${old:+, }$(jq -r '.file | sub(".*/"; "")' <<< "$rec")"
  done <<< "$recs"
  [[ -z "$old" ]] || anfs_fail_next 1 "vrm migrate" "the last release's record: $old written at $VR_SCHEMA 1.0.0: vrm migrate moves the store's to ${VQ_VERSION:-its version}"
  jq -sc 'map(select((.window.to.at // null) != null)) | sort_by(.version | split("-")[0] | split(".") | map(tonumber? // 0)) | last // empty' <<< "$recs"
}

# --- The state ----------------------------------------------------------------------------------

_vr_state_file() { REPLY="$ANFS_VRM_STATE_HOME/$VR_NAME/current.json"; }

# The release under way into VST (its JSON); 1 with none
_vr_state() {
  _vr_state_file
  [[ -f "$REPLY" ]] || return 1
  VST=$(< "$REPLY")
}

# Write VST
_vr_state_save() {
  _vr_state_file
  mkdir -p -- "${REPLY%/*}" || anfs_fail 1 "cannot make $(anfs_display "${REPLY%/*}")"
  anfs_write_atomic "$REPLY" "$(jq . <<< "$VST")"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$REPLY")"
}

# VST changed by the jq program <prog> with <args...> (jq's --arg/--argjson), then saved
_vr_state_set() {
  local prog="$1"
  shift
  VST=$(jq -c "$@" "$prog" <<< "$VST") || anfs_fail 1 "vrm: the state did not update"
  _vr_state_save
}

# A step's outcome, recorded: <stage> <part> <step> <outcome> <detail>
_vr_step() {
  _vr_now; _vr_iso "$REPLY"
  _vr_state_set '.steps = ((.steps // []) | map(select((.stage == $s and .part == $p and .step == $t) | not))) + [{stage:$s, part:$p, step:$t, outcome:$o, detail:$d, at:$at}]' \
    --arg s "$1" --arg p "$2" --arg t "$3" --arg o "$4" --arg d "$5" --arg at "$REPLY"
}

# True when <stage> <part> <step> is done (ok, nothing to do, kept, or waived: gone on past by -y
# or the person)
_vr_step_done() {
  jq -e --arg s "$1" --arg p "$2" --arg t "$3" '(.steps // []) | any(.stage == $s and .part == $p and .step == $t and (.outcome | IN("ok", "none", "kept", "waived")))' <<< "$VST" >/dev/null
}

# The parts' checkouts and branches from the state into VP_DIR, VP_BRANCH (the resource's parts
# loaded first)
_vr_state_parts() {
  local i
  for i in "${!VP_NAME[@]}"; do
    VP_DIR[$i]=$(jq -r --arg n "${VP_NAME[$i]}" '.parts[] | select(.name == $n) | .dir' <<< "$VST")
    VP_BRANCH[$i]=$(jq -r --arg n "${VP_NAME[$i]}" '.parts[] | select(.name == $n) | .branch' <<< "$VST")
    [[ -n "${VP_FREPO[$i]}" ]] || continue
    VP_FDIR[$i]=$(jq -r --arg n "${VP_NAME[$i]}" '.parts[] | select(.name == $n) | .formula.dir // ""' <<< "$VST")
    VP_FBRANCH[$i]=$(jq -r --arg n "${VP_NAME[$i]}" '.parts[] | select(.name == $n) | .formula.branch // ""' <<< "$VST")
  done
}

# Part <name>'s head as the state knows it (the cut's, or the last commit vrm made there)
_vr_head() { REPLY=$(jq -r --arg n "$1" '.parts[] | select(.name == $n) | .head' <<< "$VST"); }

# --- The gate's family (anfs-g2buy) ------------------------------------------------------------

# The validate family's rows of each part's repo at the cut's commit, as the gate's (anfs_finding:
# lib/anfs/validate.sh): core's repository rules on the tree at that commit (`anfs source
# validate`, on a detached worktree of it, removed after: its checkers grep a git tree), each
# installed tool's `<noun> validate --at <commit> --repo <checkout>` for each kind the commit
# holds records of (the kinds register: lib/anfs/git.sh's anfs_git_kinds_at; typed with its noun,
# the first kind's too), and the git hooks path of every part's checkout (`anfs installation
# validate <checkout>...`: none or missing fail,
# no git hook having run on the release's commits, anfs-3ba3w), and each part's own check:
# (_vr_gate_check). Through their commands, never their files.
_vr_gate_family() {
  local i dir head t noun tool bin
  local -a dirs=()
  declare -F anfs_git_kinds_at >/dev/null || source "$_ANFS_LIB_DIR/git.sh"
  anfs_tool_bin anfs; bin="$REPLY"
  for i in "${!VP_NAME[@]}"; do
    dir="${VP_DIR[$i]}"
    [[ -n "$dir" ]] || continue
    dirs+=("$dir")
    _vr_head "${VP_NAME[$i]}"; head="$REPLY"
    t=$(mktemp -d "${TMPDIR:-/tmp}/vrm-gate.XXXXXX") && t=$(cd -P "$t" && pwd -P)
    # no hook runs for the gate's own checkout (post-checkout)
    if git -C "$dir" -c core.hooksPath=/dev/null worktree add -q --detach "$t/tree" "$head" >/dev/null 2>&1; then
      _vr_relay "${VP_NAME[$i]}" "$t/tree" "$dir" anfs "$bin" source validate "$t/tree"
      git -C "$dir" worktree remove --force "$t/tree" >/dev/null 2>&1 || true
    else
      anfs_finding "${VP_NAME[$i]}" source fail "git could not check out ${head:0:12}, its commit at the cut, to validate" tool=anfs
    fi
    rm -rf -- "$t"
    git -C "$dir" worktree prune >/dev/null 2>&1 || true
    _vr_gate_check "$i" "$head"
    while IFS=$'\t' read -r noun tool; do
      [[ -n "$noun" && -n "$tool" ]] || continue
      anfs_tool_bin "$tool"
      [[ -x "$REPLY" ]] || REPLY=$(command -v "$tool" 2>/dev/null) || REPLY=""
      if [[ -z "$REPLY" ]]; then
        anfs_finding "${VP_NAME[$i]}" "$noun" skip "$tool is not installed: its ${noun}s at the cut not validated" tool="$tool"
      elif ! ANFS_LOG=off "$REPLY" __grammar </dev/null 2>/dev/null | tr '\0' '\n' |
        awk -F'\037' -v want="$noun validate" '$2 == want { f = 1 } END { exit !f }'; then
        anfs_finding "${VP_NAME[$i]}" "$noun" skip "$tool has no $noun validate (no rules for its ${noun}s)" tool="$tool"
      else
        _vr_relay "${VP_NAME[$i]}" - "$dir" "$tool" "$REPLY" "$noun" validate --at "$head" --repo "$dir"
      fi
    done < <(anfs_git_kinds_at "$dir" "$head")
  done
  (( ${#dirs[@]} )) || return 0
  _vr_relay - - - anfs "$bin" installation validate "${dirs[@]}"
}

# Part <i>'s check: (anfs-5a2ey: a repo's own tests and lint), its command run with bash in its
# checkout, which must be at the cut's commit <head> with no changes of its own to tracked files
# (else it would test something else: a fail). Exit 0 an ok row, else a fail, the family's: the
# release stops. Its output is kept beside the release's state (check-<part>.log), its last line
# said. Under -n a skip row: it is not run
_vr_gate_check() {
  local i="$1" head="$2" dir="${VP_DIR[$1]}" part="${VP_NAME[$1]}" cmd="${VP_CHECK[$1]}" at log rc=0 last
  [[ -n "$cmd" ]] || return 0
  if ${CLI_OPT[dry-run]:-false}; then
    anfs_finding "$part" check skip "would run its check in $(anfs_display "$dir"): $cmd" tool=vrm
    return 0
  fi
  at=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || at=""
  if [[ "$at" != "$head" ]]; then
    anfs_finding "$part" check fail "$(anfs_display "$dir") is at ${at:0:12}, not ${head:0:12} (the cut's): its check would test another commit" tool=vrm fix="git -C $(anfs_display "$dir") switch ${VP_BRANCH[$i]}"
    return 0
  fi
  if [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
    anfs_finding "$part" check fail "$(anfs_display "$dir") has changes of its own: its check would test them, not the cut's commit" tool=vrm
    return 0
  fi
  _vr_state_file; log="${REPLY%/*}/check-$part.log"
  mkdir -p -- "${log%/*}"
  (cd "$dir" && exec bash -c "$cmd") </dev/null > "$log" 2>&1 || rc=$?
  last=$(grep -v '^[[:space:]]*$' "$log" | tail -n 1) || last=""
  last="${last:0:120}"
  if (( rc == 0 )); then
    anfs_finding "$part" check ok "passed at ${head:0:12}: $cmd" tool=vrm file="$log"
  else
    anfs_finding "$part" check fail "exited $rc at ${head:0:12}: $cmd${last:+ (last: $last)}" tool=vrm file="$log" fix="cd $(anfs_display "$dir") && $cmd"
  fi
}

# A family command's --json rows, relayed as the gate's (anfs_finding): <tool> its rows' tool when
# they name none. Of part <part> (- several: the hooks'), whose checkout is <dir>: a thing that is
# its checkout (or <tree>, the temp tree of its commit at the cut) is the part's name, a path in
# <tree> is <part>:<path>, a file in <tree> the checkout's. A command that gives no rows: a fail row.
# Usage: _vr_relay <part|-> <tree|-> <dir|-> <tool> <bin> <arg...>
_vr_relay() {
  local part="$1" tree="$2" dir="$3" tool="$4" bin="$5" out rc=0 err th ru st de fi li fe fx to i
  local -A alias=()
  shift 5
  if [[ "$part" == - ]]; then
    for i in "${!VP_NAME[@]}"; do
      [[ -z "${VP_DIR[$i]}" ]] || { alias[${VP_DIR[$i]}]="${VP_NAME[$i]}"; alias[$(anfs_display "${VP_DIR[$i]}")]="${VP_NAME[$i]}"; }
    done
  else
    alias[$dir]="$part"; alias[$(anfs_display "$dir")]="$part"
    [[ "$tree" == - ]] || { alias[$tree]="$part"; alias[$(anfs_display "$tree")]="$part"; }
  fi
  err=$(mktemp "${TMPDIR:-/tmp}/vrm-relay.XXXXXX")
  out=$(ANFS_LOG=off _ANFS_TABLE=json "$bin" "$@" --json </dev/null 2>"$err") || rc=$?
  if ! jq -e 'type == "array"' <<< "$out" >/dev/null 2>&1; then
    IFS= read -r de < "$err" || de=""
    rm -f -- "$err"
    anfs_finding "${part/#-/$VR_NAME}" "${3:-$1}" fail "$tool $* --json gave no rows (exit $rc)${de:+: $de}" tool="$tool"
    return 0
  fi
  rm -f -- "$err"
  while IFS=$'\x1f' read -r -d $'\x1e' th ru st de fi li fe fx to; do
    if [[ -n "${alias[$th]:-}" ]]; then th="${alias[$th]}"
    elif [[ "$tree" != - && "$th" == "$tree/"* ]]; then th="$part:${th#"$tree"/}"
    elif [[ "$tree" != - && "$th" != /* && "$th" != "~"* && "$th" == */* || "$tree" != - && "$th" == *.* ]]; then th="$part:$th"
    fi
    if [[ "$tree" != - ]]; then
      [[ "$fi" != "$tree/"* ]] || fi="$dir/${fi#"$tree"/}"
      de="${de//"$tree"/$(anfs_display "$dir")}"
    fi
    anfs_finding "$th" "$ru" "$st" "$de" ${fi:+file="$fi"} ${li:+line="$li"} ${fe:+field="$fe"} ${fx:+fix="$fx"} tool="${to:-$tool}"
  done < <(jq -j '.[] | [.thing, .rule, .status, .detail, .file, (.line // "" | tostring), .field, .fix, .tool]
    | map(. // "" | tostring) | join("\u001f") + "\u001e"' <<< "$out")
}

# Each part's branch is where the state left it, else fail naming the part (the release is of
# what cut found: a commit since is not in it)
_vr_unmoved() {
  local i now
  for i in "${!VP_NAME[@]}"; do
    _vr_head "${VP_NAME[$i]}"
    now=$(git -C "${VP_DIR[$i]}" rev-parse -q --verify "refs/heads/${VP_BRANCH[$i]}" 2>/dev/null) || now=""
    [[ "$now" == "$REPLY" ]] ||
      anfs_fail_next 1 "vrm cut $VR_NAME -f" "${VP_NAME[$i]}: ${VP_BRANCH[$i]} moved since the cut (${REPLY:0:12} then, ${now:0:12} now): cut it again"
  done
}
