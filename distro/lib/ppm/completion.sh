#!/usr/bin/env bash
# ppm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/ppm; functions only.

# Every package the sources hold: <org>/<name>, and the name a bare one reaches (resolve.sh)
complete_package() { _ppm_gitsrc_env; anfs_complete_kind packages package.yml; }
# What install takes: a package, or <org>/ for all of an organisation's
complete_package_spec() { complete_package; anfs_complete_origins; }
# What is installed: <org>/name, and the name
complete_installed() {
  local f
  for f in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$f" ]] || continue
    f="${f#"$_PPM_INSTALLED_DIR"/}"
    f="${f%.yml}"
    printf '%s\n%s\n' "$f" "${f##*/}"
  done | awk '!seen[$0]++'
}
# Every source checked out, by its id: <org> for its default source, <org>/<label> for any other
complete_source() { _ppm_gitsrc_env; anfs_complete_sources; }
# An organisation (what --repo ORG takes): each one with a checkout
complete_org() {
  local d
  for d in "$_ANFS_SOURCES_DIR"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    printf '%s\n' "${d##*/}"
  done
}
