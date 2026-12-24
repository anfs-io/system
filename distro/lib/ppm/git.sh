#!/usr/bin/env bash
# ppm's part of the git group every tool has (lib/anfs/git.sh, anfs-0iq1y): its records are the
# packages (packages/<name>/), and it adds
#
#   git history list   VERSION: each record's version at the commit (its package.yml there), and
#                      was (--json): the one before it (the commit's parent's); - for none
#   git history show   each package's summary: its version's change, else how many files
#   git diff           the installed packages a commit range of a source touches, for the install
#                      after a merge (anfs-cmkek; it was ppm changed): PACKAGE STATUS NOTE
#   git check pre-commit   each staged package.yml is a YAML map, its categories a list and its
#                      description one line
#
# --repo is a source (anfs/kernel, as anfs source list names it; an organisation alone is its
# default source, <org>/anfs) or a directory in one of the sources' clones or their worktrees (a
# job's), matched by git's common directory; else any repository's directory (history, show,
# status: a source's is not needed). Default: the current directory.
#
# diff: the range is git's, what <head> changes since its merge base with <base> (git diff
# <base>...<head>), so a change the range makes and takes back is no change. A package is
# <org>/<name> for a packages/<name>/ path the range changes, <org> the source's organisation
# (anfs/kernel's packages/pcm is anfs/pcm). Only an installed one is listed (its tracker,
# <installed>/<org>/<name>.yml, has a version), with its status:
#   install   ppm install <org>/<name> -y brings the change
#   by hand   its package.yml at <head> says so (meta: {install: {by_hand: <why>}}): installing it
#             restarts what the caller runs under (anfs/anfsd, anfs/nats: the bus), so the person
#             does it; the note is the why
#   gone      <head> has no packages/<name>/package.yml (the range removes or renames it): ppm
#             list says gone once the source is at <head>
# Rows: PACKAGE STATUS NOTE, in --json the source and the number of paths changed under it.

CLI_GIT_COLUMNS="VERSION:versions[] :was[]"
CLI_GIT_DIFF_TABLE="PACKAGE:package STATUS:status NOTE:note :source :files#"
CLI_GIT_REPO_KIND=repo
CLI_GIT_REPO_HELP="A source (anfs/kernel; anfs: its default source) or a directory in its clone or a worktree"
ANFS_GIT_NONE="installed package"

# --repo: a source by its name, an organisation's default source, or a directory (the source
# whose clone shares its git directory, when one does)
cli_git_repo() {
  local repo="${CLI_OPT[repo]:-}" dir="" i common c
  collect_repos
  if [[ -n "$repo" ]]; then
    for i in ${ANFS_SRC_SOURCES[@]+"${!ANFS_SRC_SOURCES[@]}"}; do
      if [[ "${ANFS_SRC_SOURCES[$i]}" == "$repo" || "${ANFS_SRC_SOURCES[$i]}" == "$repo/$GITSRC_DEFAULT_DIR" ]]; then
        ANFS_GIT_SOURCE="${ANFS_SRC_SOURCES[$i]}" ANFS_GIT_ORG="${ANFS_SRC_NAMES[$i]}" dir="${ANFS_SRC_DIRS[$i]}"
        break
      fi
    done
  fi
  if [[ -z "$dir" ]]; then
    dir="${repo:-.}"
    [[ -d "$dir" ]] ||
      anfs_die_next "anfs source list" "git: '$repo' is no source that holds packages, nor a directory"
    common=$(_ppm_git_common "$dir") ||
      anfs_die_next "anfs source list" "git: $(anfs_display "$(cd "$dir" && pwd)") is in no git repository"
    for i in ${ANFS_SRC_DIRS[@]+"${!ANFS_SRC_DIRS[@]}"}; do
      [[ -d "${ANFS_SRC_DIRS[$i]}" ]] || continue
      c=$(_ppm_git_common "${ANFS_SRC_DIRS[$i]}") || continue
      if [[ "$c" == "$common" ]]; then
        ANFS_GIT_SOURCE="${ANFS_SRC_SOURCES[$i]}" ANFS_GIT_ORG="${ANFS_SRC_NAMES[$i]}"
        break
      fi
    done
  fi
  ANFS_GIT_DIR=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) ||
    anfs_die "git: $ANFS_GIT_SOURCE has no clone at $(anfs_display "$dir")"
  ANFS_GIT_LABEL="${ANFS_GIT_SOURCE:-$(anfs_display "$ANFS_GIT_DIR")}"
  # diff's packages are <org>/<name>: a source's
  [[ "${CLI_COMMAND:-}" != "git diff" || -n "$ANFS_GIT_SOURCE" ]] ||
    anfs_die_next "anfs source list" "git diff: $ANFS_GIT_LABEL is no clone of a source that holds packages"
}

# The absolute git common directory of a directory's repository (a worktree's is its clone's),
# its links resolved
_ppm_git_common() {
  local c
  c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -d "$c" ]] || return 1
  (cd -P "$c" && pwd -P)
}

# history list's VERSION and was: each record's package.yml at the commit and at its parent
cli_git_history_cells() { anfs_git_version_cells 'packages/%s/package.yml'; }

# history show: a package's version change at the commit, else nothing (how many files)
cli_git_show_summary() { anfs_git_version_summary 'packages/%s/package.yml' "$1" "$3"; }

# diff: the installed packages of the records the range changes, and what each needs
cli_git_diff_needs() {
  local -a recs=() mf=() kept=()
  local r name status files note why i=0 org="$ANFS_GIT_ORG" src="$ANFS_GIT_SOURCE"
  while IFS="$ANFS_US" read -r name status files; do
    [[ -n "$name" ]] || continue
    _ppm_git_installed "$org/$name" || continue
    recs+=("$name$ANFS_US$files")
  done
  [[ ${#recs[@]} -gt 0 ]] || return 0
  # each package.yml at the range's head, in one cat-file: there or not, and whether it says
  # by_hand (read with yq only then)
  mapfile -t mf < <(for r in "${recs[@]}"; do printf '%s:packages/%s/package.yml\n' "$ANFS_GIT_HEAD" "${r%%"$ANFS_US"*}"; done |
    git -C "$ANFS_GIT_DIR" cat-file --batch 2>/dev/null | LC_ALL=C awk '
      state == 0 { if ($NF == "missing" || $2 != "blob") { print "missing"; next } size = $3 + 0; got = 0; bh = 0; state = (size ? 1 : 2); if (!size) print "blob"; next }
      state == 1 { if ($0 ~ /by_hand:/) bh = 1; got += length($0) + 1; if (got >= size) { print (bh ? "by_hand" : "blob"); state = (got > size ? 0 : 2) } next }
      state == 2 { state = 0 }')
  for r in "${recs[@]}"; do
    name="${r%%"$ANFS_US"*}" files="${r#*"$ANFS_US"}" note="" why=""
    case "${mf[i]:-missing}" in
      missing) status=gone note="$ANFS_GIT_HEAD has no packages/$name/package.yml" ;;
      by_hand)
        why=$(git -C "$ANFS_GIT_DIR" show "$ANFS_GIT_HEAD:packages/$name/package.yml" 2>/dev/null |
          yq -r '.meta.install.by_hand // ""' 2>/dev/null) || why=""
        if [[ -n "$why" ]]; then status="by hand" note="$why"; else status=install; fi
        ;;
      *) status=install ;;
    esac
    i=$(( i + 1 ))
    anfs_row "$org/$name" "$status" "$note" "$src" "$files"
  done
}

# diff, for a person at a terminal: the installs, in one command
cli_git_diff_end() {
  local row key status
  local -a ins=()
  anfs_json_on || [[ "${ANFS_TABLE:-}" == json || ! -t 1 ]] && return 0
  while IFS="$ANFS_US" read -r key status _; do
    [[ "$status" != install ]] || ins+=("$key")
  done <<< "$ANFS_GIT_ROWS"
  [[ ${#ins[@]} -eq 0 ]] || anfs_next "ppm install ${ins[*]} -y"
}

# True when <org>/<name> is installed: its tracker holds a version (one without is a seed)
_ppm_git_installed() {
  local t="$PPM_INSTALLED_DIR/$1.yml"
  [[ -f "$t" ]] && grep -q '^version:' "$t"
}

# pre-commit (core's pre-commit piece's manifest rules, anfs-0iq1y): a package the commit
# touches keeps its package.yml (one deleted on its own is refused; a package deleted whole is
# not), and each staged package.yml is a manifest ppm can read: a YAML map, categories (when
# there) a list, description one line of text (that part needs yq). A repo with no package
# staged is not checked
cli_git_check_pre_commit() {
  local yml p bad="" missing=""
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    git cat-file -e ":packages/$p/package.yml" 2>/dev/null && continue
    [[ -n "$(git ls-files -- ":(top,literal)packages/$p/" 2>/dev/null | head -n 1)" ]] || continue
    missing+=$'\n'"  packages/$p/package.yml"
  done < <(git diff --cached --name-only -- ':(top,glob)packages/*/**' 2>/dev/null | awk -F/ 'NF > 2 { print $2 }' | sort -u)
  if [[ -n "$missing" ]]; then
    echo "ppm: a package needs its package.yml; missing:$missing" >&2
    return 1
  fi
  command -v yq >/dev/null 2>&1 || return 0
  while IFS= read -r yml; do
    [[ "$yml" == packages/*/package.yml && "${yml#packages/*/}" == package.yml ]] || continue
    git show ":$yml" 2>/dev/null | yq -e 'tag == "!!map" and ((.categories // []) | tag == "!!seq") and
        ((.description // "") | (tag == "!!str" and (test("\n") | not)))' >/dev/null 2>&1 ||
      bad+=$'\n'"  $yml (a YAML map; categories, if present, a list; description one line of text)"
  done < <(git diff --cached --name-only --diff-filter=ACMR -- ':(top,glob)packages/*/package.yml' 2>/dev/null)
  [[ -n "$bad" ]] || return 0
  echo "ppm: not a valid manifest:$bad" >&2
  return 1
}
