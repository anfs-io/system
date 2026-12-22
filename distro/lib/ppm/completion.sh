#!/usr/bin/env bash
# ppm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/ppm; functions only.

# Every package the sources hold: its name, and <org>/<name> (sources/<org>/<source dir>/packages)
complete_package() {
  local d name org
  for d in "$ANFS_SOURCES_HOME"/*/*/packages/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    name="${d##*/}"
    org="${d%/*/*/packages/*}" org="${org##*/}"
    printf '%s\n%s/%s\n' "$name" "$org" "$name"
  done | awk '!seen[$0]++'
}
# What install takes: a package, or <org>/ for all of an organisation's
complete_package_spec() {
  local d
  complete_package
  for d in "$ANFS_SOURCES_HOME"/*/*/packages; do
    [[ -d "$d" ]] || continue
    d="${d%/*/packages}"
    printf '%s/\n' "${d##*/}"
  done | awk '!seen[$0]++'
}
# What is installed: <org>/name, and the name
complete_installed() {
  local f
  for f in "$PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$f" ]] || continue
    f="${f#"$PPM_INSTALLED_DIR"/}"
    f="${f%.yml}"
    printf '%s\n%s\n' "$f" "${f##*/}"
  done | awk '!seen[$0]++'
}
# Every source checked out, by its id: <org> for its default source (sources/<org>/anfs),
# <org>/<label> for any other
complete_source() {
  local d org name
  for d in "$ANFS_SOURCES_HOME"/*/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}" name="${d##*/}" org="${d%/*}" org="${org##*/}"
    if [[ "$name" == "${GITSRC_DEFAULT_DIR:-anfs}" ]]; then printf '%s\n' "$org"; else printf '%s/%s\n' "$org" "$name"; fi
  done
}
# An organisation (what --repo ORG takes): each one with a checkout
complete_org() {
  local d
  for d in "$ANFS_SOURCES_HOME"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    printf '%s\n' "${d##*/}"
  done
}
