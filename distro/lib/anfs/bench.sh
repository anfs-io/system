#!/usr/bin/env bash
# anfs: the benchmark set, timed, and its rows compared with a release's (anfs-vez6n)
#
#   anfs_bench_host                     this machine as a history's HOST: <os>-<arch> (mac-arm64,
#                                       linux-x86_64), never its name, into REPLY
#   anfs_bench_run <package>...         time each package's set; its rows on stdout, one a line:
#                                       <benchmark> TAB <size> TAB <ms>, nothing else (what it
#                                       says is on stderr): the caller redirects them, never this
#   anfs_bench_compare <now> <last>     each row of <now> beside <last>'s of the same benchmark
#                                       and size: <benchmark> TAB <size> TAB <ms> TAB <last> TAB
#                                       <change> TAB <status> on stdout; the worst status in
#                                       BENCH_WORST (redirect, never $(...): a subshell loses it)
#   anfs_bench_markdown <compared>      a compare's rows as a Markdown table (the release notes')
#
# THE SET, a package's (each package of the source benched: vrm's gate and `vrm perf list --now`):
#   - each of its tools' -h (home/.local/bin, but meta.scripts; core's: distro/bin), run as
#     anfs tool validate runs a tool (a temp HOME, a clean environment): the best wall-clock time of
#     BENCH_RUNS, which is check's H3 measure (_tc_best): a help's time is its startup's, which a
#     tool's own --time cannot see. Benchmark "<tool> -h", size "-"
#   - what its bench/run prints: an executable in the package's source (dev tooling, never
#     installed) that times the package's tools with their own --time (log.sh: "<tool>: time:
#     <command> <ms> ms", the last line of stderr) on fixtures of known size, and prints one row
#     a benchmark and size, the best of its runs. Called, never read (a package's files are its
#     own), as `bench/run -r RUNS -d FIXTURES [-s SIZES]`: FIXTURES a directory of its own that a
#     later run uses again (BENCH_FIXTURES/<package>), SIZES a list for a quick run (its default
#     is its set). anfs/dsm's: dsm show, list, search (search.common: the store's most common
#     word, the top 20 with snippets) and lint on synthetic stores of 1k, 5k and
#     20k items
#   Each tool timed is the package's own, on its checkout's library (<checkout>/distro/lib/anfs
#   when there is one, else this one): a worktree benches its own code.
#
# THE COMPARE: a row's change is (ms - last) / last; status ok, warn over BENCH_WARN percent (20),
# fail over BENCH_FAIL (100), new with no last row. A change under BENCH_FLOOR ms (10) is ok
# whatever its percent: a 30 ms help 8 ms slower is noise, not a regression.
#
# Like everything in lib/anfs/ but bash.sh: functions only, the bash floor (5.2). Needs tool.sh
# (its temp HOME and runner: _tc_home, _tc_run, _tc_best) and what it needs.

[[ -z "${_ANFS_BENCH_SH:-}" ]] || return 0
_ANFS_BENCH_SH=1

# This machine as a history's host: its kind and its arch, never its name
anfs_bench_host() {
  local os arch
  os=$(uname -s) arch=$(uname -m)
  case "$os" in Darwin) os=mac ;; Linux) os=linux ;; *) os=$(printf '%s' "$os" | tr '[:upper:]' '[:lower:]') ;; esac
  REPLY="$os-$arch"
}

# The tools of package <dir>, one path a line: home/.local/bin's executables but its scripts;
# core's are its checkout's distro/bin
_anfs_bench_tools() {
  local pkg="$1" scripts f root="${1%/packages/*}"
  _tc_scripts "$pkg"; scripts="$REPLY"
  for f in "$pkg"/home/.local/bin/*; do
    [[ -f "$f" && -x "$f" && "$scripts" != *" ${f##*/} "* ]] && printf '%s\n' "$f"
  done
  if [[ "${pkg##*/}" == core && -d "$root/distro/bin" ]]; then
    for f in "$root"/distro/bin/*; do [[ -f "$f" && -x "$f" ]] && printf '%s\n' "$f"; done
  fi
  return 0
}

# anfs_bench_run <package dir>...: the rows of each package's set on stdout, only they (the
# notes and warnings on stderr); a benchmark that fails is said (anfs_warn) and has no row. BENCH_RUNS (3), BENCH_SIZES (the
# packages' own), BENCH_FIXTURES (where bench/run keeps its fixtures; default
# $ANFS_CACHE_HOME/bench)
anfs_bench_run() {
  local pkg name root lib tool t rc err rows line
  local runs="${BENCH_RUNS:-3}" fx="${BENCH_FIXTURES:-${ANFS_CACHE_HOME:-$HOME/.cache/anfs}/bench}"
  local -a to=() sz=()
  [[ "$runs" =~ ^[1-9][0-9]*$ ]] || { anfs_warn "bench: runs $runs: a number"; return 64; }
  _TC_TIMEOUT=$(command -v timeout || command -v gtimeout || true)
  [[ -z "$_TC_TIMEOUT" ]] || to=("$_TC_TIMEOUT" "${BENCH_TIMEOUT:-1200}")
  [[ -z "${BENCH_SIZES:-}" ]] || sz=(-s "$BENCH_SIZES")
  for pkg in "$@"; do
    name="${pkg##*/}" root="${pkg%/packages/*}"
    lib="$ANFS_LIB_DIR"
    [[ ! -f "$root/distro/lib/anfs/cli.sh" ]] || lib=$(anfs_canon "$root/distro/lib/anfs")
    # each tool's -h, in a temp HOME as anfs tool validate runs it
    _tc_home "$pkg"
    _TC_LIB="$lib"
    while IFS= read -r tool; do
      t="${tool##*/}"
      [[ "$tool" == "$pkg"/* ]] && tool="$_TC_H/.local/bin/$t"
      _tc_run "$tool" -h
      if (( _TC_RC != 0 )); then anfs_warn "bench: $t -h exits $_TC_RC: $(head -1 "$_TC_T/err")"; continue; fi
      _tc_best "$runs" "$tool" -h
      # anfs-<name> is run as anfs <name> (anfs tool validate's name for it too)
      [[ "$t" != anfs-* ]] || t="anfs ${t#anfs-}"
      printf '%s -h\t-\t%s\n' "$t" "$REPLY"
    done < <(_anfs_bench_tools "$pkg")
    rm -rf -- "$_TC_T"
    # the package's own set
    [[ -x "$pkg/bench/run" ]] || continue
    anfs_note "bench: $name's set (bench/run, best of $runs)"
    mkdir -p -- "$fx/$name"
    err=$(mktemp "${TMPDIR:-/tmp}/anfs-bench.XXXXXX")
    rc=0
    rows=$(ANFS_LIB="$lib" ${to[@]+"${to[@]}"} "$pkg/bench/run" -r "$runs" -d "$fx/$name" ${sz[@]+"${sz[@]}"} </dev/null 2>"$err") || rc=$?
    if (( rc != 0 )); then
      anfs_warn "bench: $name's bench/run exits $rc: $(tail -1 "$err")"
    fi
    rm -f -- "$err"
    while IFS= read -r line; do
      # only well-formed rows: <benchmark> TAB <size> TAB <ms>
      if [[ "$line" =~ ^[^$'\t']+$'\t'[^$'\t']+$'\t'[0-9]+$ ]]; then printf '%s\n' "$line"; fi
    done <<< "$rows"
  done
  return 0
}

# anfs_bench_compare <now> <last>: each row of <now> (benchmark, size, ms) beside <last>'s (the
# same columns); BENCH_WORST the worst status (ok < new < warn < fail; new is never worse than ok
# for a release: a benchmark has to start somewhere)
anfs_bench_compare() {
  local rows
  rows=$(LC_ALL=C awk -F'\t' -v W="${BENCH_WARN:-20}" -v F="${BENCH_FAIL:-100}" -v FL="${BENCH_FLOOR:-10}" '
    BEGIN { OFS = "\t" }
    FILENAME == ARGV[1] { if (NF >= 3) L[$1 SUBSEP $2] = $3; next }
    NF >= 3 {
      k = $1 SUBSEP $2
      if (!(k in L)) { print $1, $2, $3, "", "", "new"; next }
      l = L[k] + 0; n = $3 + 0; d = n - l
      pct = (l > 0) ? 100 * d / l : 0
      st = "ok"
      if (d >= FL) { if (pct > F) st = "fail"; else if (pct > W) st = "warn" }
      print $1, $2, n, l, sprintf("%+.0f%%", pct), st
    }' "$2" "$1")
  BENCH_WORST=ok
  case $'\n'"$rows" in
    *$'\t'fail | *$'\t'fail$'\n'*) BENCH_WORST=fail ;;
    *$'\t'warn | *$'\t'warn$'\n'*) BENCH_WORST=warn ;;
  esac
  [[ -z "$rows" ]] || printf '%s\n' "$rows"
}

# anfs_bench_markdown <compared>: a compare's rows (anfs_bench_compare's) as a Markdown table
anfs_bench_markdown() {
  printf '| Benchmark | Size | ms | Last | Change | Status |\n|---|---:|---:|---:|---:|---|\n'
  awk -F'\t' 'NF >= 6 { printf "| %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, ($4 == "" ? "-" : $4), ($5 == "" ? "-" : $5), $6 }' "$1"
}
