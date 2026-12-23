#!/usr/bin/env bash
# ppm changed: the installed packages a commit range of a source touches, for the install after
# a merge (anfs-cmkek). Read-only: it runs git in the clone, reads the trackers and the packages'
# package.yml at the range's head, and installs nothing.
#
#   ppm changed <repo> <base>..<head>
#
# <repo> is a source (anfs/kernel, as anfs source list names it; an organisation alone is its
# default source, <org>/anfs) or a directory in one of the sources' clones or their worktrees (a
# job's), matched by git's common directory. The range is git's: what <head> changes since its
# merge base with <base> (git diff <base>...<head>), so a change the range makes and takes back
# is no change; <base>...<head> means the same.
#
# A package is <org>/<name> for a packages/<name>/ path the range changes, <org> the source's
# organisation (anfs/kernel's packages/pcm is anfs/pcm). Only an installed one is listed (its
# tracker, <installed>/<org>/<name>.yml, has a version), with its status:
#   install   ppm install <org>/<name> -y brings the change
#   by hand   its package.yml at <head> says so (meta: {install: {by_hand: <why>}}): installing it
#             restarts what the caller runs under (anfs/anfsd, anfs/nats: the bus), so the person
#             does it; the note is the why
#   gone      <head> has no packages/<name>/package.yml (the range removes or renames it): ppm
#             list says gone once the source is at <head>
# Rows: PACKAGE STATUS NOTE, in --json the source and the number of paths changed under it.

cmd_changed() {
  local repo="$1" range="$2" base head dir="" src="" org i common c name key mf why status note
  local us="$ANFS_US"
  local -a rows=() paths=()
  local -A files=()

  case "$range" in
    *...*) base="${range%%...*}" head="${range#*...}" ;;
    *..*) base="${range%%..*}" head="${range#*..}" ;;
    *) base="" head="" ;;
  esac
  [[ -n "$base" && -n "$head" && "$head" != .* ]] || cli_usage_err "changed: the range is <base>..<head> (main..cmkek), not '$range'"

  collect_repos
  # a source by its name (anfs/kernel), or an organisation's default source (anfs)
  for i in ${ANFS_SRC_SOURCES[@]+"${!ANFS_SRC_SOURCES[@]}"}; do
    if [[ "${ANFS_SRC_SOURCES[$i]}" == "$repo" || "${ANFS_SRC_SOURCES[$i]}" == "$repo/$GITSRC_DEFAULT_DIR" ]]; then
      src="${ANFS_SRC_SOURCES[$i]}" org="${ANFS_SRC_NAMES[$i]}" dir="${ANFS_SRC_DIRS[$i]}"
      break
    fi
  done
  # a directory: the source whose clone shares its git directory (the clone, or a worktree of it)
  if [[ -z "$src" && -d "$repo" ]]; then
    common=$(_ppm_changed_common "$repo") ||
      anfs_die_next "anfs source list" "changed: $(anfs_display "$repo") is in no git repository"
    for i in ${ANFS_SRC_DIRS[@]+"${!ANFS_SRC_DIRS[@]}"}; do
      [[ -d "${ANFS_SRC_DIRS[$i]}" ]] || continue
      c=$(_ppm_changed_common "${ANFS_SRC_DIRS[$i]}") || continue
      if [[ "$c" == "$common" ]]; then
        src="${ANFS_SRC_SOURCES[$i]}" org="${ANFS_SRC_NAMES[$i]}" dir="$repo"
        break
      fi
    done
    [[ -n "$src" ]] ||
      anfs_die_next "anfs source list" "changed: $(anfs_display "$repo") is no clone of a source that holds packages"
  fi
  [[ -n "$src" ]] || anfs_die_next "anfs source list" "changed: '$repo' is no source that holds packages, nor a directory"

  local r
  for r in "$base" "$head"; do
    git -C "$dir" rev-parse -q --verify "$r^{commit}" >/dev/null 2>&1 ||
      anfs_die "changed: $src has no commit '$r'"
  done
  git -C "$dir" merge-base "$base" "$head" >/dev/null 2>&1 ||
    anfs_die "changed: $src: '$base' and '$head' have no common history"

  mapfile -d '' -t paths < <(git -C "$dir" diff --name-only -z --no-renames "$base...$head" -- ':(top)packages/')
  for c in ${paths[@]+"${paths[@]}"}; do
    c="${c#packages/}"
    [[ "$c" == */* ]] || continue
    name="${c%%/*}"
    files[$name]=$(( ${files[$name]:-0} + 1 ))
  done

  for name in $(printf '%s\n' "${!files[@]}" | LC_ALL=C sort); do
    key="$org/$name"
    _ppm_changed_installed "$key" || continue
    mf="packages/$name/package.yml"
    note=""
    if ! git -C "$dir" cat-file -e "$head:$mf" 2>/dev/null; then
      status=gone note="$head has no $mf"
    else
      why=$(git -C "$dir" show "$head:$mf" 2>/dev/null | yq -r '.meta.install.by_hand // ""' 2>/dev/null) || why=""
      if [[ -n "$why" ]]; then status="by hand" note="$why"
      else status=install
      fi
    fi
    rows+=("$key$us$status$us$note$us$src$us${files[$name]}")
  done

  {
    for r in ${rows[@]+"${rows[@]}"}; do anfs_row "$r"; done
  } | ANFS_TABLE_EMPTY="$src $base..$head changes no installed package" anfs_table

  # what follows, for a person at a terminal: the installs, in one command
  anfs_json_on || [[ "${ANFS_TABLE:-}" == json || ! -t 1 ]] || {
    local -a ins=()
    for r in ${rows[@]+"${rows[@]}"}; do
      IFS="$us" read -r key status _ <<< "$r"
      [[ "$status" != install ]] || ins+=("$key")
    done
    [[ ${#ins[@]} -eq 0 ]] || anfs_next "ppm install ${ins[*]} -y"
  }
}

# The absolute git common directory of a directory's repository (a worktree's is its clone's),
# its links resolved
_ppm_changed_common() {
  local c
  c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -d "$c" ]] || return 1
  (cd -P "$c" && pwd -P)
}

# True when <org>/<name> is installed: its tracker holds a version (one without is a seed)
_ppm_changed_installed() {
  local t="$PPM_INSTALLED_DIR/$1.yml"
  [[ -f "$t" ]] && grep -q '^version:' "$t"
}
