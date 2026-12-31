#!/usr/bin/env bash
# anfs: a clone's tracked files, read-only (anfs-sgokm): what `anfs file show` serves, the anfs
# ui's /<org>/sources/<label>/<path> and /<org>/<space>/repos/<repo>/<path> pages. A path of the
# clone is read only when git tracks it (git ls-files: the index), as the working tree has it now:
# never an untracked or ignored file (.env, local.env), never outside the clone, no link followed
# (a tracked link, or a link in the working tree where the index has a directory), and a file
# whose name or content looks like a secret's is refused with a note, its bytes never read out.
#
#   anfs_tracked_show <root> <path>   the detail of <path> in the clone at <root> (its top; "" for
#                                     the top itself), as fields (detail.sh): path, kind (file,
#                                     dir), type, size, lines, binary, refused and note, and a
#                                     file's content (base64, --json only) or a directory's
#                                     entries (name, kind: file, dir, link or submodule; secret:
#                                     its name is a secret's). The caller adds its own fields and
#                                     prints it (anfs_detail). Fails 64 on a path that is no
#                                     clean relative path, 66 on one git does not track (an
#                                     untracked file and a missing one alike: nothing says which),
#                                     69 on a root that is no clone's top
#   anfs_tracked_secret_name <rel>    0 when a path's name is a secret's (_ANFS_TRACKED_NAMES on its
#                                     last segment, _ANFS_TRACKED_DIRS on any other)
#   anfs_tracked_secret_content <f>   0 when the file holds a private key or a known token's shape
#                                     (_ANFS_TRACKED_CONTENT); nothing of it is printed
#
# The secrets check is a name pattern and a short list of token shapes, core's own (core names no
# scanner a source ships): it refuses more than it must, never less than it knows. A refusal is a
# note, not an error: the page says why the file is not shown.
#
# ANFS_FILE_MAX: the largest file read out, in bytes (a larger one is refused with a note).
#
# Functions only, the bash floor (5.2: lib/anfs/bash.sh); needs detail.sh (cli.sh sources it).

# A file's name that is a secret's, case-insensitive (the last segment of its path)
_ANFS_TRACKED_NAMES=('.env' '.env.*' '*.env' '*.pem' '*.key' '*key*' '*credential*' '*secret*' '*.p12'
  '*.pfx' '*.keystore' '*.jks' '*.kdbx' 'id_rsa*' 'id_dsa*' 'id_ecdsa*' 'id_ed25519*' '.netrc' '.npmrc'
  '.pypirc' '.pgpass' '*.tfvars' '*.tfstate' '*.tfstate.*')
# A directory's name whose files are all a secret's
_ANFS_TRACKED_DIRS=('.ssh' '.gnupg' '*credential*' '*secret*')
# What a file holding a secret has in it (extended regular expressions): a private key, and the
# shapes of the tokens most often committed by mistake
_ANFS_TRACKED_CONTENT=(
  '-----BEGIN[ A-Z0-9]*PRIVATE KEY'
  '(AKIA|ASIA)[0-9A-Z]{16}'
  'gh[pousr]_[A-Za-z0-9]{36}'
  'github_pat_[A-Za-z0-9_]{60,}'
  'xox[abposr]-[0-9A-Za-z-]{10,}'
  'sk_live_[0-9A-Za-z]{20,}'
  'AIza[0-9A-Za-z_-]{35}'
  'sk-ant-[A-Za-z0-9_-]{20,}'
  'glpat-[0-9A-Za-z_-]{20}'
  'tskey-[a-z]+-[0-9A-Za-z-]{10,}'
  'npm_[0-9A-Za-z]{36}'
)
# The media types a file is served as by its extension (images; the rest is text or bytes)
declare -gA _ANFS_TRACKED_MEDIA=([png]=image/png [jpg]=image/jpeg [jpeg]=image/jpeg [gif]=image/gif
  [webp]=image/webp [svg]=image/svg+xml [ico]=image/x-icon [pdf]=application/pdf)

anfs_tracked_secret_name() {
  local rel="${1,,}" seg p last="${1##*/}"
  last="${last,,}"
  for p in "${_ANFS_TRACKED_NAMES[@]}"; do
    # shellcheck disable=SC2053
    [[ "$last" != $p ]] || return 0
  done
  [[ "$rel" == */* ]] || return 1
  local -a segs=()
  IFS=/ read -ra segs <<< "${rel%/*}"
  for seg in "${segs[@]}"; do
    for p in "${_ANFS_TRACKED_DIRS[@]}"; do
      # shellcheck disable=SC2053
      [[ "$seg" != $p ]] || return 0
    done
  done
  return 1
}

anfs_tracked_secret_content() {
  local p
  local -a args=()
  for p in "${_ANFS_TRACKED_CONTENT[@]}"; do args+=(-e "$p"); done
  LC_ALL=C grep -E -q -a "${args[@]}" -- "$1" 2>/dev/null
}

# git in the clone, and only it: no repository the environment names, no fsmonitor hook run
_anfs_tracked_git() {
  local root="$1"
  shift
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_NAMESPACE \
    -u GIT_COMMON_DIR -u GIT_ALTERNATE_OBJECT_DIRECTORIES \
    git -c core.fsmonitor=false -c core.quotePath=false -C "$root" "$@"
}

# Whether <rel> is a clean relative path into REPLY (its segments joined by /, "" for the top):
# no leading /, no . or .. segment, no control character, no .git segment
_anfs_tracked_rel() {
  local rel="$1" seg out=""
  [[ "$rel" != /* && ! "$rel" =~ [[:cntrl:]] ]] || return 1
  local -a segs=()
  IFS=/ read -ra segs <<< "$rel"
  for seg in "${segs[@]}"; do
    [[ -n "$seg" ]] || continue
    [[ "$seg" != . && "$seg" != .. && "${seg,,}" != .git ]] || return 1
    out+="${out:+/}$seg"
  done
  REPLY="$out"
}

# Whether no segment of <rel> under <root> is a link in the working tree, and its directory,
# followed by cd -P, is <root> or under it
_anfs_tracked_inside() {
  local root="$1" rel="$2" at="$1" seg dir="$1"
  local -a segs=()
  IFS=/ read -ra segs <<< "$rel"
  for seg in "${segs[@]}"; do
    at+="/$seg"
    [[ ! -L "$at" ]] || return 1
  done
  [[ "$rel" != */* ]] || dir="$root/${rel%/*}"
  anfs_canon_reply "$dir"
  [[ "$REPLY" == "$root" || "$REPLY" == "$root"/* ]]
}

anfs_tracked_show() {
  local root="$1" want="$2" rel top line mode p rest name kind max size n f type
  anfs_canon_reply "$root"; root="$REPLY"
  top=$(_anfs_tracked_git "$root" rev-parse --show-toplevel 2>/dev/null) || top=""
  [[ -n "$top" ]] && anfs_canon_reply "$top" && [[ "$REPLY" == "$root" ]] ||
    anfs_fail 69 "$(anfs_display "$root") is not a clone's top"
  _anfs_tracked_rel "$want" || cli_usage_err "$want: a path inside the clone (no /, . or .. at its start, no .git)"
  rel="$REPLY"
  # what the index holds at rel: the one entry that is it (a file), else the entries under it
  local -a entries=()
  mapfile -d '' -t entries < <(_anfs_tracked_git "$root" ls-files -s -z -- ":(literal)${rel:-.}" 2>/dev/null)
  local file_mode=""
  for line in "${entries[@]}"; do
    p="${line#*$'\t'}"
    [[ "$p" != "$rel" ]] || { file_mode="${line%% *}"; break; }
  done
  if [[ -z "$file_mode" && ${#entries[@]} -eq 0 ]]; then
    anfs_fail 66 "no tracked file or directory '${rel:-.}' here"
  fi
  anfs_field path "${rel:-.}"
  if ! _anfs_tracked_inside "$root" "$rel"; then
    anfs_field kind link
    anfs_field refused true
    anfs_field note "a link in the working tree: not followed"
    return 0
  fi
  if [[ -n "$file_mode" ]]; then
    case "$file_mode" in
      120000) anfs_field kind link; anfs_field refused true; anfs_field note "a link: not followed"; return 0 ;;
      160000) anfs_field kind submodule; anfs_field refused true; anfs_field note "a submodule: its own repository"; return 0 ;;
    esac
    anfs_field kind file
    f="$root/$rel"
    if [[ ! -f "$f" || -L "$f" ]]; then
      anfs_field refused true; anfs_field note "not in the working tree (deleted, or not a file)"; return 0
    fi
    if anfs_tracked_secret_name "$rel"; then
      anfs_field refused true; anfs_field note "its name is a secret's (.env, *.pem, *key*, credentials...): not shown"; return 0
    fi
    size=$(wc -c < "$f"); size="${size//[[:space:]]/}"
    anfs_field size "$size"
    max="${ANFS_FILE_MAX:-1048576}"
    [[ "$max" =~ ^[0-9]+$ ]] || cli_usage_err "ANFS_FILE_MAX=$max: a number of bytes"
    if (( size > max )); then
      anfs_field refused true; anfs_field note "$size bytes, over ANFS_FILE_MAX ($max): not shown"; return 0
    fi
    if anfs_tracked_secret_content "$f"; then
      anfs_field refused true; anfs_field note "it holds what looks like a private key or a token: not shown"; return 0
    fi
    n=$(head -c 8192 -- "$f" | LC_ALL=C tr -dc '\000' | wc -c); n="${n//[[:space:]]/}"
    name="${rel##*/}"; [[ "$name" == *.* ]] && type="${name##*.}" || type=""
    type="${_ANFS_TRACKED_MEDIA[${type,,}]:-}"
    if [[ -z "$type" ]]; then
      if (( n > 0 )); then type=application/octet-stream; else type=text/plain; fi
    fi
    anfs_field type "$type"
    if (( n > 0 )); then anfs_field binary true; else
      anfs_field binary false
      n=$(wc -l < "$f"); n="${n//[[:space:]]/}"
      anfs_field lines "$n"
    fi
    anfs_field refused false
    if anfs_json_on; then anfs_field content "$(base64 < "$f" | tr -d '\n')"; fi
    return 0
  fi
  # a directory: its entries, one level, directories first, each by name
  anfs_field kind dir
  anfs_field refused false
  local pre="${rel:+$rel/}"
  local -A seen=()
  local -a dirs=() files=()
  for line in "${entries[@]}"; do
    mode="${line%% *}" p="${line#*$'\t'}"
    [[ "$p" == "$pre"* ]] || continue
    rest="${p#"$pre"}"
    if [[ "$rest" == */* ]]; then
      name="${rest%%/*}"
      [[ -z "${seen[$name]:-}" ]] || continue
      seen[$name]=dir dirs+=("$name")
    else
      case "$mode" in 120000) kind=link ;; 160000) kind=submodule ;; *) kind=file ;; esac
      seen[$rest]=$kind files+=("$rest")
    fi
  done
  # directories first (0), then the rest (1), each by name
  local -a sorted=()
  mapfile -t sorted < <({ for name in "${dirs[@]}"; do printf '0\t%s\n' "$name"; done
    for name in "${files[@]}"; do printf '1\t%s\n' "$name"; done; } | LC_ALL=C sort)
  local note
  for line in "${sorted[@]}"; do
    name="${line#*$'\t'}" kind="${seen[$name]}" note=""
    [[ "$kind" == file ]] || note="$kind"
    if anfs_tracked_secret_name "$pre$name"; then f=true note+="${note:+, }secret: not shown"; else f=false; fi
    anfs_entry entries "$name" "$note" kind="$kind" secret="$f"
  done
}
