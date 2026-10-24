#!/usr/bin/env bash
# anfs: real files in a target (what link.sh is for links). For now one operation, copy-if-missing,
# for the files: of a package.yml or a space.yml (lib/anfs/manifest.sh): a copy is made when
# nothing is there and never again, so once made it is the user's. This is also where the shared
# file operations of the `file` command group go (linker plan 03).
#
# BOOTSTRAP SET: install.sh sources this under whatever bash started it, which on a vanilla Mac is
# 3.2. Keep it parseable and runnable there: no bash 4+ syntax (see bash.sh). Functions only, no
# yq. Needs link.sh (sourced first): what is on the way to a target is judged as it judges it.
#
# The plan prints one line per file, "<state><TAB><path>", plus "<TAB><detail>" for in the way:
#   missing     nothing there: apply copies it (with its mode; the directories made)
#   present     a regular file with the same bytes
#   differs     a regular file with other bytes: information only, never touched, -f or not
#   in the way  a directory, a link of any kind, or an obstacle on the way (a file where a
#               directory goes, a link out of the target, a directory link into the sources)
#   skip        in the skip set
#
#   anfs_files_plan  <from> <to> <files-file> [skip-file]   print the plan; 1 on any in the way
#   anfs_files_apply <from> <to> <files-file> [skip-file]   the plan, then each missing file copied;
#                                                           nothing on an in the way
#
# A copy is written beside the target under a temporary name and moved into place only if nothing
# appeared there meanwhile (a hard link, which fails on an existing name). One cmp per file that
# exists; no fork for a missing one.
#
# Exit codes: 0 done; 1 in the way (nothing copied); 2 refused (a name with a newline or a tab, or a
# path the list names that <from> does not have as a file).
#
# And the two file operations the state writers share (lib/anfs/report.sh, lib/anfs/lease.sh):
#
#   anfs_lock <lock dir> [tries]     a mkdir lock: the directory made, the taker's pid inside
#                                    (pid). One held by a dead pid is broken (under <lock>.break,
#                                    so two breakers never remove a lock just taken). Tries every
#                                    0.1 s, 100 times by default; 1 when it is held all that time
#                                    (ANFS_LOCK_WHY "held by pid N"), or at once when it cannot be
#                                    made at all ("in a directory that is not writable")
#   anfs_unlock <lock dir>           removes it
#   anfs_write_atomic <file> <text> [mode]
#                                    <text> as the file's bytes, atomically: a temp file in the
#                                    same directory, its mode (chmod, when given), fsync, then
#                                    rename. A reader sees the old bytes or the new, never part of
#                                    them, never no file. fsync: `sync -- FILE` where coreutils has
#                                    the file form (Linux), perl's IO::Handle->sync where it does
#                                    not (macOS: one perl does the mode, fsync and rename). 1 on any
#                                    failure, the file untouched

# The plan, printed; the files to copy left in _ANFS_CP, one per line
_anfs_files_classify() {
  local from="$1" to="$2" files="$3" skipf="${4:-}" nl='
' tab='	' skip="" f d name dest cto list rc=0 lastd
  lastd="$nl" _ANFS_CP=""
  [ -d "$from" ] || { echo "anfs: files: no directory $from" >&2; return 2; }
  [ -z "$skipf" ] || skip="$nl$(cat "$skipf" 2>/dev/null)$nl"
  list=$(cat "$files") || return 2
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in
      *"$tab"*) echo "anfs: files: a file name with a tab cannot be copied: $from/$f" >&2; return 2 ;;
    esac
    if [ ! -f "$from/$f" ]; then
      echo "anfs: files: not a file in $from: $f" >&2
      return 2
    fi
  done <<EOF
$list
EOF
  _anfs_link_canon "$to"; cto="$_ANFS_P"
  _anfs_link_sources

  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$skip" in
      *"$nl$f$nl"*) printf 'skip\t%s\n' "$f"; continue ;;
    esac
    case "$f" in
      */*) d="${f%/*}" name="${f##*/}" ;;
      *) d=. name="$f" ;;
    esac
    if [ "$d" != "$lastd" ]; then
      lastd="$d"
      _anfs_link_dir "$cto" "$d" || _ANFS_D=""
    fi
    if [ -z "$_ANFS_D" ]; then
      printf 'in the way\t%s\t%s\n' "$f" "$_ANFS_WHY"; rc=1; continue
    fi
    dest="$_ANFS_D/$name"
    if [ -L "$dest" ]; then
      printf 'in the way\t%s\t%s\n' "$f" "a link"; rc=1
    elif [ -d "$dest" ]; then
      printf 'in the way\t%s\t%s\n' "$f" "a directory"; rc=1
    elif [ -e "$dest" ]; then
      if cmp -s -- "$from/$f" "$dest"; then printf 'present\t%s\n' "$f"
      else printf 'differs\t%s\n' "$f"; fi
    else
      printf 'missing\t%s\n' "$f"
      _ANFS_CP="$_ANFS_CP$f$nl"
    fi
  done <<EOF
$list
EOF
  return $rc
}

# Usage: anfs_files_plan <from> <to> <files-file> [skip-file]
anfs_files_plan() {
  _anfs_files_classify "$@"
}

# Usage: anfs_files_apply <from> <to> <files-file> [skip-file]
anfs_files_apply() {
  local from="$1" to="$2" rc=0 f dest tmp
  _anfs_files_classify "$@" || rc=$?
  [ "$rc" -eq 0 ] || return "$rc"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    dest="$to/$f"
    mkdir -p -- "${dest%/*}" || return 1
    tmp="${dest%/*}/.${dest##*/}.anfs-copy.$$"
    rm -f -- "$tmp"
    cp -p -- "$from/$f" "$tmp" || { rm -f -- "$tmp"; return 1; }
    # into place only if nothing is there now: ln fails on an existing name, mv would not
    if ! ln -- "$tmp" "$dest" 2>/dev/null; then
      printf 'in the way\t%s\t%s\n' "$f" "it appeared while copying" >&2
      rc=1
    fi
    rm -f -- "$tmp"
  done <<EOF
$_ANFS_CP
EOF
  return $rc
}

# --- locks and atomic writes ------------------------------------------------------------------

# Usage: anfs_lock <lock dir> [tries]
anfs_lock() {
  local lock="$1" tries="${2:-100}" i=0 pid me="${BASHPID:-$$}"
  ANFS_LOCK_WHY=""
  while [ "$i" -lt "$tries" ]; do
    if mkdir -- "$lock" 2>/dev/null; then
      printf '%s\n' "$me" > "$lock/pid"
      return 0
    fi
    if [ ! -d "$lock" ]; then
      # not EEXIST: the parent is missing or cannot be written (it may have just been removed:
      # one more try)
      [ ! -d "${lock%/*}" ] || [ -w "${lock%/*}" ] || { ANFS_LOCK_WHY="in a directory that is not writable"; return 1; }
    else
      pid=$(cat "$lock/pid" 2>/dev/null) || pid=""
      case "$pid" in
        ""|*[!0-9]*) ;;
        *)
          if ! kill -0 "$pid" 2>/dev/null && ! _anfs_pid_eperm "$pid"; then
            # Break it under a guard, and only if it is still the dead pid's
            if mkdir -- "$lock.break" 2>/dev/null; then
              printf '%s\n' "$me" > "$lock.break/pid"
              [ "$(cat "$lock/pid" 2>/dev/null)" != "$pid" ] || rm -rf -- "$lock"
              rm -rf -- "$lock.break"
              continue
            fi
            # a breaker that died between its two steps
            pid=$(cat "$lock.break/pid" 2>/dev/null) || pid=""
            case "$pid" in
              ""|*[!0-9]*) ;;
              *) kill -0 "$pid" 2>/dev/null || _anfs_pid_eperm "$pid" || rm -rf -- "$lock.break" ;;
            esac
          fi ;;
      esac
    fi
    i=$((i + 1))
    sleep 0.1
  done
  ANFS_LOCK_WHY="held${pid:+ by pid $pid}"
  return 1
}

anfs_unlock() { rm -rf -- "$1"; }

# Whether kill -0 <pid> failed for want of permission (the process exists: another user's)
_anfs_pid_eperm() {
  case "$(kill -0 "$1" 2>&1)" in *ermitted*|*EPERM*) return 0 ;; esac
  return 1
}

# Usage: anfs_write_atomic <file> <text> [mode]
anfs_write_atomic() {
  local f="$1" text="$2" mode="${3:-}" tmp
  tmp="${f%/*}/.${f##*/}.$$.${RANDOM}.tmp"
  [ "$f" != "${f%/*}" ] || tmp=".$f.$$.${RANDOM}.tmp"
  { printf '%s' "$text" > "$tmp"; } 2>/dev/null || { rm -f -- "$tmp" 2>/dev/null; return 1; }
  case "${OSTYPE:-}" in
    darwin*)
      # one process for the three steps: a renewal every 30 s stays cheap
      perl -MIO::Handle -e 'my ($t, $f, $m) = @ARGV; if ($m ne "") { chmod(oct($m), $t) or exit 1 }
        open(my $h, "<", $t) or exit 1; $h->sync or exit 1; close $h; rename($t, $f) or exit 1' \
        "$tmp" "$f" "$mode" 2>/dev/null || { rm -f -- "$tmp"; return 1; } ;;
    *)
      if [ -n "$mode" ]; then chmod "$mode" "$tmp" 2>/dev/null || { rm -f -- "$tmp"; return 1; }; fi
      _anfs_fsync "$tmp" || { rm -f -- "$tmp"; return 1; }
      mv -f -- "$tmp" "$f" 2>/dev/null || { rm -f -- "$tmp"; return 1; } ;;
  esac
}

# fsync(2) one file: coreutils' sync takes a file (Linux); macOS's takes none, so perl does it
_anfs_fsync() {
  case "${OSTYPE:-}" in
    darwin*) perl -MIO::Handle -e 'open(my $f, "<", $ARGV[0]) or exit 1; $f->sync or exit 1' "$1" ;;
    *) sync -- "$1" 2>/dev/null || perl -MIO::Handle -e 'open(my $f, "<", $ARGV[0]) or exit 1; $f->sync or exit 1' "$1" ;;
  esac
}
