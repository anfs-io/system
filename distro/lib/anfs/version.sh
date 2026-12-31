#!/usr/bin/env bash
# anfs: comparing versions as semantic versions (semver.org 2.0.0, section 11), so a pre-release
# orders below its release: 0.50.0 < 0.51.0-dev.1 < 0.51.0-dev.2 < 0.51.0-dev.10 < 0.51.0.
# `sort -V` puts 0.51.0 below 0.51.0-dev.3, which is why the tools ask this instead.
#
#   anfs_version_cmp <a> <b>     prints -1, 0 or 1
#   anfs_version_newer <a> <b>   true when <a> is above <b>
#
# A leading v is dropped (v0.50.0 is 0.50.0); build metadata (+...) is ignored. The release part
# is compared number by number, a missing one being 0 (1.2 is 1.2.0). A pre-release (after the
# first -) is compared identifier by identifier (dot-separated): numbers numerically, words
# lexically (ASCII), a number below a word, and a shorter list below a longer one it begins.
# A part that is not a number compares as text, so an odd version still has an order.
#
# Like everything in lib/anfs/: functions only, the bash floor (5.2: lib/anfs/bash.sh).

anfs_version_cmp() {
  local a="${1#v}" b="${2#v}" ar br ap="" bp="" i n x y
  local -a ra rb pa pb
  a="${a%%+*}" b="${b%%+*}"
  ar="${a%%-*}" br="${b%%-*}"
  [[ "$a" != *-* ]] || ap="${a#*-}"
  [[ "$b" != *-* ]] || bp="${b#*-}"
  IFS=. read -ra ra <<< "$ar"
  IFS=. read -ra rb <<< "$br"
  n=${#ra[@]}
  (( ${#rb[@]} <= n )) || n=${#rb[@]}
  for (( i = 0; i < n; i++ )); do
    x="${ra[i]:-0}" y="${rb[i]:-0}"
    _anfs_version_ident "$x" "$y"
    [[ "$REPLY" == 0 ]] || { echo "$REPLY"; return 0; }
  done
  # The same release: one without a pre-release is the higher
  if [[ -z "$ap" && -z "$bp" ]]; then echo 0; return 0; fi
  if [[ -z "$ap" ]]; then echo 1; return 0; fi
  if [[ -z "$bp" ]]; then echo -1; return 0; fi
  IFS=. read -ra pa <<< "$ap"
  IFS=. read -ra pb <<< "$bp"
  n=${#pa[@]}
  (( ${#pb[@]} <= n )) || n=${#pb[@]}
  for (( i = 0; i < n; i++ )); do
    if (( i >= ${#pa[@]} )); then echo -1; return 0; fi
    if (( i >= ${#pb[@]} )); then echo 1; return 0; fi
    _anfs_version_ident "${pa[i]}" "${pb[i]}"
    [[ "$REPLY" == 0 ]] || { echo "$REPLY"; return 0; }
  done
  echo 0
}

anfs_version_newer() { [[ "$(anfs_version_cmp "$1" "$2")" == 1 ]]; }

# One identifier against another, into REPLY (-1, 0, 1): numbers numerically (no 18-digit
# overflow: by length, then as text), a number below a word, words as ASCII text
_anfs_version_ident() {
  local x="$1" y="$2" xn=false yn=false LC_ALL=C
  [[ "$x" =~ ^[0-9]+$ ]] && xn=true
  [[ "$y" =~ ^[0-9]+$ ]] && yn=true
  if $xn && $yn; then
    while [[ ${#x} -gt 1 && "$x" == 0* ]]; do x="${x#0}"; done
    while [[ ${#y} -gt 1 && "$y" == 0* ]]; do y="${y#0}"; done
    if (( ${#x} != ${#y} )); then
      (( ${#x} < ${#y} )) && REPLY=-1 || REPLY=1
      return 0
    fi
  elif $xn; then REPLY=-1; return 0
  elif $yn; then REPLY=1; return 0
  fi
  if [[ "$x" == "$y" ]]; then REPLY=0
  elif [[ "$x" < "$y" ]]; then REPLY=-1
  else REPLY=1
  fi
}

# The installed anfs's version, into REPLY (empty: unknown): the release its commands are, as
# `anfs --version` says it (cli.sh's cli_package_version): <prefix>/lib/anfs/VERSION, core's own,
# in a checkout (distro/lib/anfs/VERSION, which vrm sets with the release) as in an install (the
# formula's). <prefix> is _ANFS_DISTRO_BIN's parent (paths.sh), or the one given.
anfs_installed_version() {
  local prefix="${1:-${_ANFS_DISTRO_BIN%/bin}}"
  REPLY=""
  [[ ! -f "$prefix/lib/anfs/VERSION" ]] || IFS= read -r REPLY < "$prefix/lib/anfs/VERSION" || true
}

# Whether anfs runs from a checkout (anfs setup --dev; install.sh --dev, the kernel's clone at
# main) rather than a formula's prefix, into REPLY: "dev, on <branch> at <sha>" (a detached HEAD:
# "dev, at <sha>"); 1 and REPLY empty for an installed release. <top> is the checkout, by default
# the library's (_ANFS_LIB_DIR's, distro/lib/anfs in it). anfs --version and anfs validate say it.
anfs_dev_describe() {
  local top="${1:-${_ANFS_LIB_DIR%/distro/lib/anfs}}" sha branch
  REPLY=""
  [[ -n "$top" && -e "$top/.git" ]] || return 1
  sha=$(git -C "$top" rev-parse --short HEAD 2>/dev/null) || return 1
  if branch=$(git -C "$top" symbolic-ref --short -q HEAD 2>/dev/null); then REPLY="dev, on $branch at $sha"
  else REPLY="dev, at $sha"
  fi
}
