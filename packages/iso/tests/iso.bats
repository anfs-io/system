#!/usr/bin/env bats
# lib/anfs/iso.sh: the ISO store, its downloader, the layered catalog and the `iso` command
# group every tool that uses ISOs adopts (anfs, pmm, a stack's tools). `curl` is a stub that
# serves files from $WEB by their URL's path. Everything is under a temp HOME, the store included:
# `iso remove` and `iso prune` delete from it.
# Run: bats packages/core/tests/

load ../../core/tests/not
load ../../core/tests/kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export ANFS_LOG=off
  CLI_TOOL=tool
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" WEB="$T/web" CURL_LOG="$T/curl.log"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  unset ANFS_CACHE_ISOS_HOME ANFS_CONFIG_HOME ANFS_CACHE_HOME ANFS_DATA_HOME ANFS_STATE_HOME
  mkdir -p "$HOME" "$WEB" "$T/bin"
  # shellcheck source=/dev/null
  source "$lib/paths.sh"
  source "$lib/log.sh"
  source "$lib/sources.sh"
  source "$lib/resolve.sh"
  source "$lib/iso.sh"
  source "$lib/cli.sh"
  source "$lib/table.sh"
  export _ANFS_TABLE=tsv
  unset ANFS_JSON
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/tools/iso/cli.sh"
  iso_cli
  # the verbs' short forms (ls, rm), as bin/iso's cli_standard registers them
  cli_standard
  STORE="$HOME/.cache/anfs/isos"
  [[ "$ANFS_CACHE_ISOS_HOME" == "$STORE" ]]

  # The lists and the sources are where the tools themselves look, so the real anfs and pmm see
  # the same catalog (the last tests run them)
  anfs_gitsrc_env
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$HOME/.local/lib"
  ln -s "$HOME/.local/share/anfs/sources" "$T/sources"
  export ANFS_LIB="$(cd "$lib" && pwd)"
  printf 'organizations:\n  hi: {resolve: auto}\n  lo: {resolve: auto}\n' > "$GITSRC_LIST"
  mkdir -p "$T/sources/hi/anfs/isos" "$T/sources/lo/anfs/isos"
  ANFS="$BATS_TEST_DIRNAME/../../../distro/bin/anfs"
  PMM="$BATS_TEST_DIRNAME/../../pmm/home/.local/bin/pmm"
  export ANFS_PMM_LIB_HOME="$BATS_TEST_DIRNAME/../../pmm/home/.local/lib/anfs/tools/pmm"
  export _PMM_SOCK_DIR="$T/sock"

  # curl: -o FILE and the URL are all that matter; https://host/<path> is $WEB/<path>
  cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
out="" url=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -w|--retry|-C|--max-time) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
echo "$url" >> "$CURL_LOG"
src="$WEB/${url#https://*/}"
# a directory is its listing
[[ ! -d "$src" ]] || src="$src/index.html"
[[ -f "$src" ]] || { printf 404; exit 22; }
if [[ -n "$out" ]]; then cp "$src" "$out"; printf 200; else cat "$src"; fi
EOF
  chmod +x "$T/bin/curl"
  PATH="$T/bin:$PATH"
  : > "$CURL_LOG"
  echo "debian content" > "$WEB/debian.iso"
  SHA=$(anfs_iso_sha256 "$WEB/debian.iso")
}

# A command of the group, as typed after `<tool> iso`
iso() { if [[ "$1" == catalog || "$1" == source ]]; then cli_run "$1 $2" "${@:3}"; else cli_run "$1" "${@:2}"; fi; }

# hi: debian (pinned) and pve; lo: debian again (shadowed) and old
catalog() {
  echo pve > "$WEB/pve.iso"
  cat > "$T/sources/hi/anfs/isos/isos.yml" <<EOF
- id: debian
  name: Debian 13
  architecture: amd64
  url: https://x/debian.iso
  checksum: sha256:$SHA
- id: pve
  url: [https://x/gone/pve.iso, https://x/pve.iso]
  filename: proxmox.iso
EOF
  cat > "$T/sources/lo/anfs/isos/isos.yml" <<'EOF'
- id: debian
  url: https://x/old-debian.iso
- id: old
  url: https://x/old.iso
EOF
}

@test "fetch: downloads into the store once, pinned by sha256" {
  run anfs_iso_fetch --sha256 "$SHA" https://x/debian.iso
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "$HOME/.cache/anfs/isos/debian.iso" ]
  [ "$(cat "$HOME/.cache/anfs/isos/debian.iso.sha256")" = "$SHA" ]
  run anfs_iso_fetch --sha256 "$SHA" https://x/debian.iso
  [ "$output" = "$HOME/.cache/anfs/isos/debian.iso" ]
  [ "$(wc -l < "$CURL_LOG")" -eq 1 ]
}

@test "fetch: the URLs are tried in order; a wrong sum is not kept" {
  run anfs_iso_fetch --sha256 "$SHA" https://x/gone/debian.iso https://x/debian.iso
  [ "$status" -eq 0 ]
  [[ "$output" == *"download failed"* ]]
  [ "${lines[-1]}" = "$HOME/.cache/anfs/isos/debian.iso" ]

  echo other > "$WEB/other.iso"
  run anfs_iso_fetch --sha256 "$SHA" https://x/other.iso
  [ "$status" -eq 1 ]
  [[ "$output" == *"checksum mismatch"* ]]
  [ ! -e "$HOME/.cache/anfs/isos/other.iso" ]
  [ ! -e "$HOME/.cache/anfs/isos/other.iso.part" ]
}

@test "fetch: a file that no longer matches its pinned sum is downloaded again" {
  anfs_iso_fetch --sha256 "$SHA" https://x/debian.iso
  echo tampered > "$HOME/.cache/anfs/isos/debian.iso"
  run anfs_iso_fetch --sha256 "$SHA" https://x/debian.iso
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.cache/anfs/isos/debian.iso")" = "debian content" ]
}

@test "fetch: the publisher's checksum file, a name of its own, and no checksum at all" {
  printf '%s  debian.iso\n%s  other.iso\n' "$SHA" "$(printf '%064d' 0)" > "$WEB/SHA256SUMS"
  run anfs_iso_fetch --checksum-url https://x/SHA256SUMS https://x/debian.iso
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.cache/anfs/isos/debian.iso.sha256")" = "$SHA" ]

  run anfs_iso_fetch --name d13.iso https://x/debian.iso
  [ "$status" -eq 0 ]
  [[ "$output" == *"no checksum to verify it against"* ]]
  [ "${lines[-1]}" = "$HOME/.cache/anfs/isos/d13.iso" ]
  [ ! -e "$HOME/.cache/anfs/isos/d13.iso.sha256" ]
}

@test "checksum: the forms publishers use" {
  printf 'SHA256 (debian.iso) = %s\n' "$SHA" > "$WEB/bsd"
  [ "$(anfs_iso_checksum https://x/bsd debian.iso)" = "$SHA" ]
  printf '%s *debian.iso\n' "$SHA" > "$WEB/star"
  [ "$(anfs_iso_checksum https://x/star debian.iso)" = "$SHA" ]
  printf '%s\n' "$SHA" > "$WEB/bare"
  [ "$(anfs_iso_checksum https://x/bare debian.iso)" = "$SHA" ]
  printf '%s  another.iso\n' "$SHA" > "$WEB/none"
  [ -z "$(anfs_iso_checksum https://x/none debian.iso)" ]
}

@test "catalog: the sources in order, the hand-made one first; an id is defined once" {
  cat > "$T/sources/hi/anfs/isos/isos.yml" <<EOF
- id: debian
  url: https://x/debian.iso
  checksum: $SHA
EOF
  cat > "$T/sources/lo/anfs/isos/isos.yml" <<'EOF'
- id: debian
  url: https://x/old.iso
- id: pve
  url: [https://x/gone/pve.iso, https://x/pve.iso]
  filename: proxmox.iso
EOF
  [ "$(anfs_iso_ids | paste -sd' ' -)" = "debian pve" ]
  [ "$(anfs_iso_get debian url)" = "https://x/debian.iso" ]
  [ "$(anfs_iso_get pve url | wc -l)" -eq 2 ]
  [ "$(anfs_iso_file pve)" = "$HOME/.cache/anfs/isos/proxmox.iso" ]
  [ "$(anfs_iso_file debian)" = "$HOME/.cache/anfs/isos/debian.iso" ]
  anfs_iso_known pve
  not anfs_iso_known nope

  mkdir -p "$HOME/.config/anfs"
  printf -- '- id: debian\n  url: https://x/mine.iso\n' > "$HOME/.config/anfs/isos.yml"
  [ "$(anfs_iso_get debian url)" = "https://x/mine.iso" ]
  [ "$(anfs_iso_ids | paste -sd' ' -)" = "debian pve" ]
}

@test "fetch_id: a catalog entry by its id" {
  echo pve > "$WEB/pve.iso"
  cat > "$T/sources/hi/anfs/isos/isos.yml" <<EOF
- id: debian
  url: https://x/debian.iso
  checksum: sha256:$SHA
- id: pve
  url: [https://x/gone/pve.iso, https://x/pve.iso]
  filename: proxmox.iso
EOF
  run anfs_iso_fetch_id debian
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "$HOME/.cache/anfs/isos/debian.iso" ]
  run anfs_iso_fetch_id pve
  [ "${lines[-1]}" = "$HOME/.cache/anfs/isos/proxmox.iso" ]
  run anfs_iso_fetch_id nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no ISO 'nope' in the catalog"* ]]
}

@test "fetch_id: an entry with no url is its file while it is in the store" {
  mkdir -p "$HOME/.config/anfs" "$STORE"
  printf -- '- id: some\n  filename: some.iso\n' > "$HOME/.config/anfs/isos.yml"
  run anfs_iso_fetch_id some
  [ "$status" -eq 1 ]
  [[ "$output" == *"no url in the catalog, and its file is not in the store"* ]]
  echo some > "$STORE/some.iso"
  run anfs_iso_fetch_id some
  [ "$output" = "$STORE/some.iso" ]
  [ ! -s "$CURL_LOG" ]
}

@test "iso catalog ls: the catalog: a source's entry, a hand-made one over it, present, unverified and missing" {
  catalog
  mkdir -p "$STORE"
  printf -- '- id: debian\n  url: https://x/mine.iso\n' > "$HOME/.config/anfs/isos.yml"
  echo mine > "$STORE/mine.iso"; echo sum > "$STORE/mine.iso.sha256"
  echo pve > "$STORE/proxmox.iso"
  echo stray > "$STORE/stray.iso"; echo sum > "$STORE/stray.iso.sha256"
  run iso catalog list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == "local/debian"$'\t'"present"$'\t'"amd64"$'\t'"-"$'\t'"mine.iso"$'\t'5* ]]
  [[ "${lines[1]}" == "hi/pve"$'\t'"unverified"$'\t'"amd64"$'\t'"-"$'\t'"proxmox.iso"$'\t'4* ]]
  [ "${lines[2]}" = "lo/old"$'\t'"missing"$'\t'"amd64"$'\t'"-"$'\t'"old.iso"$'\t'"-" ]
  # patterns over the ids (an id's name, after its source, too), and the list flags
  run iso catalog ls 'p*' old
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "hi/pve"$'\t'* && "${lines[1]}" == "lo/old"$'\t'* ]]
  run iso catalog ls --file='proxmox*'
  [ "${#lines[@]}" -eq 1 ]
  run iso catalog ls --sort=-iso --columns=iso
  [ "$output" = $'lo/old\nlocal/debian\nhi/pve' ]

  rm "$HOME/.config/anfs/isos.yml"
  run iso catalog ls
  [ "${lines[0]}" = "hi/debian"$'\t'"missing"$'\t'"amd64"$'\t'"-"$'\t'"debian.iso"$'\t'"-" ]
  _ANFS_TABLE="" ANFS_JSON=true run iso catalog list
  [[ "$output" == '[{"iso":"hi/debian","status":"missing","architecture":"amd64","version":null,"file":"debian.iso","size":null,"name":"Debian 13","catalog":"'"$HOME"'/.local/share/anfs/sources/hi/anfs/isos/isos.yml"},'* ]]
  [[ "$output" == *'{"iso":"lo/old",'*'/sources/lo/anfs/isos/isos.yml"}]' ]]
}

@test "iso ls: the store: verified, unverified, unlisted, outdated and partial, each with its ids" {
  catalog
  iso pull debian
  [ "$(cat "$STORE/debian.iso.id")" = debian:amd64 ]
  echo pve > "$STORE/proxmox.iso"
  echo stray > "$STORE/stray.iso"; echo sum > "$STORE/stray.iso.sha256"
  echo half > "$STORE/old.iso.part"
  # a file pulled for an id whose entry has moved on to another file
  echo was > "$STORE/pve-8.iso"; echo pve > "$STORE/pve-8.iso.id"
  run iso ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[0]}" == "hi/debian"$'\t'"verified"$'\t'"amd64"$'\t'*$'\t'"debian.iso"$'\t'15* ]]
  [[ "${lines[1]}" == "lo/old"$'\t'"partial"$'\t'*$'\t'"old.iso"$'\t'* ]]
  [[ "${lines[2]}" == "hi/pve"$'\t'"unverified"$'\t'*$'\t'"proxmox.iso"$'\t'* ]]
  [[ "${lines[3]}" == "hi/pve"$'\t'"outdated"$'\t'*$'\t'"pve-8.iso"$'\t'* ]]
  [[ "${lines[4]}" == "-"$'\t'"unlisted"$'\t'"-"$'\t'"-"$'\t'"stray.iso"$'\t'* ]]
  run iso ls 'deb*'
  [ "${#lines[@]}" -eq 1 ]
  run iso ls --file=stray.iso
  [ "${#lines[@]}" -eq 1 ]
  run iso ls pve
  [ "${#lines[@]}" -eq 2 ]
  run iso ls --status=partial,outdated,unlisted --file='*.iso'
  [ "$(cut -f2 <<< "$output" | paste -sd' ' -)" = "partial outdated unlisted" ]
  # two entries naming one file: a row each
  printf -- '- id: deb\n  url: https://x/debian.iso\n' > "$HOME/.config/anfs/isos.yml"
  _ANFS_TABLE="" ANFS_JSON=true run iso ls --file=debian.iso
  [ "$output" = '[{"iso":"local/deb","status":"verified","architecture":"amd64","version":null,"file":"debian.iso","size":"15"},{"iso":"hi/debian","status":"verified","architecture":"amd64","version":null,"file":"debian.iso","size":"15"}]' ]
  run iso ls 'nothing*'
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "iso catalog create: a URL is recorded and not fetched; an id that exists is refused with 73" {
  run iso catalog create https://x/debian.iso --name "Debian 13" --arch amd64 --sha256 "$SHA"
  [ "$status" -eq 0 ]
  [ ! -s "$CURL_LOG" ]
  [ ! -e "$STORE/debian.iso" ]
  [ "$(anfs_iso_get debian url)" = "https://x/debian.iso" ]
  [ "$(anfs_iso_get debian name)" = "Debian 13" ]
  [ "$(anfs_iso_get debian architecture)" = "amd64" ]
  [ "$(anfs_iso_get debian checksum)" = "sha256:$SHA" ]
  [ -z "$(anfs_iso_get debian filename)" ]

  run iso catalog create https://x/debian.iso
  [ "$status" -eq 73 ]
  run iso catalog create https://x/other/debian.iso -f --checksum-url https://x/SHA256SUMS
  [ "$status" -eq 0 ]
  [ "$(anfs_iso_ids)" = "debian" ]
  [ "$(anfs_iso_get debian url)" = "https://x/other/debian.iso" ]
  [ "$(anfs_iso_get debian checksum_url)" = "https://x/SHA256SUMS" ]
  [ -z "$(anfs_iso_get debian checksum)" ]

  # a source's id is refused too: -f is what puts an entry of yours over it
  catalog
  run iso catalog create https://x/pve.iso --id pve
  [ "$status" -eq 73 ]
  [[ "$output" == *"sources/hi/anfs/isos/isos.yml"* ]]
  run iso catalog create https://x/a.iso --id "not an id"
  [ "$status" -eq 64 ]
}

@test "iso catalog create: a file is copied into the store, hashed and pinned" {
  echo "my own" > "$T/some-1.2.iso"
  local sum
  sum=$(anfs_iso_sha256 "$T/some-1.2.iso")
  run iso catalog create "$T/some-1.2.iso" --id some
  [ "$status" -eq 0 ]
  [ "$(cat "$STORE/some-1.2.iso")" = "my own" ]
  [ "$(cat "$STORE/some-1.2.iso.sha256")" = "$sum" ]
  [ "$(anfs_iso_get some checksum)" = "sha256:$sum" ]
  [ "$(anfs_iso_get some filename)" = "some-1.2.iso" ]
  [ -z "$(anfs_iso_get some url)" ]
  [ -f "$T/some-1.2.iso" ]
  [ "$(cat "$STORE/some-1.2.iso.id")" = some:amd64 ]
  run iso catalog list
  [[ "$output" == "local/some"$'\t'"present"$'\t'*$'\t'"some-1.2.iso"$'\t'* ]]
  # what a machine's media: [some] asks for (the last line: a "Verifying" may come first)
  run anfs_iso_fetch_id some
  [ "${lines[-1]}" = "$STORE/some-1.2.iso" ]
  [ ! -s "$CURL_LOG" ]

  # the id defaults to the file's name without its extension; a wrong --sha256 adds nothing
  run iso catalog create "$T/some-1.2.iso"
  [ "$status" -eq 0 ]
  [ "$(anfs_iso_ids | paste -sd' ' -)" = "some some-1.2" ]
  echo other > "$T/other.iso"
  run iso catalog create "$T/other.iso" --sha256 "$SHA"
  [ "$status" -eq 1 ]
  [ ! -e "$STORE/other.iso" ]
  not anfs_iso_known other
}

@test "iso pull: downloads and records the sum; a second run does nothing" {
  catalog
  run iso pull debian pve
  [ "$status" -eq 0 ]
  [ "$(cat "$STORE/debian.iso")" = "debian content" ]
  [ "$(cat "$STORE/debian.iso.sha256")" = "$SHA" ]
  [ -f "$STORE/proxmox.iso" ]
  local n
  n=$(wc -l < "$CURL_LOG")
  run iso pull debian pve
  [ "$status" -eq 0 ]
  [[ "$output" == *"debian: ~/.cache/anfs/isos/debian.iso"* ]]
  [ "$(wc -l < "$CURL_LOG")" -eq "$n" ]
  # -n: what is there, what would be downloaded; nothing fetched
  rm -f "$STORE/proxmox.iso"
  run iso pull -n debian pve
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"debian"*"there"* && "$output" == *"pve"*"would pull"* ]] || { echo "$output"; false; }
  [ ! -f "$STORE/proxmox.iso" ]
  [ "$(wc -l < "$CURL_LOG")" -eq "$n" ]
  run iso pull -f debian
  [ "$(wc -l < "$CURL_LOG")" -eq $((n + 1)) ]
  ANFS_JSON=true run iso pull debian
  [ "$output" = "{\"result\":{\"id\":\"debian\",\"file\":\"$STORE/debian.iso\"}}" ]
}

@test "iso pull: a wrong pinned sum fails and leaves no file; an unknown id downloads nothing" {
  catalog
  printf -- '- id: bad\n  url: https://x/pve.iso\n  checksum: %064d\n' 0 > "$HOME/.config/anfs/isos.yml"
  run iso pull bad
  [ "$status" -eq 1 ]
  [[ "$output" == *"checksum mismatch"* ]]
  [ ! -e "$STORE/pve.iso" ]
  [ ! -e "$STORE/pve.iso.part" ]

  : > "$CURL_LOG"
  run iso pull debian nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no ISO 'nope' in the catalog"* ]]
  [ ! -s "$CURL_LOG" ]
}

@test "iso rm deletes the file, its sum and its id, and keeps the entry; by id, file name or glob" {
  catalog
  iso pull debian
  run iso remove -y debian
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/debian.iso" ] && [ ! -e "$STORE/debian.iso.sha256" ] && [ ! -e "$STORE/debian.iso.id" ]
  anfs_iso_known debian
  run iso remove -y debian
  [ "$status" -eq 0 ]
  [[ "$output" == *"debian: not in the store"* ]]
  # a file no entry names, by its name; a glob over the store's files and their ids
  echo stray > "$STORE/stray.iso"; echo half > "$STORE/half.iso.part"
  iso pull debian
  run iso rm -y stray.iso
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/stray.iso" ]
  run iso rm -y 'deb*' 'half*'
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/debian.iso" ] && [ ! -e "$STORE/half.iso.part" ]
  run iso rm -y 'nothing*'
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing in the store matches nothing*"* ]]
  run iso remove nope
  [ "$status" -eq 1 ]
  run iso rm -y --entry debian
  [ "$status" -eq 64 ]
}

@test "iso catalog rm drops entries of your own, by id or glob, and leaves their files; never a source's" {
  catalog
  iso pull debian
  local before
  before=$(cat "$T/sources/hi/anfs/isos/isos.yml")
  run iso catalog rm -y debian
  [ "$status" -eq 1 ]
  [[ "$output" == *"a source's catalog is changed in the source"* ]]
  [ -f "$STORE/debian.iso" ]
  [ "$(cat "$T/sources/hi/anfs/isos/isos.yml")" = "$before" ]
  # a glob is a glob, never an id: yq's == would take * as a wildcard
  run iso catalog rm -y '*'
  [ "$status" -eq 1 ]
  [[ "$output" == *"none of your entries"* ]]
  [ "$(cat "$T/sources/hi/anfs/isos/isos.yml")" = "$before" ]

  # one of your own goes, and the source's entry of that id is the catalog's again
  iso catalog create https://x/mine/debian.iso -f
  iso catalog create https://x/extra.iso
  iso catalog create https://x/extra2.iso
  [ "$(anfs_iso_get debian url)" = "https://x/mine/debian.iso" ]
  run iso catalog rm debian </dev/null
  [ "$status" -eq 77 ]
  run iso catalog rm -y debian
  [ "$status" -eq 0 ]
  [[ "$output" == *"is the catalog's again"* ]]
  [ -f "$STORE/debian.iso" ]
  [ "$(anfs_iso_get debian url)" = "https://x/debian.iso" ]
  run iso catalog rm -y 'extra*'
  [ "$status" -eq 0 ]
  not anfs_iso_known extra
  not anfs_iso_known extra2
}

@test "iso prune removes only the files no entry names, and nothing without -y or a terminal" {
  catalog
  iso pull debian
  echo stray > "$STORE/stray.iso"; echo sum > "$STORE/stray.iso.sha256"; echo half > "$STORE/gone.iso.part"
  run iso prune </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"stray.iso"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -f "$STORE/stray.iso" ] && [ -f "$STORE/gone.iso.part" ]
  run iso prune -y
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/stray.iso" ] && [ ! -e "$STORE/stray.iso.sha256" ] && [ ! -e "$STORE/gone.iso.part" ]
  [ -f "$STORE/debian.iso" ] && [ -f "$STORE/debian.iso.sha256" ]
  run iso prune </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing to prune"* ]]
}

@test "iso rm -n, prune -n and catalog rm -n say what would go and delete nothing (anfs-d955c)" {
  catalog
  iso pull debian
  iso catalog create https://x/extra.iso
  echo stray > "$STORE/stray.iso"
  local before
  before=$(cd "$STORE" && ls -A | LC_ALL=C sort; cat "$ANFS_ISO_LOCAL_CATALOG")
  run iso rm -n debian
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"debian.iso"*"would delete"* ]]
  run iso prune -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"stray.iso"*"would delete"*"no entry names it"* ]]
  [[ "$output" != *"debian.iso"* ]]
  run iso catalog rm -n extra
  [ "$status" -eq 0 ]
  [[ "$output" == *"extra"*"would remove"* ]]
  [ "$(cd "$STORE" && ls -A | LC_ALL=C sort; cat "$ANFS_ISO_LOCAL_CATALOG")" = "$before" ]
  anfs_iso_known extra
}

@test "iso prune: a catalog that cannot be read, or no entry at all, deletes nothing" {
  catalog
  iso pull debian
  echo pve > "$STORE/proxmox.iso"; echo stray > "$STORE/stray.iso"
  local good
  good=$(cat "$T/sources/hi/anfs/isos/isos.yml")

  # an unterminated quote, then a map where the list should be: its files are not strays
  local bad
  for bad in '- id: "debian' $'isos:\n  - id: debian\n    url: https://x/debian.iso' '- name: no id'; do
    printf '%s\n' "$bad" > "$T/sources/hi/anfs/isos/isos.yml"
    run iso prune -y
    [ "$status" -eq 1 ]
    [[ "$output" == *"sources/hi/anfs/isos/isos.yml is not a list of entries"* ]]
    [[ "$output" == *"not pruning"* ]]
    [ -f "$STORE/debian.iso" ] && [ -f "$STORE/proxmox.iso" ] && [ -f "$STORE/stray.iso" ]
    run iso catalog ls
    [ "$status" -eq 1 ]
    [[ "$output" == *"is not a list of entries"* ]]
    [[ "$output" == *old.iso* ]]
    # the store's files: what the unreadable catalog names cannot be told from strays
    run iso ls
    [ "$status" -eq 1 ]
    [[ "$output" != *unlisted* ]]
    [[ "$output" == *"unknown"*"stray.iso"* ]]
  done

  # no entries: an empty catalog, then none
  printf '# nothing yet\n' > "$T/sources/hi/anfs/isos/isos.yml"
  rm "$T/sources/lo/anfs/isos/isos.yml"
  run iso list
  [ "$status" -eq 0 ]
  run iso prune -y
  [ "$status" -eq 1 ]
  [[ "$output" == *"the catalog has no entries"* ]]
  rm "$T/sources/hi/anfs/isos/isos.yml"
  run iso prune -y
  [ "$status" -eq 1 ]
  [ -f "$STORE/debian.iso" ] && [ -f "$STORE/proxmox.iso" ] && [ -f "$STORE/stray.iso" ]

  # readable again: only the stray goes, and --json answers with one object
  printf '%s\n' "$good" > "$T/sources/hi/anfs/isos/isos.yml"
  [ "$(ANFS_JSON=true iso prune -y 2>/dev/null)" = '{"result":{"deleted":1}}' ]
  [ -f "$STORE/debian.iso" ] && [ -f "$STORE/proxmox.iso" ] && [ ! -e "$STORE/stray.iso" ]
}

@test "a filename is a name in the store: one with a / is never read, written or deleted" {
  echo keep > "$HOME/victim.txt"
  mkdir -p "$STORE"
  echo x > "$WEB/victim.txt"
  cat > "$T/sources/hi/anfs/isos/isos.yml" <<'EOF'
- id: evil
  filename: ../../../victim.txt
- id: evil-url
  url: https://x/victim.txt
  filename: ../../../victim.txt
- id: nofile
  name: neither a url nor a filename
EOF
  local id
  for id in evil evil-url nofile; do
    run iso remove -y "$id"
    [ "$status" -eq 1 ]
    [[ "$output" == *"names no file in the store"* ]]
    run iso path "$id"
    [ "$status" -eq 1 ]
    run iso catalog show "$id"
    [ "$status" -eq 1 ]
    run iso pull -f "$id"
    [ "$status" -eq 1 ]
  done
  [ "$(cat "$HOME/victim.txt")" = keep ]
  [ ! -s "$CURL_LOG" ]
  run anfs_iso_fetch --name ../x.iso https://x/debian.iso
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.cache/anfs/x.iso" ]
  run iso catalog list
  [[ "${lines[0]}" == "hi/evil"$'\t'"invalid"$'\t'*$'\t'"-" ]]
  [[ "${lines[2]}" == "hi/nofile"$'\t'"invalid"$'\t'*$'\t'"-"$'\t'"-" ]]
}

@test "iso remove asks before deleting, and says when a file has no url to pull it again" {
  echo mine > "$T/mine.iso"
  iso catalog create "$T/mine.iso"
  iso catalog create https://x/debian.iso
  iso pull debian
  run iso remove mine debian </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"mine.iso"*"no url"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -f "$STORE/mine.iso" ] && [ -f "$STORE/debian.iso" ]
  # one with a url is asked about too, without the warning
  run iso remove debian </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" != *"no url"* ]]
  [ -f "$STORE/debian.iso" ]
  run iso remove -y mine debian
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/mine.iso" ] && [ ! -e "$STORE/debian.iso" ]
}

@test "iso catalog show and path: the entry and its file; an unknown id is 1" {
  catalog
  iso pull debian
  run iso catalog show debian
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: hi/debian" ]
  [[ "$output" == *$'\nCatalog: ~/.local/share/anfs/sources/hi/anfs/isos/isos.yml\n'* ]]
  [[ "$output" == *$'\nFile: ~/.cache/anfs/isos/debian.iso\n'* ]]
  [[ "$output" == *$'\nStatus: present ('* ]]
  [[ "$output" == *$'\nSha256: '"$SHA"* ]]
  # --json: catalog list's keys first, the paths whole; always an array
  ANFS_JSON=1 run iso catalog show debian
  [ "$(yq -p json -r '.[0] | [.iso, .status, .file, .catalog] | join(" ")' <<< "$output")" = \
    "hi/debian present $STORE/debian.iso $HOME/.local/share/anfs/sources/hi/anfs/isos/isos.yml" ]
  [ "$(yq -p json -r '.[0].sha256' <<< "$output")" = "$SHA" ]
  run iso catalog show pve
  [[ "$output" == *$'\nURLs:\n  - '*$'\n  - '* ]]
  [ "$(grep -c '^  - ' <<< "$(sed -n '/^URLs:/,/^$/p' <<< "$output")")" -eq 2 ]
  [[ "$output" == *$'\nSha256: not recorded'* ]]
  ANFS_JSON=1 run iso catalog show pve
  [ "$(yq -p json -r '.[0].url | length' <<< "$output")" = 2 ]
  [ "$(yq -p json -r '.[0].sha256' <<< "$output")" = null ]
  [ "$(iso path pve)" = "$STORE/proxmox.iso" ]
  run iso path nope
  [ "$status" -eq 1 ]
  run iso catalog show nope
  [ "$status" -eq 1 ]
}

@test "iso catalog show: several ids or a glob, each entry, and the other ids naming the same file" {
  catalog
  printf -- '- id: deb\n  url: https://x/debian.iso\n' > "$HOME/.config/anfs/isos.yml"
  run iso catalog show 'deb*'
  [ "$status" -eq 0 ]
  [ "$(grep -c '^Name:' <<< "$output")" -eq 2 ]
  [[ "$output" == "Name: local/deb"*$'Same file:\n  - debian\n\nName: hi/debian'*$'Same file:\n  - deb' ]]
  ANFS_JSON=1 run iso catalog show 'deb*'
  [ "$(yq -p json -r '[.[].iso] | join(" ")' <<< "$output")" = "local/deb hi/debian" ]
  run iso catalog show pve old
  [ "$(grep -c '^Name:' <<< "$output")" -eq 2 ]
  [[ "$output" != *"Same file:"* ]]
  run iso catalog show 'nothing*'
  [ "$status" -eq 1 ]
  [[ "$output" == *"no ISO in the catalog matches nothing*"* ]]
  # * is no id: the catalog's lookups never take it as yq's wildcard
  not anfs_iso_known '*'
  not anfs_iso_known 'deb?'
  # pull takes a glob over the ids, as ls does; one that matches none downloads nothing
  run iso pull 'nothing*'
  [ "$status" -eq 1 ]
  [ ! -s "$CURL_LOG" ]
  run iso pull 'deb*'
  [ "$status" -eq 0 ]
  [[ "$output" == *"debian: "* ]]
}

@test "the iso tool runs these commands; anfs iso is it, and pmm has no iso group" {
  catalog
  iso pull debian
  local rows ISO="$BATS_TEST_DIRNAME/../home/.local/bin/iso"
  rows="$(iso catalog list)"$'\n'"$(iso list)"
  run "$ISO" catalog list
  [ "$status" -eq 0 ]
  local both="$output"
  run "$ISO" ls
  [ "$both"$'\n'"$output" = "$rows" ]
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/anfs/tools"
  ln -s "$ISO" "$HOME/.local/bin/iso"
  ln -s "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/tools/iso" "$HOME/.local/lib/anfs/tools/iso"
  # isos is iso's declared kind (anfs-k61py), as ppm's installed iso gives it
  seed_kinds iso
  run "$ANFS" iso catalog ls
  [ "$output" = "$both" ] || { echo "$output"; false; }
  run "$ISO" pull
  [ "$status" -eq 64 ]
  [[ "$output" == *"usage: iso pull [-f] [--arch ARCH] [-n] <iso>..."* ]]
  run "$PMM" iso ls
  [ "$status" -eq 64 ]
  run "$PMM" image prune --isos
  [ "$status" -eq 64 ]
}

# bats test_tags=timing
@test "iso <TAB>: <org>/<id> and the source ids from sources/<org>/<source>/isos; never the label as an org" {
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$GITSRC_LIST"
  mkdir -p "$T/sources/c/extra/isos"
  printf -- '- id: cdiso\n  url: https://x/cd.iso\n' > "$T/sources/c/extra/isos/isos.yml"
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull ""
  [ "$output" = cdiso ]
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull "c/"
  [ "$output" = c/cdiso ]
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete source path ""
  [ "$output" = "$(printf 'local\nc/extra')" ]
}

@test "iso pull <TAB>: the ids, inside a tab press's budget (registry.bats)" {
  catalog
  printf -- '- id: mine\n  url: https://x/mine.iso\n' > "$HOME/.config/anfs/isos.yml"
  # the ids, and the file names entries give (pve's filename:)
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull ""
  [ "$output" = "mine"$'\n'"debian"$'\n'"pve"$'\n'"proxmox.iso"$'\n'"old" ]
  # once a / is typed, <source>/<id>, each id once (lo's debian is hi's)
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull "hi/"
  [ "$output" = "local/mine"$'\n'"hi/debian"$'\n'"hi/pve"$'\n'"lo/old" ]
  # rm and ls: the store's files, by name
  mkdir -p "$STORE"; printf x > "$STORE/debian.iso"; printf x > "$STORE/debian.iso.sha256"
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete rm ""
  [ "$output" = "debian.iso" ]
  rm "$STORE/debian.iso" "$STORE/debian.iso.sha256"
  # an indented list, a quoted id, a comment after it
  printf -- '  - id: "ind"   # the one\n    url: https://x/ind.iso\n  - name: later\n    id: late\n' > "$HOME/.config/anfs/isos.yml"
  run "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull ""
  [ "${lines[0]}" = ind ]
  [ "${#lines[@]}" -eq 5 ]  # ind, debian, pve, proxmox.iso, old
  [[ -n "${EPOCHREALTIME:-}" ]] || skip "no microsecond clock in this bash"
  local start end best=999999 i
  for i in 1 2 3; do
    start="${EPOCHREALTIME/[.,]/}"
    "$BATS_TEST_DIRNAME/../home/.local/bin/iso" __complete pull "" >/dev/null
    end="${EPOCHREALTIME/[.,]/}"
    (( end - start >= best )) || best=$(( end - start ))
  done
  echo "best of three: $(( best / 1000 )) ms"
  (( best / 1000 < 100 ))
}

# --- products: entries that find their releases ------------------------------------------------

# A publisher of two products. deb: one step, a checksum file listing 13.9.0 and 13.10.0 (sort -V
# takes 13.10.0), an archive with 13.8.0 too, amd64 and arm64. fed: two steps, the release in a
# listing, then the respin in the release's listing; x86_64 is our amd64.
publisher() {
  local v a
  for a in amd64 arm64; do
    for v in 13.8.0 13.9.0 13.10.0; do
      mkdir -p "$WEB/arch/$v/$a"
      echo "deb $v $a" > "$WEB/arch/$v/$a/debian-$v-$a-netinst.iso"
      (cd "$WEB/arch/$v/$a" && sha256sum "debian-$v-$a-netinst.iso" > SHA256SUMS)
    done
    mkdir -p "$WEB/cur/$a"
    for v in 13.9.0 13.10.0; do
      cp "$WEB/arch/$v/$a/debian-$v-$a-netinst.iso" "$WEB/cur/$a/"
      cat "$WEB/arch/$v/$a/SHA256SUMS" >> "$WEB/cur/$a/SHA256SUMS"
    done
  done
  mkdir -p "$WEB/fed/43" "$WEB/fed/44"
  printf '<a href="43/">43/</a>\n<a href="44/">44/</a>\n<a href="../">..</a>\n' > "$WEB/fed/index.html"
  echo fed44 > "$WEB/fed/44/Fed-44-1.7.x86_64.iso"
  printf '<a href="Fed-44-1.6.x86_64.iso">x</a> <a href="Fed-44-1.7.x86_64.iso">y</a>\n' > "$WEB/fed/44/index.html"
  cat > "$T/sources/hi/anfs/isos/isos.yml" <<'EOF'
- id: deb
  name: Debian netinst
  arch: {amd64: amd64, arm64: arm64}
  find:
    - from: https://x/cur/{arch}/SHA256SUMS
      match: 'debian-([0-9.]+)-{arch}-netinst\.iso'
  file: debian-{version}-{arch}-netinst.iso
  url:
    - https://x/cur/{arch}/{file}
    - https://x/arch/{version}/{arch}/{file}
  checksum_url:
    - https://x/cur/{arch}/SHA256SUMS
    - https://x/arch/{version}/{arch}/SHA256SUMS
- id: fed
  arch: {amd64: x86_64}
  find:
    - from: https://x/fed/
      match: 'href="([0-9]+)/"'
    - from: https://x/fed/{version}/
      match: 'Fed-{version}-([0-9.]+)\.{arch}\.iso'
      as: respin
  file: Fed-{version}-{respin}.{arch}.iso
  url: https://x/fed/{version}/{file}
- id: fixed
  url: https://x/debian.iso
EOF
}

@test "iso catalog pull: each product's newest per architecture, by version (13.10 after 13.9); a second says same" {
  publisher
  # -n: the products it would ask, no page read
  run iso catalog pull -n
  [ "$status" -eq 0 ] && [[ "$output" == *"deb"*"would ask"* ]] || { echo "$output"; false; }
  [ ! -s "$CURL_LOG" ]
  [ ! -f "$HOME/.cache/anfs/iso-releases.tsv" ]
  run iso catalog pull
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "deb"$'\t'"new"$'\t'"amd64"$'\t'"13.10.0"$'\t'"-" ]
  [ "${lines[1]}" = "deb"$'\t'"new"$'\t'"arm64"$'\t'"13.10.0"$'\t'"-" ]
  [ "${lines[2]}" = "fed"$'\t'"new"$'\t'"amd64"$'\t'"44"$'\t'"-" ]
  [ "${#lines[@]}" -eq 3 ]
  # the sum is the publisher's, read once, at the update
  [[ "$(cat "$HOME/.cache/anfs/iso-releases.tsv")" == *"deb"$'\t'"amd64"$'\t'"13.10.0"$'\t'"debian-13.10.0-amd64-netinst.iso"$'\t'"$(cut -d' ' -f1 < "$WEB/arch/13.10.0/amd64/SHA256SUMS")"* ]]
  run iso catalog ls
  [ "${lines[0]}" = "hi/deb"$'\t'"missing"$'\t'"amd64"$'\t'"13.10.0"$'\t'"debian-13.10.0-amd64-netinst.iso"$'\t'"-" ]
  [ "${lines[2]}" = "hi/fed"$'\t'"missing"$'\t'"amd64"$'\t'"44"$'\t'"Fed-44-1.7.x86_64.iso"$'\t'"-" ]
  [[ "${lines[3]}" == "hi/fixed"$'\t'"missing"$'\t'"amd64"$'\t'"-"$'\t'"debian.iso"* ]]
  # a newer one appears
  for a in amd64 arm64; do
    mkdir -p "$WEB/arch/13.11.0/$a"
    echo "deb 13.11.0 $a" > "$WEB/arch/13.11.0/$a/debian-13.11.0-$a-netinst.iso"
    (cd "$WEB/arch/13.11.0/$a" && sha256sum "debian-13.11.0-$a-netinst.iso" > SHA256SUMS)
    cat "$WEB/arch/13.11.0/$a/SHA256SUMS" >> "$WEB/cur/$a/SHA256SUMS"
  done
  run iso catalog pull 'de*'
  [ "${lines[0]}" = "deb"$'\t'"updated"$'\t'"amd64"$'\t'"13.11.0"$'\t'"13.10.0" ]
  [ "${#lines[@]}" -eq 2 ]
  run iso catalog pull deb fixed
  [[ "$output" == *"fixed is a fixed release"* ]]
  [[ "$output" == *"deb"$'\t'"same"$'\t'"amd64"$'\t'"13.11.0"$'\t'"-"* ]]
  _ANFS_TABLE="" ANFS_JSON=true run iso catalog pull fed
  [ "$output" = '[{"iso":"fed","status":"same","architecture":"amd64","version":"44","was":null,"file":"Fed-44-1.7.x86_64.iso"}]' ]
}

@test "iso catalog pull: a lookup that fails keeps the last release found, and exits 1" {
  publisher
  iso catalog pull deb >/dev/null
  rm "$WEB/cur/amd64/SHA256SUMS"
  run iso catalog pull deb
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not read https://x/cur/amd64/SHA256SUMS"* ]]
  [[ "$output" == *"deb"$'\t'"failed"$'\t'"amd64"$'\t'"13.10.0"* ]]
  [[ "$output" == *"deb"$'\t'"same"$'\t'"arm64"* ]]
  run iso catalog ls deb
  [[ "${lines[0]}" == "hi/deb"$'\t'"missing"$'\t'"amd64"$'\t'"13.10.0"* ]]
  # a pattern that matches nothing says which page and which pattern
  echo nothing > "$WEB/cur/amd64/SHA256SUMS"
  run iso catalog pull deb
  [[ "$output" == *"nothing in https://x/cur/amd64/SHA256SUMS matches debian-([0-9.]+)-amd64-netinst\.iso"* ]]
}

@test "iso pull: the newest (no page read once it is cached), @13.9 found, @13.8.0 from the archive; --arch" {
  publisher
  export _ANFS_ISO_ARCH=amd64
  # no update yet: the plain id is found now, and cached
  run iso pull deb
  [ "$status" -eq 0 ]
  [ -f "$STORE/debian-13.10.0-amd64-netinst.iso" ]
  [ "$(cat "$STORE/debian-13.10.0-amd64-netinst.iso.id")" = "deb@13.10.0:amd64" ]
  [ -f "$HOME/.cache/anfs/iso-releases.tsv" ]
  : > "$CURL_LOG"
  rm "$STORE/debian-13.10.0-amd64-netinst.iso"
  iso pull deb
  [ "$(cat "$CURL_LOG")" = "https://x/cur/amd64/debian-13.10.0-amd64-netinst.iso" ]
  # a prefix: the newest it asks for, from the page
  run iso pull deb@13.9
  [ "$status" -eq 0 ]
  [ -f "$STORE/debian-13.9.0-amd64-netinst.iso" ]
  [ "$(cat "$STORE/debian-13.9.0-amd64-netinst.iso.id")" = "deb@13.9.0:amd64" ]
  # a version the page does not list: the archive, verified against the archive's sums
  run iso pull deb@13.8.0
  [ "$status" -eq 0 ]
  [ "$(cat "$STORE/debian-13.8.0-amd64-netinst.iso")" = "deb 13.8.0 amd64" ]
  [ -f "$STORE/debian-13.8.0-amd64-netinst.iso.sha256" ]
  run iso pull deb@12.1.0
  [ "$status" -eq 1 ]
  run iso pull --arch arm64 deb
  [ -f "$STORE/debian-13.10.0-arm64-netinst.iso" ]
  run iso pull --arch arm64 fed
  [ "$status" -eq 1 ]
  [[ "$output" == *"fed comes in amd64, not arm64"* ]]
  run iso pull fixed@2
  [ "$status" -eq 1 ]
  [[ "$output" == *"fixed is one release"* ]]
  # two steps: the release, then its respin
  run iso pull fed
  [ "$(cat "$STORE/Fed-44-1.7.x86_64.iso")" = fed44 ]
  run iso path --arch arm64 deb
  [ "$output" = "$STORE/debian-13.10.0-arm64-netinst.iso" ]
}

@test "a version asked for is a prefix: 13 is 13.x and 13-x, never 130" {
  _anfs_iso_version_ok 13.9.0 13
  _anfs_iso_version_ok 13-1 13
  _anfs_iso_version_ok 13 13
  _anfs_iso_version_ok 13.9.0 ""
  not _anfs_iso_version_ok 130.1 13
  not _anfs_iso_version_ok 1.13 13
}

@test "iso ls: an older release is outdated, the newest verified; prune deletes the older; rm takes @version" {
  publisher
  export _ANFS_ISO_ARCH=amd64
  iso pull deb@13.9 deb >/dev/null 2>&1
  run iso ls
  [ "${lines[0]}" = "hi/deb"$'\t'"verified"$'\t'"amd64"$'\t'"13.10.0"$'\t'"debian-13.10.0-amd64-netinst.iso"$'\t'"18" ]
  [ "${lines[1]}" = "hi/deb"$'\t'"outdated"$'\t'"amd64"$'\t'"13.9.0"$'\t'"debian-13.9.0-amd64-netinst.iso"$'\t'"17" ]
  run iso ls deb
  [ "${#lines[@]}" -eq 2 ]
  run iso prune -y
  [ "$status" -eq 0 ]
  [ ! -e "$STORE/debian-13.9.0-amd64-netinst.iso" ] && [ ! -e "$STORE/debian-13.9.0-amd64-netinst.iso.id" ]
  [ -f "$STORE/debian-13.10.0-amd64-netinst.iso" ]
  iso pull deb@13.8.0 >/dev/null 2>&1
  run iso rm -y deb@13.8
  [ ! -e "$STORE/debian-13.8.0-amd64-netinst.iso" ]
  [ -f "$STORE/debian-13.10.0-amd64-netinst.iso" ]
  iso pull deb@13.8.0 >/dev/null 2>&1
  # the id alone is every release of it in the store
  run iso rm -y deb
  [ "$status" -eq 0 ]
  [ -z "$(ls "$STORE" | grep debian-)" ]
}

@test "names_of: a fixed entry's file, a product's newest, an older release by its template; adopt checks the sum" {
  publisher
  iso catalog pull >/dev/null
  run anfs_iso_names_of debian.iso debian-13.10.0-arm64-netinst.iso debian-13.8.0-amd64-netinst.iso Fed-44-1.7.x86_64.iso other.iso
  [ "${lines[0]}" = "debian.iso"$'\t'"fixed"$'\t'"amd64" ]
  [ "${lines[1]}" = "debian-13.10.0-arm64-netinst.iso"$'\t'"deb@13.10.0"$'\t'"arm64" ]
  [ "${lines[2]}" = "debian-13.8.0-amd64-netinst.iso"$'\t'"deb@13.8.0"$'\t'"amd64" ]
  [ "${lines[3]}" = "Fed-44-1.7.x86_64.iso"$'\t'"fed@44"$'\t'"amd64" ]
  [ "${#lines[@]}" -eq 4 ]
  # a copy from elsewhere (a disk) is the release's file only when its sum says so
  cp "$WEB/arch/13.8.0/amd64/debian-13.8.0-amd64-netinst.iso" "$T/copy.iso"
  run anfs_iso_adopt --arch amd64 deb@13.8.0 "$T/copy.iso"
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "$STORE/debian-13.8.0-amd64-netinst.iso" ]
  [ "$(cat "$STORE/debian-13.8.0-amd64-netinst.iso.id")" = "deb@13.8.0:amd64" ]
  [ -f "$STORE/debian-13.8.0-amd64-netinst.iso.sha256" ]
  echo damaged > "$T/copy.iso"
  run anfs_iso_adopt --arch amd64 deb@13.9.0 "$T/copy.iso"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not its file"* ]]
  [ ! -e "$STORE/debian-13.9.0-amd64-netinst.iso" ] && [ ! -e "$STORE/debian-13.9.0-amd64-netinst.iso.part" ]
}

@test "iso catalog show: a product's steps and templates, then each architecture's release; completion offers the releases" {
  publisher
  run iso catalog show deb
  [[ "$output" == *$'\nArchitectures:\n  - amd64=amd64\n  - arm64=arm64\n'* ]]
  [[ "$output" == *$'\nFind:\n  - https://x/cur/{arch}/SHA256SUMS'* ]]
  [[ "$output" == *$'\nStatus: unresolved\n'* ]]
  [[ "$output" == *$'\n  - amd64: no release found yet (iso catalog pull deb)'* ]]
  # every checksum_url a list item: none at column 0 with no label
  not grep -qE '^https?:' <<< "$output"
  iso catalog pull deb >/dev/null
  run iso catalog show deb
  [[ "$output" == *$'\n  - amd64: 13.10.0, found '* ]]
  [[ "$output" == *"debian-13.10.0-amd64-netinst.iso (missing"* ]]
  ANFS_JSON=1 run iso catalog show deb
  [ "$(yq -p json -r '.[0].releases[0] | .architecture + " " + .version + " " + .state' <<< "$output")" = "amd64 13.10.0 missing" ]
  [ "$(yq -p json -r '.[0].product' <<< "$output")" = true ]
  # the releases once an @ is typed; the ids alone before
  run complete_iso
  [[ "$output" != *"deb@"* ]]
  cur=deb@ run complete_iso
  [[ "$output" == *$'\n'"deb@13.10.0"* ]]
  [ "$(grep -c '^deb@' <<< "$output")" -eq 1 ]
}

@test "a release the entry pins: no page read, its sum from the catalog, a value a template needs beside it" {
  publisher
  local sum
  sum=$(cut -d' ' -f1 < "$WEB/arch/13.8.0/amd64/SHA256SUMS")
  yq -i '(.[] | select(.id == "deb")).releases = {"13.8.0": {"sha256": {"amd64": "sha256:'"$sum"'"}}}
    | (.[] | select(.id == "fed")).releases = {"44": {"respin": "1.7"}}' "$T/sources/hi/anfs/isos/isos.yml"
  anfs_iso_release --offline --arch amd64 deb@13.8.0
  [ "${ANFS_ISO_R[sha]}" = "$sum" ]
  [ "${ANFS_ISO_R[file]}" = "debian-13.8.0-amd64-netinst.iso" ]
  [ "${ANFS_ISO_R_URLS[1]}" = "https://x/arch/13.8.0/amd64/debian-13.8.0-amd64-netinst.iso" ]
  anfs_iso_release --offline --arch amd64 fed@44
  [ "${ANFS_ISO_R[file]}" = "Fed-44-1.7.x86_64.iso" ]
  [ ! -s "$CURL_LOG" ]
  # another architecture of a pinned version: no sum pinned for it
  anfs_iso_release --offline --arch arm64 deb@13.8.0
  [ -z "${ANFS_ISO_R[sha]}" ]
  # not pinned, not cached: --offline says so (2) and reads nothing
  run anfs_iso_release --offline --arch amd64 deb@13.9.0
  [ "$status" -eq 2 ]
  [ ! -s "$CURL_LOG" ]
  # the pinned sum is what pull checks: a file that is not it is refused
  echo tampered > "$WEB/arch/13.8.0/amd64/debian-13.8.0-amd64-netinst.iso"
  run iso pull --arch amd64 deb@13.8.0
  [ "$status" -eq 1 ]
  [[ "$output" == *"checksum mismatch"* ]]
  # a pinned release is the entry's too: listed, verified, and never a stray, however new the newest
  cp "$WEB/arch/13.8.0/amd64/SHA256SUMS" "$T/sums"
  echo "deb 13.8.0 amd64" > "$WEB/arch/13.8.0/amd64/debian-13.8.0-amd64-netinst.iso"
  _ANFS_ISO_ARCH=amd64 iso pull deb@13.8.0 deb >/dev/null 2>&1
  run iso catalog ls deb
  [[ "$output" == *"hi/deb"$'\t'"unresolved"$'\t'"arm64"* ]]
  [[ "$output" == *"hi/deb"$'\t'"present"$'\t'"amd64"$'\t'"13.8.0"$'\t'"debian-13.8.0-amd64-netinst.iso"* ]]
  run iso ls
  [[ "$output" == *"hi/deb"$'\t'"verified"$'\t'"amd64"$'\t'"13.8.0"$'\t'"debian-13.8.0-amd64-netinst.iso"* ]]
  [[ "$output" == *"hi/deb"$'\t'"verified"$'\t'"amd64"$'\t'"13.10.0"* ]]
  run iso prune -y
  [ -f "$STORE/debian-13.8.0-amd64-netinst.iso" ]
}

@test "iso source ls: yours first (none yet before iso catalog create), then each source's, with their entry counts" {
  run iso source ls
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "local"$'\t'*"isos.yml"$'\t'"0"$'\t'"none yet" ]]
  iso catalog create https://example.invalid/x.iso --id mine --sha256 "$(printf '%064d' 0)" >/dev/null 2>&1
  _ANFS_TABLE="" ANFS_JSON=true run iso source ls
  [[ "$output" == '[{"source":"local","catalog":"'"$XDG_CONFIG_HOME"'/anfs/isos.yml","entries":"1","status":"ok"}'* ]]
  printf 'not: [a list\n' > "$XDG_CONFIG_HOME/anfs/isos.yml"
  run iso source ls
  [[ "${lines[0]}" == "local"$'\t'*$'\t'"0"$'\t'"unreadable" ]]
}

@test "an argument is <source>/<id> or a file name (its architecture with it); --status filters; source path" {
  catalog
  # <source>/<id>: the id, when that source's entry is the one that counts
  run iso path hi/debian
  [ "$output" = "$STORE/debian.iso" ]
  run iso path lo/debian
  [ "$status" -ne 0 ]
  [[ "$output" == *"debian is hi/debian, not lo's"* ]]
  # a file name an entry gives
  run iso path proxmox.iso
  [ "$output" = "$STORE/proxmox.iso" ]
  iso pull hi/debian >/dev/null 2>&1
  run iso ls --status verified
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "hi/debian"$'\t'"verified"* ]]
  run iso catalog ls --status=missing
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "hi/pve"$'\t'"missing"* && "${lines[1]}" == "lo/old"$'\t'"missing"* ]]
  run iso catalog ls --status present,missing 'lo/*'
  [ "${#lines[@]}" -eq 1 ]
  run iso source path hi
  [ "$output" = "$T/sources/hi/anfs/isos" ] || [ "$output" = "$HOME/.local/share/anfs/sources/hi/anfs/isos" ]
  run iso source path old
  [[ "$output" == */sources/lo/anfs/isos ]]
  run iso source path
  [ "$output" = "$HOME/.config/anfs" ]
  run iso source path nope
  [ "$status" -ne 0 ]
}

@test "a product's file name is that release and architecture: pull and path take it" {
  publisher
  export _ANFS_ISO_ARCH=amd64
  iso catalog pull deb >/dev/null 2>&1
  run iso path debian-13.10.0-arm64-netinst.iso
  [ "$output" = "$STORE/debian-13.10.0-arm64-netinst.iso" ]
  run iso pull debian-13.10.0-arm64-netinst.iso
  [ "$status" -eq 0 ]
  [ -f "$STORE/debian-13.10.0-arm64-netinst.iso" ]
  [ ! -e "$STORE/debian-13.10.0-amd64-netinst.iso" ]
  [ "$(cat "$STORE/debian-13.10.0-arm64-netinst.iso.id")" = "deb@13.10.0:arm64" ]
}
