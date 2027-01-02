#!/usr/bin/env bash
# vrm: the freeze's steps and the record. Sourced by vrm after release.sh and
# lib/anfs/meta.sh; functions only, the bash floor.
#
# The freeze runs, part by part in the resource's order, the steps each needs:
#
#   ci         the last CI run at the commit cut found on the part's branch: a failure stops the
#              freeze before anything is changed there (asked first at a terminal; -y goes on,
#              the step recorded waived); none found, or a forge vrm cannot read: said, not a stop
#   versions   every resource of the part (lib/anfs/meta.sh's kinds), in the part that holds
#              it the release resource itself, and the part's version_file (a file of one line:
#              anfs's distro/lib/anfs/VERSION), set to the release's version; one commit. None
#              for a part with versions: own (tagged with the release, its resources' own versions)
#   perf       in the part that holds the release resource, with perf: in it: the gate's timings
#              appended to the history (releases/<name>/perf.tsv beside it: release, date, host,
#              benchmark, size, ms), never a row rewritten; one commit
#   pins       the part's pins files (pins:): each pin whose repo: is an earlier releasing part's
#              set to that part's tag and to the sums its artifacts were released with; one commit
#   notes      in the notes' part: the gate's release notes published at notes.publish
#              (<major>-<minor>.md); one written by hand there is kept
#   tag        the release's tag on the part's branch (annotated)
#   push       the branch and the tag to the part's remote (--no-verify: the versions are set)
#   artifacts  for a part with releases_to: the workflow run its tag started, watched until it
#              ends (a failure stops the freeze at once, naming the job, the step and the run's
#              link); then its sums file (releases_to.sums, {web} {tag} {version} filled in) asked
#              for over plain HTTP until it appears (vrm help releases-to)
#   formula    for a part with a formula: its tag's tarball (formula.url, filled in) fetched until
#              it can be, twice, the same sum both times; each formula's (file: one, or a list:
#              one release, several formulas) url, sha256 (and version, when it has that line) set
#              to it in the tap's checkout, one commit, the tap's branch pushed (no tag). A release only: never a pre-release (vrm help formula)
#
# Each step's outcome is in the state as it happens: a step that failed stops the freeze there,
# saying the part and the step, and `vrm freeze` again resumes at it (the steps done are not run
# again). Nothing after a push is undone: a step is retried, or a new release is made.

# Run <command...> in part <i>'s checkout, quietly; its output into VR_OUT, 1 on failure
_vr_git() {
  local i="$1"
  shift
  VR_OUT=$(git -C "${VP_DIR[$i]}" "$@" 2>&1)
}

# Commit <paths...> in part <i> with <message>, only those paths; the part's head into the state
_vr_commit() {
  local i="$1" msg="$2" head
  shift 2
  _vr_git "$i" add -- "$@" || return 1
  if git -C "${VP_DIR[$i]}" diff --cached --quiet -- "$@"; then return 0; fi
  _vr_git "$i" commit --no-verify -q -m "$msg" --only -- "$@" || return 1
  head=$(git -C "${VP_DIR[$i]}" rev-parse HEAD)
  _vr_state_set '.parts |= map(if .name == $n then .head = $h else . end)' --arg n "${VP_NAME[$i]}" --arg h "$head"
}

# The part's branch is checked out, its tracked files unchanged; else 1 with REPLY why
_vr_clean() {
  local i="$1" cur
  cur=$(git -C "${VP_DIR[$i]}" symbolic-ref -q --short HEAD 2>/dev/null) || cur=""
  [[ "$cur" == "${VP_BRANCH[$i]}" ]] || { REPLY="$(anfs_display "${VP_DIR[$i]}") is on ${cur:-a detached HEAD}, not ${VP_BRANCH[$i]}"; return 1; }
  [[ -z "$(git -C "${VP_DIR[$i]}" status --porcelain --untracked-files=no 2>/dev/null)" ]] ||
    { REPLY="$(anfs_display "${VP_DIR[$i]}") has changes of its own: commit or stash them"; return 1; }
}

# The manifests of part <i>, repo-relative, one a line: every resource's that is there, with a
# version or none yet (nothing gives a new one a version before its first release: anfs-0iq1y)
_vr_manifests() {
  local dir manifest
  git -C "${VP_DIR[$1]}" ls-files | anfs_meta_resources | while read -r dir manifest; do
    [[ ! -f "${VP_DIR[$1]}/$dir/$manifest" ]] || echo "$dir/$manifest"
  done
}

# The version a version_file carries (its first line) into REPLY; empty when there is none
_vr_vfile_read() {
  REPLY=""
  [[ -f "$1" ]] && { IFS= read -r REPLY < "$1" || true; }
}

# <file> (a version_file) carries <version>, a line of its own
_vr_vfile_write() {
  mkdir -p "${1%/*}" && printf '%s\n' "$2" > "$1"
}

# The release resource's path in part <i>, when the part holds it (nothing otherwise)
_vr_def_in() {
  local top="${VP_DIR[$1]}" f
  f=$(cd -P "${VR_FILE%/*}" 2>/dev/null && pwd -P)/"$VR_MARKER"
  [[ "$f" == "$top"/* ]] && echo "${f#"$top"/}"
  return 0
}

# --- CI: the runs a part's forge reports ----------------------------------------------------------
#
# GitHub Actions' runs, read from its REST API (ANFS_VRM_GITHUB_API, https://api.github.com): no login
# for a public repo; GH_TOKEN (else GITHUB_TOKEN), when set, is sent, for a private one and a
# higher rate limit. A part is read when its remote's web address is on ANFS_VRM_GITHUB_HOST
# (github.com); any other forge's runs are unknown to vrm, and said so.

# Part <i>'s repo on GitHub into VR_CI_REPO (owner/name) and VR_CI_WEB; 1 when it is not there
_vr_ci_repo() {
  local i="$1" u
  VR_CI_REPO="" VR_CI_WEB=""
  u=$(git -C "${VP_DIR[$i]}" remote get-url "${VP_REMOTE[$i]}" 2>/dev/null) || return 1
  _vr_web_of "$u" || return 1
  [[ "$REPLY" == "https://${ANFS_VRM_GITHUB_HOST:-github.com}/"*/* ]] || return 1
  VR_CI_WEB="$REPLY" VR_CI_REPO="${REPLY#https://*/}"
}

# GET <path> (and query) of the API into REPLY (its JSON); 1 with REPLY why (the HTTP status, a
# rate limit named)
_vr_ci_get() {
  local url="${ANFS_VRM_GITHUB_API:-https://api.github.com}/$1" out hdr="" code tok="${GH_TOKEN:-${GITHUB_TOKEN:-}}" body
  local -a auth=()
  out=$(mktemp "${TMPDIR:-/tmp}/vrm-ci.XXXXXX")
  # the token from a file only this user reads (mktemp's), never in curl's arguments (ps shows those)
  if [[ -n "$tok" ]]; then
    hdr=$(mktemp "${TMPDIR:-/tmp}/vrm-ci-h.XXXXXX")
    printf 'Authorization: Bearer %s\n' "$tok" > "$hdr"
    auth=(-H "@$hdr")
  fi
  code=$(curl -sS -L --connect-timeout 10 --max-time 30 -H 'Accept: application/vnd.github+json' \
    -H 'X-GitHub-Api-Version: 2022-11-28' "${auth[@]}" -o "$out" -w '%{http_code}' -- "$url" 2>/dev/null) || code="${code:-000}"
  body=$(< "$out"); rm -f -- "$out" ${hdr:+"$hdr"}
  if [[ "$code" == 200 ]] && jq -e . >/dev/null 2>&1 <<< "$body"; then REPLY="$body"; return 0; fi
  case "$code" in
    000) REPLY="GitHub's API did not answer" ;;
    403 | 429) REPLY="GitHub's API said HTTP $code$(jq -r '.message // "" | if test("rate limit"; "i") then " (its rate limit: set GH_TOKEN)" else "" end' <<< "$body" 2>/dev/null)" ;;
    404) REPLY="GitHub's API has no $VR_CI_REPO (HTTP 404: private? set GH_TOKEN)" ;;
    *) REPLY="GitHub's API said HTTP $code" ;;
  esac
  return 1
}

# The runs at <sha> whose head is <ref> (a branch, or the tag a tag's push started them for), the
# last of each workflow, into REPLY (a JSON list); 1 with REPLY why
_vr_ci_runs() {
  _vr_ci_get "repos/$VR_CI_REPO/actions/runs?head_sha=$2&per_page=100" || return 1
  REPLY=$(jq -c --arg r "$1" '[(.workflow_runs // [])[] | select(.head_branch == $r)] | group_by(.workflow_id) | map(max_by(.id))' <<< "$REPLY")
}

# What failed in run <id> (<its JSON>), into REPLY: its workflow, the first failed job and its
# first failed step, and the run's link
_vr_ci_failure() {
  local id="$1" run="$2" what="" url name
  url=$(jq -r '.html_url // ""' <<< "$run") name=$(jq -r '.name // "the run"' <<< "$run")
  if _vr_ci_get "repos/$VR_CI_REPO/actions/runs/$id/jobs?filter=latest&per_page=100"; then
    what=$(jq -r 'def bad: . != null and (IN("success", "skipped", "neutral") | not);
      [(.jobs // [])[] | select(.conclusion | bad)] | first // empty |
      "job \(.name), step \([(.steps // [])[] | select(.conclusion | bad)] | first // {name: "?"} | .name)"' <<< "$REPLY")
  fi
  REPLY="$name $(jq -r '.conclusion' <<< "$run")${what:+: $what}${url:+ ($url)}"
}

# Watch part <i>'s runs at <sha> for <ref> until they end: 0 all passed, 1 one failed, 2 none seen
# in <appear> seconds or the API not read (unknown), 3 still running at ANFS_VRM_WAIT_TIMEOUT. Each
# says itself in VR_CI_WHY. Polled every ANFS_VRM_WAIT_INTERVAL seconds
_vr_ci_watch() {
  local i="$1" ref="$2" sha="$3" appear="$4" limit="${ANFS_VRM_WAIT_TIMEOUT:-3600}" every="${ANFS_VRM_WAIT_INTERVAL:-30}" start runs bad run
  [[ "$limit" =~ ^[0-9]+$ ]] || limit=3600
  [[ "$every" =~ ^[0-9]+$ && "$every" -gt 0 ]] || every=30
  start=$EPOCHSECONDS VR_CI_WHY=""
  while :; do
    _vr_ci_runs "$ref" "$sha" || { VR_CI_WHY="$REPLY: its runs are unknown"; return 2; }
    runs="$REPLY"
    if [[ "$(jq length <<< "$runs")" -gt 0 ]]; then
      bad=$(jq -c 'map(select(.status == "completed" and (.conclusion | IN("success", "skipped", "neutral") | not))) | first // empty' <<< "$runs")
      if [[ -n "$bad" ]]; then
        _vr_ci_failure "$(jq -r .id <<< "$bad")" "$bad"; VR_CI_WHY="$REPLY"; return 1
      fi
      if jq -e 'all(.status == "completed")' <<< "$runs" >/dev/null; then
        VR_CI_WHY="$(jq -r 'map(.name) | join(", ")' <<< "$runs") passed ($(jq -r 'first.html_url // ""' <<< "$runs"))"
        return 0
      fi
      run=$(jq -r 'map(select(.status != "completed")) | first | "\(.name) (\(.html_url // ""))"' <<< "$runs")
      if (( EPOCHSECONDS - start + every > limit )); then
        VR_CI_WHY="$run still running after ${limit}s (ANFS_VRM_WAIT_TIMEOUT): freeze again to wait again"; return 3
      fi
    elif (( EPOCHSECONDS - start + every > appear )); then
      VR_CI_WHY="no run at ${sha:0:12} for $ref on GitHub: unknown"; return 2
    fi
    sleep "$every"
  done
}

# Ask to go on past <what> (one line, said first): 0 with -y (VR_BY "-y"), or when the person says
# y at a terminal (fd 4: the command's own stdin, saved by freeze and gate; VR_BY "the person, at
# a terminal"); 1 otherwise: no terminal and no -y, --json, or another answer
_vr_go_on() {
  local what="$1" question="$2" answer=""
  VR_BY=""
  if ${CLI_OPT[yes]:-false}; then VR_BY="-y"; return 0; fi
  ! _cli_json_on || return 1
  [[ -t 4 ]] 2>/dev/null || return 1
  anfs_warn "$what"
  read -r -p "$question [y/N] " answer <&4 || return 1
  [[ "$answer" == [yY]* ]] || return 1
  VR_BY="the person, at a terminal"
}

# --- The steps ----------------------------------------------------------------------------------

# Part <i>'s CI at the commit cut found on its branch (its head then: vrm's own commits come later,
# never pushed before the tag): a failure stops the freeze unless the person goes on (_vr_go_on).
# No run found, or a forge vrm does not read: unknown, said; with the part's ci: required, a
# failure as a failed run is (anfs-5a2ey)
_vr_do_ci() {
  local i="$1" part="${VP_NAME[$1]}" sha rc what="failed"
  if _vr_step_done freeze "$part" tag; then VR_DETAIL="no check: tagged already"; return 0; fi
  sha=$(jq -r --arg n "$part" '.parts[] | select(.name == $n) | .cut // .head' <<< "$VST")
  if ! _vr_ci_repo "$i"; then
    VR_DETAIL="no CI read: ${VP_REMOTE[$i]} is not on ${ANFS_VRM_GITHUB_HOST:-github.com} (vrm reads GitHub Actions' runs only): unknown"
    rc=2
  else
    _vr_ci_watch "$i" "${VP_BRANCH[$i]}" "$sha" 0 && rc=0 || rc=$?
    case $rc in
      0) VR_DETAIL="${VP_BRANCH[$i]} at ${sha:0:12}: $VR_CI_WHY"; return 0 ;;
      2) VR_DETAIL="no CI known: $VR_CI_WHY" ;;
      3) VR_DETAIL="${VP_BRANCH[$i]} at ${sha:0:12}: $VR_CI_WHY"; return 1 ;;
      *) VR_DETAIL="${VP_BRANCH[$i]} at ${sha:0:12}: $VR_CI_WHY" ;;
    esac
  fi
  if (( rc == 2 )); then
    [[ "${VP_CI[$i]}" == required ]] || return 0
    what="has no run found (ci: required)" VR_DETAIL+=" (ci: required)"
  fi
  if _vr_go_on "$part: its CI $what: $VR_DETAIL" "Tag $part anyway?"; then
    VR_OUTCOME=waived VR_DETAIL+="; tagged anyway ($VR_BY)"
    return 0
  fi
  if (( rc == 2 )); then VR_DETAIL+=": run CI on ${VP_BRANCH[$i]} at ${sha:0:12} (or ci: optional), or freeze -y to tag anyway"
  else VR_DETAIL+=": fix it and push (then vrm part update), rerun it, or freeze -y to tag anyway"; fi
  return 1
}


_vr_do_versions() {
  local i="$1" v="$VR_VERSION" f n=0
  local -a files=()
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    [[ "$(anfs_meta_read "${VP_DIR[$i]}/$f" version)" != "$v" ]] || continue
    anfs_meta_write "${VP_DIR[$i]}/$f" version "$v"
    files+=("$f") n=$(( n + 1 ))
  done < <(_vr_manifests "$i"; _vr_def_in "$i")
  f="${VP_VFILE[$i]}"
  if [[ -n "$f" ]]; then
    _vr_vfile_read "${VP_DIR[$i]}/$f"
    if [[ "$REPLY" != "$v" ]]; then
      _vr_vfile_write "${VP_DIR[$i]}/$f" "$v" || { VR_DETAIL="$f: not written"; return 1; }
      files+=("$f") n=$(( n + 1 ))
    fi
  fi
  if [[ $n -eq 0 ]]; then VR_DETAIL="nothing to set: every resource is $v"; return 0; fi
  _vr_commit "$i" "release $VR_NAME $v: versions" "${files[@]}" || { VR_DETAIL="the commit failed: $VR_OUT"; return 1; }
  VR_DETAIL="$n resources set to $v"
}

# The gate's timings appended to the history beside the resource in part <i> (its header first
# when the file is new); the rows already there are never touched
_vr_do_perf() {
  local i="$1" rel file rows date host
  rel=$(_vr_def_in "$i")
  rel="${rel%/*}/perf.tsv" file="${VP_DIR[$i]}/$rel"
  rows=$(jq -r '.perf.rows // ""' <<< "$VST")
  host=$(jq -r '.perf.host // ""' <<< "$VST")
  [[ -n "$rows" ]] || { VR_DETAIL="no rows: the gate timed nothing"; return 0; }
  if [[ -f "$file" ]] && _vr_perf_rows "$file" | awk -F'\t' -v v="$VR_VERSION" -v h="$host" '$1 == v && $3 == h { f = 1 } END { exit !f }'; then
    VR_DETAIL="$rel has $VR_VERSION's rows on $host already"; VR_OUTCOME=kept
    _vr_commit "$i" "release $VR_NAME $VR_VERSION: perf" "$rel" || { VR_DETAIL="the commit failed: $VR_OUT"; return 1; }
    return 0
  fi
  _vr_now; _vr_iso "$REPLY"; date="${REPLY:0:10}"
  {
    [[ -s "$file" ]] || printf 'release\tdate\thost\tbenchmark\tsize\tms\n'
    # a file that does not end in a newline gets one, so the first row is its own line
    [[ ! -s "$file" || -z "$(tail -c1 "$file")" ]] || printf '\n'
    awk -F'\t' -v v="$VR_VERSION" -v d="$date" -v h="$host" 'BEGIN { OFS = "\t" } NF >= 3 { print v, d, h, $1, $2, $3 }' <<< "$rows"
  } >> "$file" || { VR_DETAIL="cannot append to $rel"; return 1; }
  _vr_commit "$i" "release $VR_NAME $VR_VERSION: perf" "$rel" || { VR_DETAIL="the commit failed: $VR_OUT"; return 1; }
  VR_DETAIL="$rel: $(grep -c . <<< "$rows") rows of $VR_VERSION on $host"
}

# The perf section of the notes and the record (nothing without the gate's perf): the gate's
# compare as a table, the release it was against, and why it went on past a failure
_vr_perf_md() {
  jq -e '.perf.table // empty' <<< "$VST" >/dev/null || return 0
  printf '## Performance\n\n'
  jq -r '"The benchmark set (anfs tool bench'"'"'s), timed on \(.perf.host) against \(if .perf.last == "" then "no earlier release" else .perf.last end): \(.perf.outcome)\(if .perf.why != "" then "; gone on past a failure: " + .perf.why else "" end).\n"' <<< "$VST"
  jq -r '.perf.table' <<< "$VST"
  printf '\n'
}

# The pins of part <i>: each of its pins files' pins that an earlier part releases (by repo:)
_vr_do_pins() {
  local i="$1" f j name tag sums plats p os arch asset v sha set=() done_names=() file
  for f in ${VP_PINS[$i]}; do
    file="${VP_DIR[$i]}/$f"
    [[ -f "$file" ]] || { VR_DETAIL="$f: no such file in ${VP_NAME[$i]}"; return 1; }
    for (( j = 0; j < i; j++ )); do
      [[ -n "${VP_SUMS[$j]}" ]] || continue
      _vr_tag "$VR_VERSION"; tag="$REPLY"
      sums=$(jq -c --arg p "${VP_NAME[$j]}" '(.artifacts // {})[$p] // {}' <<< "$VST")
      for name in $(_vr_pins_of "$file" "$j"); do
        plats=$(N="$name" yq -r '.[strenv(N)] | ((.sha256 // {}) | keys) as $k | (.platforms // (if ($k | length) > 0 then $k else ["darwin-arm64", "darwin-amd64", "linux-amd64", "linux-arm64"] end)) | .[]' "$file")
        set=()
        for p in $plats; do
          os="${p%-*}" arch="${p#*-}"
          asset=$(N="$name" yq -r '.[strenv(N)].asset // ""' "$file")
          [[ -n "$asset" ]] || { VR_DETAIL="$f: $name has no asset:"; return 1; }
          asset="${asset//\{version\}/$tag}" asset="${asset//\{version#v\}/${tag#v}}"
          asset="${asset//\{os\}/$os}" asset="${asset//\{arch\}/$arch}"
          sha=$(jq -r --arg a "$asset" '.[$a] // ""' <<< "$sums")
          [[ -n "$sha" ]] || { VR_DETAIL="$f: no sum for $asset among ${VP_NAME[$j]}'s artifacts"; return 1; }
          set+=("$p=$sha")
        done
        v="$tag"
        N="$name" V="$v" yq -i '.[strenv(N)].version = strenv(V) | .[strenv(N)].sha256 = {}' "$file" ||
          { VR_DETAIL="$f: yq could not write it"; return 1; }
        for p in "${set[@]}"; do
          N="$name" P="${p%%=*}" S="${p#*=}" yq -i '.[strenv(N)].sha256[strenv(P)] = strenv(S)' "$file"
        done
        done_names+=("$name $v")
      done
    done
  done
  if [[ ${#done_names[@]} -eq 0 ]]; then VR_DETAIL="no pin of what an earlier part releases"; return 0; fi
  # shellcheck disable=SC2086
  _vr_commit "$i" "release $VR_NAME $VR_VERSION: pins $(IFS=,; echo "${done_names[*]}" | sed 's/,/, /g')" ${VP_PINS[$i]} ||
    { VR_DETAIL="the commit failed: $VR_OUT"; return 1; }
  VR_DETAIL="$(IFS=,; echo "${done_names[*]}" | sed 's/,/, /g')"
}

# The notes, published in part <i> (the notes' part) at notes.publish/<major>-<minor>.md
_vr_do_notes() {
  local i="$1" src rel file mm
  src=$(jq -r '.gate.notes // ""' <<< "$VST")
  if [[ -z "$src" ]]; then VR_DETAIL="no notes: the store held none for the window at the gate"; return 0; fi
  [[ -n "$VR_NOTES_PUBLISH" ]] || { VR_DETAIL="notes.publish is not set: they are in the store only ($src)"; return 0; }
  [[ -f "$VS_DIR/$src" ]] || { VR_DETAIL="the gate's notes are gone: $(anfs_display "$VS_DIR/$src") (vrm gate again)"; return 1; }
  mm="${VR_VERSION%%-*}" mm="${mm%.*}"
  rel="${VR_NOTES_PUBLISH%/}/${mm//./-}.md" file="${VP_DIR[$i]}/$rel"
  if [[ -f "$file" ]] && ! grep -q '^<!-- vrm: ' "$file"; then
    VR_DETAIL="kept $rel: written by hand"; VR_OUTCOME=kept; return 0
  fi
  mkdir -p -- "${file%/*}" || { VR_DETAIL="cannot make ${rel%/*}"; return 1; }
  {
    printf '<!-- vrm: the release notes of %s %s, from the store'\''s %s -->\n' "$VR_NAME" "$VR_VERSION" "$src"
    printf '# %s %s\n' "$VR_NAME" "$VR_VERSION"
    # the store's report less its front matter and its own title
    awk 'NR == 1 && /^---[ \t]*$/ { fm = 1; next } fm && /^---[ \t]*$/ { fm = 0; next } fm { next } !t && /^# / { t = 1; next } { print }' "$VS_DIR/$src"
    if jq -e '.perf.table // empty' <<< "$VST" >/dev/null; then printf '\n'; _vr_perf_md; fi
  } > "$file.vrm" && mv -f -- "$file.vrm" "$file"
  _vr_commit "$i" "release $VR_NAME $VR_VERSION: notes" "$rel" || { VR_DETAIL="the commit failed: $VR_OUT"; return 1; }
  VR_DETAIL="$rel"
}

_vr_do_tag() {
  local i="$1" tag head at
  _vr_tag "$VR_VERSION"; tag="$REPLY"
  _vr_head "${VP_NAME[$i]}"; head="$REPLY"
  if at=$(git -C "${VP_DIR[$i]}" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null); then
    [[ "$at" == "$head" ]] || { VR_DETAIL="$tag is there already, on ${at:0:12}, not ${head:0:12}"; return 1; }
    VR_DETAIL="$tag on ${head:0:12} (there already)"; return 0
  fi
  _vr_git "$i" tag -a "$tag" -m "$VR_NAME $VR_VERSION" "$head" || { VR_DETAIL="git tag failed: $VR_OUT"; return 1; }
  VR_DETAIL="$tag on ${head:0:12}"
}

_vr_do_push() {
  local i="$1" tag
  _vr_tag "$VR_VERSION"; tag="$REPLY"
  _vr_git "$i" push --no-verify --atomic -q "${VP_REMOTE[$i]}" "refs/heads/${VP_BRANCH[$i]}" "refs/tags/$tag" ||
    { VR_DETAIL="git push ${VP_REMOTE[$i]} ${VP_BRANCH[$i]} $tag failed: ${VR_OUT//$'\n'/ }"; return 1; }
  VR_DETAIL="${VP_BRANCH[$i]} and $tag to ${VP_REMOTE[$i]}"
}

# The artifacts of part <i>: its sums file (releases_to.sums, filled in), asked for over plain HTTP
# every ANFS_VRM_WAIT_INTERVAL seconds until it appears or ANFS_VRM_WAIT_TIMEOUT runs out; its
# "<sha256>  <file>" lines into the state, for a later part's pins. Public files only
_vr_do_artifacts() {
  local i="$1" limit="${ANFS_VRM_WAIT_TIMEOUT:-3600}" every="${ANFS_VRM_WAIT_INTERVAL:-30}" url out start left code last="" sums n tag sha rc run=""
  [[ "$limit" =~ ^[0-9]+$ ]] || limit=3600
  [[ "$every" =~ ^[0-9]+$ && "$every" -gt 0 ]] || every=30
  _vr_sums_url "$i" "$VR_VERSION" || { VR_DETAIL="$REPLY"; return 1; }
  url="$REPLY"
  start=$EPOCHSECONDS
  # The run the tag started, on a forge vrm reads (anfs-ov2uo): its failure stops the freeze at
  # once; the sums are waited for once it passed, or when no run is known (ANFS_VRM_RUN_APPEAR)
  _vr_tag "$VR_VERSION"; tag="$REPLY"
  if _vr_ci_repo "$i"; then
    sha=$(git -C "${VP_DIR[$i]}" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null) || sha=""
    local appear="${ANFS_VRM_RUN_APPEAR:-120}"
    [[ "$appear" =~ ^[0-9]+$ ]] || appear=120
    if [[ -n "$sha" ]]; then
      _vr_ci_watch "$i" "$tag" "$sha" "$appear"; rc=$?
      case $rc in
        0) run="the run $VR_CI_WHY" ;;
        1) VR_DETAIL="the run $tag started failed: $VR_CI_WHY: fix it, then rerun it (or move the tag), then freeze again"; return 1 ;;
        2) run="$VR_CI_WHY" ;;
        3) VR_DETAIL="the run $tag started: $VR_CI_WHY"; return 1 ;;
      esac
    fi
  fi
  out=$(mktemp "${TMPDIR:-/tmp}/vrm-sums.XXXXXX")
  while :; do
    left=$(( start + limit - EPOCHSECONDS ))
    (( left > 0 )) || left=1
    code=$(curl -sS -L --connect-timeout 10 --max-time "$(( left < 60 ? left : 60 ))" -o "$out" -w '%{http_code}' -- "$url" 2>/dev/null) || code="${code:-000}"
    [[ "$code" != 200 ]] || break
    [[ "$code" == 000 ]] && last="no answer" || last="HTTP $code"
    if (( EPOCHSECONDS - start + every > limit )); then
      rm -f -- "$out"
      VR_DETAIL="$url did not appear in ${limit}s (last: $last; ANFS_VRM_WAIT_TIMEOUT): freeze again to wait again"
      return 1
    fi
    sleep "$every"
  done
  sums=$(awk 'NF >= 2 && $1 ~ /^[0-9a-f]{64}$/ { f = $2; sub(/^\*/, "", f); print $1 "\t" f }' "$out" |
    jq -Rsc 'split("\n") | map(select(length > 0) | split("\t") | {key: .[1], value: .[0]}) | from_entries')
  rm -f -- "$out"
  n=$(jq length <<< "$sums")
  [[ "$n" -gt 0 ]] || { VR_DETAIL="$url holds no sums (<sha256>  <file> a line)"; return 1; }
  _vr_state_set '.artifacts[$p] = $s' --arg p "${VP_NAME[$i]}" --argjson s "$sums"
  VR_DETAIL="$n artifacts of $tag${run:+; $run}"
}

# --- The formula ---------------------------------------------------------------------------------

# <file> (a Homebrew formula) with its top-level url, sha256 and, when it has one, version lines
# set to <url> <sha> <version>, on stdout; 1 with REPLY why when it has no url or sha256 line
_vr_formula_text() {
  local file="$1" url="$2" sha="$3" v="$4"
  grep -q '^  url "' "$file" && grep -q '^  sha256 "' "$file" ||
    { REPLY="$(anfs_display "$file") has no top-level url \"...\" and sha256 \"...\" lines to set"; return 1; }
  # (an & in a value is sub()'s whole match: escaped)
  U="$url" S="$sha" V="$v" awk '
    function val(k,  x) { x = ENVIRON[k]; gsub(/&/, "\\\\&", x); return "\"" x "\"" }
    !u && /^  url "/     { sub(/"[^"]*"/, val("U")); u = 1 }
    !s && /^  sha256 "/  { sub(/"[^"]*"/, val("S")); s = 1 }
    !v && /^  version "/ { sub(/"[^"]*"/, val("V")); v = 1 }
    { print }' "$file"
}

# The tarball at <url>, fetched into <file> once; 1 with REPLY why (curl's error)
_vr_fetch() {
  local url="$1" file="$2" err
  err=$(curl -fsSL --connect-timeout 10 --max-time 300 -o "$file" -- "$url" 2>&1) && tar -tzf "$file" >/dev/null 2>&1 && return 0
  [[ -n "$err" ]] || err="not a gzipped tar"
  REPLY="${err//$'\n'/ }"
  return 1
}

# Part <i>'s tag tarball for the release: fetched every ANFS_VRM_WAIT_INTERVAL seconds until two fetches
# in a row give the same sum (a forge makes a tag's tarball on the first ask), or ANFS_VRM_WAIT_TIMEOUT
# runs out; its sha256 into REPLY, its URL into VR_TARBALL. With <once> (dry run): one try, no wait
_vr_tarball_sum() {
  local i="$1" once="${2:-}" limit="${ANFS_VRM_WAIT_TIMEOUT:-3600}" every="${ANFS_VRM_WAIT_INTERVAL:-30}" dir start last="" prev="" sum
  [[ "$limit" =~ ^[0-9]+$ ]] || limit=3600
  [[ "$every" =~ ^[0-9]+$ && "$every" -gt 0 ]] || every=30
  _vr_tarball_url "$i" "$VR_VERSION" || return 1
  VR_TARBALL="$REPLY"
  dir=$(mktemp -d "${TMPDIR:-/tmp}/vrm-tarball.XXXXXX")
  start=$EPOCHSECONDS
  while :; do
    if _vr_fetch "$VR_TARBALL" "$dir/t.tar.gz"; then
      anfs_sha256 "$dir/t.tar.gz"; sum="$REPLY"
      if [[ -n "$once" || "$sum" == "$prev" ]]; then rm -rf -- "$dir"; REPLY="$sum"; return 0; fi
      # the first good fetch: once more at once, to see it is the same
      if [[ -z "$prev" ]]; then prev="$sum"; continue; fi
      last="the sum changed between two fetches ($prev, then $sum)" prev="$sum"
    else
      last="$REPLY" prev=""
    fi
    if [[ -n "$once" ]] || (( EPOCHSECONDS - start + every > limit )); then
      rm -rf -- "$dir"
      REPLY="$VR_TARBALL: $last"
      [[ -n "$once" ]] || REPLY+=" (for ${limit}s; ANFS_VRM_WAIT_TIMEOUT): freeze again to try again"
      return 1
    fi
    sleep "$every"
  done
}

_vr_do_formula() {
  local i="$1" tap cur new rel remote branch f sha
  local -a files=()
  [[ "$VR_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    { VR_DETAIL="$VR_VERSION is a pre-release: a formula is set to releases only"; return 1; }
  [[ -n "${VP_FDIR[$i]}" ]] || _vr_locate || true
  [[ -n "${VP_FDIR[$i]}" ]] || { _vr_missing; VR_DETAIL="$REPLY"; return 1; }
  tap="${VP_FDIR[$i]}" rel="${VP_FFILE[$i]}"
  read -r -a files <<< "$rel"
  remote="${VP_FREMOTE[$i]}" branch="${VP_FBRANCH[$i]}"
  for f in "${files[@]}"; do
    [[ -f "$tap/$f" ]] || { VR_DETAIL="$f: no such file in ${VP_FREPO[$i]} ($(anfs_display "$tap"))"; return 1; }
  done
  cur=$(git -C "$tap" symbolic-ref -q --short HEAD 2>/dev/null) || cur=""
  [[ "$cur" == "$branch" ]] || { VR_DETAIL="$(anfs_display "$tap") is on ${cur:-a detached HEAD}, not $branch"; return 1; }
  for f in "${files[@]}"; do
    [[ -z "$(git -C "$tap" status --porcelain --untracked-files=no -- "$f" 2>/dev/null)" ]] ||
      { VR_DETAIL="$(anfs_display "$tap/$f") has changes of its own: commit or stash them"; return 1; }
  done
  _vr_tarball_sum "$i" || { VR_DETAIL="$REPLY"; return 1; }
  sha="$REPLY"
  # every formula's text first, so one that cannot be set changes none
  local -A text=()
  for f in "${files[@]}"; do
    text[$f]=$(_vr_formula_text "$tap/$f" "$VR_TARBALL" "$sha" "$VR_VERSION") || { VR_DETAIL="$REPLY"; return 1; }
  done
  for f in "${files[@]}"; do
    printf '%s\n' "${text[$f]}" > "$tap/$f.vrm" && mv -f -- "$tap/$f.vrm" "$tap/$f" || { VR_DETAIL="cannot write $(anfs_display "$tap/$f")"; return 1; }
  done
  if ! git -C "$tap" diff --quiet -- "${files[@]}"; then
    VR_OUT=$(git -C "$tap" commit --no-verify -q -m "release $VR_NAME $VR_VERSION: ${rel// /, }" --only -- "${files[@]}" 2>&1) ||
      { VR_DETAIL="the commit in $(anfs_display "$tap") failed: $VR_OUT"; return 1; }
  fi
  VR_OUT=$(git -C "$tap" push --no-verify -q "$remote" "refs/heads/$branch" 2>&1) ||
    { VR_DETAIL="git -C $(anfs_display "$tap") push $remote $branch failed: ${VR_OUT//$'\n'/ }"; return 1; }
  VR_DETAIL="${VP_FREPO[$i]} ${rel// /, }: $VR_TARBALL, sha256 ${sha:0:12}, pushed to $remote $branch"
}

# What the formula step would do, said (freeze -n, cut -n): the new formula and the commands; the
# tarball's sum when it can be fetched now, else a placeholder
_vr_formula_plan() {
  local i="$1" f sha tap rel line
  local -a files=()
  if [[ ! "$VR_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    anfs_item "${VP_NAME[$i]}" "would stop" "formula: $VR_VERSION is a pre-release: a formula is set to releases only"; return 0
  fi
  [[ -n "${VP_FDIR[$i]}" ]] || { _vr_missing; anfs_item "${VP_NAME[$i]}" "would stop" "formula: $REPLY"; return 0; }
  tap="${VP_FDIR[$i]}" rel="${VP_FFILE[$i]}"
  read -r -a files <<< "$rel"
  for f in "${files[@]}"; do
    [[ -f "$tap/$f" ]] || { anfs_item "${VP_NAME[$i]}" "would stop" "formula: $f: no such file in ${VP_FREPO[$i]}"; return 0; }
  done
  if _vr_tarball_sum "$i" once; then sha="$REPLY"
  else
    _vr_tarball_url "$i" "$VR_VERSION" && VR_TARBALL="$REPLY" || { anfs_item "${VP_NAME[$i]}" "would stop" "formula: $REPLY"; return 0; }
    sha="<the sha256 of $VR_TARBALL, once the tag is pushed>"
  fi
  anfs_item "${VP_NAME[$i]}" "would set" "formula: ${VP_FREPO[$i]} ${rel// /, } ($(anfs_display "$tap")) to $VR_TARBALL"
  {
    for f in "${files[@]}"; do
      echo "--- $f, as it would be:"
      _vr_formula_text "$tap/$f" "$VR_TARBALL" "$sha" "$VR_VERSION" || echo "($REPLY)"
    done
    echo "--- the commands:"
    echo "  curl -fsSL '$VR_TARBALL' | shasum -a 256"
    echo "  git -C $(anfs_display "$tap") commit -m 'release $VR_NAME $VR_VERSION: ${rel// /, }' --only -- $rel"
    echo "  git -C $(anfs_display "$tap") push ${VP_FREMOTE[$i]} ${VP_FBRANCH[$i]}"
  } | sed 's/^/    /' | while IFS= read -r line; do anfs_info "$line"; done
}

# True when no part holds the release resource: it lives in a source of its own (rws's, in
# rws/extensions; its part the provider's repo)
_vr_def_outside() {
  local i
  for i in "${!VP_NAME[@]}"; do [[ -z "$(_vr_def_in "$i")" ]] || return 1; done
}

# The release resource's version when no part holds it (anfs-5a2ey; a part that holds it sets it in
# its versions step): set to the release's where the file lives, that file alone committed in its
# repo, never pushed (its source's: pushed as the source is). Freeze's step resource, of part -,
# after the parts
_vr_do_resource() {
  local v="$VR_VERSION" top="" rel
  if [[ "$(anfs_meta_read "$VR_FILE" version)" == "$v" ]]; then
    VR_DETAIL="nothing to set: $(anfs_display "$VR_FILE") is $v"; return 0
  fi
  if top=$(git -C "${VR_FILE%/*}" rev-parse --show-toplevel 2>/dev/null) && [[ -n "$top" ]]; then
    top=$(cd -P "$top" && pwd -P)
    rel="$(cd -P "${VR_FILE%/*}" && pwd -P)/${VR_FILE##*/}" rel="${rel#"$top"/}"
    [[ -z "$(git -C "$top" status --porcelain -- "$rel" 2>/dev/null)" ]] ||
      { VR_DETAIL="$(anfs_display "$VR_FILE") has changes of its own: commit them, then freeze again"; return 1; }
  else
    top=""
  fi
  anfs_meta_write "$VR_FILE" version "$v" || { VR_DETAIL="$(anfs_display "$VR_FILE"): not written"; return 1; }
  if [[ -z "$top" ]]; then VR_DETAIL="$(anfs_display "$VR_FILE") set to $v (in no git repo: nothing committed)"; return 0; fi
  VR_OUT=$(git -C "$top" commit --no-verify -q -m "release $VR_NAME $v: version" --only -- "$rel" 2>&1) ||
    { VR_DETAIL="the commit in $(anfs_display "$top") failed: ${VR_OUT//$'\n'/ }"; return 1; }
  VR_DETAIL="$(anfs_display "$VR_FILE") set to $v, committed in $(anfs_display "$top") (not pushed: push it as its source is)"
}

# Run step <step> of part <i> (-: the release's own, as resource) unless it is done; 1 (recorded,
# and said) when it fails
_vr_run_step() {
  local i="$1" step="$2" part="-"
  [[ "$i" == - ]] || part="${VP_NAME[$i]}"
  VR_DETAIL="" VR_OUTCOME=ok VR_OUT=""
  if _vr_step_done freeze "$part" "$step"; then
    anfs_item "$part" done "$step: $(jq -r --arg p "$part" --arg t "$step" '.steps[] | select(.stage == "freeze" and .part == $p and .step == $t) | .detail' <<< "$VST")"
    return 0
  fi
  if "_vr_do_$step" "$i"; then
    # nothing done is none, but a step gone on past stays waived (ci: required's no run, -y)
    [[ "$VR_OUTCOME" != ok ]] || [[ "$VR_DETAIL" != "nothing to set"* && "$VR_DETAIL" != "no "* ]] || VR_OUTCOME=none
    _vr_step freeze "$part" "$step" "$VR_OUTCOME" "$VR_DETAIL"
    anfs_item "$part" "$step" "$VR_DETAIL"
    return 0
  fi
  _vr_step freeze "$part" "$step" failed "$VR_DETAIL"
  anfs_item "$part" failed "$step: $VR_DETAIL"
  return 1
}

# The steps part <i> needs, in order, one a line
_vr_part_steps() {
  local i="$1"
  echo ci
  [[ "${VP_VERS[$i]}" == own ]] || echo versions
  [[ "$VR_PERF" != true || -z "$(_vr_def_in "$i")" ]] || echo perf
  [[ -z "${VP_PINS[$i]}" ]] || echo pins
  [[ "${VP_NAME[$i]}" != "$VR_NOTES_PART" ]] || echo notes
  echo tag
  echo push
  [[ -z "${VP_SUMS[$i]}" ]] || echo artifacts
  [[ -z "${VP_FREPO[$i]}" ]] || echo formula
}
