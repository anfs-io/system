#!/usr/bin/env bash
# anfs: install ISOs — one store, one downloader, one catalogue
#
# pmm builds images from ISOs and boots machines from them, ventoy puts them on a stick. They
# are the same files, so they are kept once ($ANFS_ISO_HOME), fetched one way, and named in one
# catalogue that the sources layer like everything else.
#
# THE STORE
#   $ANFS_ISO_HOME (default $ANFS_CACHE_HOME/isos: everything in it can be downloaded again).
#   A file is named by its URL's last part unless a name is given. A file whose sum was checked
#   has it recorded beside it (<file>.sha256), so it is hashed once; the release it was fetched
#   for is recorded too (<file>.id: <id>[@<version>]:<arch>), so a file whose entry has moved on
#   is still known (outdated).
#
# FETCHING
#   anfs_iso_fetch [--sha256 HEX] [--checksum-url URL] [--name FILE] [--force] <url>...
#       Print the path of the ISO in the store, downloading it when it is not there (or its sum
#       no longer matches). The URLs are tried in order: publishers move a release from current/
#       to an archive. --sha256 pins the content; --checksum-url is the publisher's checksum file,
#       read for the line of this file's name; with neither the download is not verified, and a
#       warning says so. Progress and messages go to stderr. Returns 1 when nothing could be
#       downloaded and verified.
#   anfs_iso_checksum <checksum url> <file name>     the sha256 a publisher's file gives a name:
#       "hash  file", "hash *file", BSD "SHA256 (file) = hash", or a file holding only the hash
#   anfs_iso_sha256 <file>                           its sha256, hex
#
# THE CATALOGUE
#   isos.yml files, the highest priority first: $ANFS_CONFIG_HOME/isos.yml (hand-made), then
#   isos/isos.yml in each source, in source order. Each is a list of entries of two kinds:
#     a product, which finds its releases:          a fixed release, as iso add writes one:
#     - id: debian-netinst                          - id: omarchy
#       name: Debian netinst                          name: Omarchy 4.0.4
#       arch: {amd64: amd64, arm64: arm64}            version: 4.0.4         (optional)
#       find:                                         url: https://...       (or a list, in order)
#         - from: https://.../current/{arch}/SHA256SUMS  checksum_url: https://...
#           match: 'debian-([0-9.]+)-{arch}-netinst\.iso'  (or checksum: <sha256>, pinned)
#       file: debian-{version}-{arch}-netinst.iso     filename: x.iso        (default: the URL's)
#       url: [https://.../{file}, https://.../archive/{version}/{arch}/{file}]
#       checksum_url: https://.../archive/{version}/{arch}/SHA256SUMS
#   A product may pin releases (releases: {13.7.0: {sha256: {amd64: <hex>}}}): <id>@13.7.0 is
#   then resolved with no network and checked against that sum (pmm's images name such ones).
#   An id in a higher-priority file replaces the same id below it. arch: maps the toolkit's names
#   (amd64, arm64) to the publisher's (x86_64, aarch64), or is a list or one name; a fixed entry
#   may say architecture: instead. A file name is a name in the store: one with a / in it (or none
#   at all) is refused wherever it would be read or written.
#
#   A reference is <id> or <id>@<version>: a product's newest release, or the newest whose
#   version starts with <version> (@13: 13.x). Its architecture is --arch, else $ANFS_ISO_ARCH
#   (a tool's: ventoy sets it from VENTOY_ARCH), else this machine's. The newest release found
#   per product and architecture is kept in $ANFS_ISO_RELEASES (iso update writes it; a release
#   that is not there is found when it is asked for), so naming a product reads no page.
#
#   anfs_iso_catalogs              the files that exist, in priority order
#   anfs_iso_ids                   every id, once
#   anfs_iso_get <ref> <field>     a field of its entry ("" when unset; url: one per line)
#   anfs_iso_known <ref>           true when the catalogue has its id
#   anfs_iso_release [--offline] [--arch A] <ref>   the release: ANFS_ISO_R[id arch version
#                                  file sha sum_url ref], ANFS_ISO_R_URLS (2: --offline, unknown)
#   anfs_iso_file [--offline] [--arch A] <ref>      where its file is in the store, there or not
#   anfs_iso_bad_catalogs          the files that are not a list of entries with an id (yq cannot
#                                  read them, or they are a map). Read as empty by the rest, which
#                                  is why `iso list` reports them and `iso prune` refuses to run
#   anfs_iso_fetch_id [--force] [--arch A] <ref>    anfs_iso_fetch for a release. One with no
#                                  url (a file `iso add` copied in) is its file, while it is there
#   anfs_iso_names_of <name>...    "<name> <ref> <arch>" for each file name an entry gives: a
#                                  fixed file, a product's newest, an older one by its file:
#   anfs_iso_adopt [--arch A] <ref> <file>          a local copy into the store, checked first
#   cmd_iso_catalogs  the catalogue files and their entry counts (iso catalogs)
#   anfs_iso_files_of <var> <ref>  the store's files of a reference, the newest release first
#
# THE COMMANDS
#   anfs_iso_cli                   declare the `iso` group (lib/anfs/cli.sh). A tool that uses ISOs
#                                  calls it beside its own declarations, and has
#   Like git branch and pacman -Q/-S: a verb is the store's, and -c makes it the catalogue's
#   where both make sense (ls, rm). An argument is an id, a file name, or a glob over either.
#     <tool> iso ls [glob...]      what the store has: ISO STATUS FILE SIZE (verified, unverified,
#                                  outdated, unlisted, unknown, partial)
#     <tool> iso ls -c [glob...]   the catalogue: ISO STATUS ARCH VERSION FILE SIZE (present,
#                                  unverified, missing, invalid, unresolved)
#     <tool> iso update [id...]    ask the publishers for each product's newest release
#     <tool> iso show <id|glob>... each entry, the catalogue file that defines it, its releases
#     <tool> iso pull [-f] [--arch A] <ref>...      download and verify into the store (alias: get)
#     <tool> iso add <url|file>    an entry of your own, in $ANFS_CONFIG_HOME/isos.yml
#     <tool> iso rm <ref|file|glob>...  delete files from the store. It asks (-y), and warns of a
#                                  file with no url to pull it again
#     <tool> iso rm -c <id|glob>...    drop entries of your own; their files stay
#     <tool> iso path [--arch A] <ref>  the file's path in the store, there or not
#     <tool> iso prune [-y]        delete the files in the store no entry names now (strays, and
#                                  releases an entry has moved on from). Refused while a catalogue
#                                  cannot be read, or when there is no entry at all
#   They are written here once (cmd_iso_*, complete_iso), so anfs, pmm and ventoy cannot differ.
#
# Requires paths.sh, log.sh, table.sh (ANFS_US) and sources.sh (after anfs_gitsrc_env); the
# catalogue needs yq, the commands cli.sh.
# Functions only; written for the bash floor (5.2, see bash.sh).

: "${ANFS_ISO_HOME:=$ANFS_CACHE_HOME/isos}"
ANFS_ISO_LOCAL_CATALOG="$ANFS_CONFIG_HOME/isos.yml"

anfs_iso_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

anfs_iso_checksum() {
  local url="$1" file="$2" body
  body=$(curl -fsSL "$url") || { anfs_warn "could not fetch checksums from $url"; return 1; }
  printf '%s\n' "$body" | tr -d '\r' | awk -v file="$file" '
    function is_hash(s) { return length(s) == 64 && s !~ /[^0-9a-fA-F]/ }
    is_hash($1) {
      hashes++
      name = $2; sub(/^\*/, "", name)
      if (name == file) { print tolower($1); found = 1; exit }
      if (NF == 1) bare = $1
    }
    index($0, "SHA256 (") == 1 {
      rest = substr($0, 9); p = index(rest, ") = ")
      if (p && substr(rest, 1, p - 1) == file) { print tolower(substr(rest, p + 4)); found = 1; exit }
    }
    END { if (!found && hashes == 1 && bare != "") print tolower(bare) }'
}

# True when <file> is known to hash to <sha>: its recorded sum matches, or hashing it now does
_anfs_iso_verified() {
  local file="$1" sha="$2"
  if [[ -f "$file.sha256" && "$(cat "$file.sha256")" == "$sha" && "$file.sha256" -nt "$file" ]]; then
    return 0
  fi
  echo "Verifying $(basename "$file")" >&2
  [[ "$(anfs_iso_sha256 "$file")" == "$sha" ]] || return 1
  echo "$sha" > "$file.sha256"
}

# Download <url> to <part>, resuming what is there. A server that cannot resume starts over; a
# .part that is already whole (416) is left for its sum to decide.
_anfs_iso_download() {
  local url="$1" part="$2" code
  code=$(curl -fL --retry 3 -C - -# -o "$part" -w '%{http_code}' "$url") && return 0
  case "$code" in
    416) return 0 ;;
    200|206)
      rm -f "$part"
      curl -fL --retry 3 -# -o "$part" "$url" && return 0
      ;;
  esac
  anfs_warn "download failed (HTTP ${code:-none}): $url"
  return 1
}

# A file name in the store: not empty, no directory part. A catalogue's `filename` is joined to
# the store's path, and `iso remove` deletes what that names.
_anfs_iso_name_ok() {
  [[ -n "$1" && "$1" != */* && "$1" != . && "$1" != .. ]]
}

anfs_iso_fetch() {
  local sha="" sum_url="" name="" force=false url file part want
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --sha256) sha=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]'); sha="${sha#sha256:}"; shift 2 ;;
      --checksum-url) sum_url="$2"; shift 2 ;;
      --name) name="$2"; shift 2 ;;
      --force) force=true; shift ;;
      *) break ;;
    esac
  done
  [[ $# -gt 0 ]] || { anfs_warn "anfs_iso_fetch: no url"; return 1; }
  [[ -z "$name" ]] || _anfs_iso_name_ok "$name" || { anfs_warn "'$name' is not a file name in the store"; return 1; }
  mkdir -p "$ANFS_ISO_HOME"

  for url in "$@"; do
    [[ -n "$url" ]] || continue
    file="${name:-$(basename "${url%%\?*}")}"
    _anfs_iso_name_ok "$file" || { anfs_warn "$url names no file"; continue; }
    file="$ANFS_ISO_HOME/$file"
    part="$file.part"
    if [[ -f "$file" ]] && ! $force; then
      # What is there is taken as it is unless a pinned sum says otherwise
      if [[ -z "$sha" ]] || _anfs_iso_verified "$file" "$sha"; then
        echo "$file"
        return 0
      fi
      anfs_warn "$(basename "$file") no longer matches its sha256; downloading it again"
    fi
    ! $force || rm -f "$part"

    want="$sha"
    if [[ -z "$want" && -n "$sum_url" ]]; then
      want=$(anfs_iso_checksum "$sum_url" "$(basename "$file")") || want=""
      [[ -n "$want" ]] || anfs_warn "no sha256 for $(basename "$file") in $sum_url"
    fi

    echo "Downloading $url" >&2
    _anfs_iso_download "$url" "$part" >&2 || continue
    if [[ -n "$want" ]]; then
      if [[ "$(anfs_iso_sha256 "$part")" != "$want" ]]; then
        anfs_warn "checksum mismatch for $url; deleting the download"
        rm -f "$part"
        continue
      fi
      mv "$part" "$file"
      echo "$want" > "$file.sha256"
    else
      anfs_warn "$(basename "$file"): no checksum to verify it against"
      mv "$part" "$file"
      rm -f "$file.sha256"
    fi
    echo "$file"
    return 0
  done
  return 1
}

# --- the catalogue --------------------------------------------------------------------------

anfs_iso_catalogs() {
  local i f
  [[ ! -f "$ANFS_ISO_LOCAL_CATALOG" ]] || echo "$ANFS_ISO_LOCAL_CATALOG"
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    f="$(gitsrc_dir "${GITSRC_NAMES[$i]}")/isos/isos.yml"
    [[ ! -f "$f" ]] || echo "$f"
  done
}

anfs_iso_bad_catalogs() {
  local f
  while IFS= read -r f; do
    # Empty, or comments only: a catalogue with no entries
    grep -qvE '^[[:space:]]*(#.*|---)?$' "$f" 2>/dev/null || continue
    yq -e 'tag == "!!seq" and all_c(tag == "!!map" and has("id"))' "$f" >/dev/null 2>&1 || echo "$f"
  done < <(anfs_iso_catalogs)
}

# The catalogue file that defines <id>: the first, in priority order. yq's == takes * and ? as
# wildcards ("debian" == "*" is true), so an id with either is never looked up: none has them
# (iso add allows letters, digits, . _ -), and a glob is for _anfs_iso_resolve.
_anfs_iso_catalog_of() {
  local f
  [[ "$1" != *[\*\?]* ]] || return 1
  while IFS= read -r f; do
    if ID="$1" yq -e '.[] | select(.id == strenv(ID))' "$f" >/dev/null 2>&1; then
      echo "$f"
      return 0
    fi
  done < <(anfs_iso_catalogs)
  return 1
}

# A reference is <id>, or <id>@<version>; the id is what the catalogue knows
anfs_iso_known() { _anfs_iso_catalog_of "${1%%@*}" >/dev/null; }

anfs_iso_ids() {
  local f id
  local -A seen=()
  while IFS= read -r f; do
    while IFS= read -r id; do
      [[ -n "$id" && -z "${seen[$id]:-}" ]] || continue
      seen[$id]=1
      echo "$id"
    done < <(yq -r '.[].id' "$f" 2>/dev/null)
  done < <(anfs_iso_catalogs)
}

anfs_iso_get() {
  local f
  f=$(_anfs_iso_catalog_of "${1%%@*}") || return 0
  ID="${1%%@*}" yq -r ".[] | select(.id == strenv(ID)) | .$2 | select(. != null) | (select(tag == \"!!seq\") | .[]) // ." "$f" 2>/dev/null || true
}

# True when <id>'s entry is a product: it finds its releases (find:) rather than naming one
_anfs_iso_is_product() {
  local f
  f=$(_anfs_iso_catalog_of "${1%%@*}") || return 1
  ID="${1%%@*}" yq -e '.[] | select(.id == strenv(ID)) | has("find")' "$f" >/dev/null 2>&1
}

# The file name of a fixed entry: its filename, else its first URL's last part
_anfs_iso_name() {
  local name url
  name=$(anfs_iso_get "$1" filename)
  if [[ -z "$name" ]]; then
    url=$(anfs_iso_get "$1" url | head -n1)
    url="${url%%\?*}"
    name="${url##*/}"
  fi
  echo "$name"
}

# --- architectures --------------------------------------------------------------------------
# The toolkit's names are amd64 and arm64 (platform.sh's); a publisher may say x86_64 or aarch64.
# An entry's arch: is a map (ours: theirs), a list or one name (the same word both sides);
# a fixed entry may say architecture: instead; neither is amd64.

_ANFS_ISO_ARCH_EXPR='(.arch // .architecture // "amd64") | [(select(tag == "!!map") | to_entries | .[] | .key + "=" + (.value | tostring)), (select(tag == "!!seq") | .[] | . + "=" + .), (select(tag == "!!str") | . + "=" + .)] | join(",")'

_anfs_iso_host_arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo amd64 ;;
    aarch64|arm64) echo arm64 ;;
    *) uname -m ;;
  esac
}

# <id>'s architectures as "ours=theirs,..."
_anfs_iso_arch_pairs() {
  local f
  f=$(_anfs_iso_catalog_of "${1%%@*}") || return 0
  ID="${1%%@*}" yq -r ".[] | select(.id == strenv(ID)) | $_ANFS_ISO_ARCH_EXPR" "$f" 2>/dev/null
}

# The architecture of <id> to use, as "ours theirs": <asked> (--arch), else $ANFS_ISO_ARCH (what
# the tool is for: ventoy's VENTOY_ARCH), else this machine's. An entry that comes in one only is
# that one unless --arch asked for another.
_anfs_iso_pick_arch() {
  local id="$1" asked="${2:-}" want pair first="" n=0
  want="${asked:-${ANFS_ISO_ARCH:-$(_anfs_iso_host_arch)}}"
  local -a pairs=()
  IFS=, read -r -a pairs <<< "$(_anfs_iso_arch_pairs "$id")"
  for pair in "${pairs[@]}"; do
    [[ -n "$pair" ]] || continue
    n=$((n + 1))
    [[ -n "$first" ]] || first="$pair"
    [[ "${pair%%=*}" != "$want" ]] || { echo "${pair%%=*} ${pair#*=}"; return 0; }
  done
  if [[ -n "$asked" || $n -eq 0 ]]; then
    anfs_warn "$id comes in ${pairs[*]%%=*}, not $want"
    return 1
  fi
  [[ $n -eq 1 ]] || anfs_warn "$id: no $want release; using ${first%%=*} (--arch picks one)"
  echo "${first%%=*} ${first#*=}"
}

# --- releases -------------------------------------------------------------------------------
# A product's entry says where its publisher lists its releases and how a release's file and
# URLs are made from what is found there:
#   find:            steps, in order: fetch from (a checksum file or a directory listing), take
#     - from: URL      every match of match (an ERE; its first group is the value) and keep the
#       match: ERE     newest (sort -V) as as: (default version). A later step sees the earlier
#       as: version    ones' values. {arch} is the publisher's word for the architecture.
#   file: debian-{version}-{arch}-netinst.iso
#   url: [templates]    checksum_url: template
#   releases:           pinned, found with no network and checked against these sums:
#     13.7.0: {sha256: {amd64: <hex>, arm64: <hex>}}    (other values a template needs beside)
# A release is <id>@<version>; a version given is a prefix (@13: the newest 13.x; 13 then the end,
# a . or a -). The newest found is kept in $ANFS_ISO_RELEASES (one line per id and architecture:
# id, arch, version, file, sha256, the other values found, the date), so naming a product reads
# no page until iso update asks again.

: "${ANFS_ISO_RELEASES:=$ANFS_CACHE_HOME/iso-releases.tsv}"

# What anfs_iso_release found: ANFS_ISO_R[id arch version file sha sum_url ref] and
# ANFS_ISO_R_URLS; _ANFS_ISO_V holds the values a template is filled from
declare -gA ANFS_ISO_R=() _ANFS_ISO_V=()
declare -ga ANFS_ISO_R_URLS=() ANFS_ISO_R_SUM_URLS=()

# <template> with each {name} _ANFS_ISO_V has filled in; 1 when one is left
_anfs_iso_fill() {
  local t="$1" k
  for k in "${!_ANFS_ISO_V[@]}"; do t="${t//\{$k\}/${_ANFS_ISO_V[$k]}}"; done
  printf '%s\n' "$t"
  [[ ! "$t" =~ \{[a-z_]+\} ]]
}

# True when <version> is the release <prefix> asks for: itself, or <prefix> then a . or a -
_anfs_iso_version_ok() {
  [[ -z "$2" || "$1" == "$2" || "$1" == "$2".* || "$1" == "$2"-* ]]
}

# The cache's line for <id> <arch>, as fields: version file sha names date (1: none)
_anfs_iso_cached() {
  [[ -f "$ANFS_ISO_RELEASES" ]] || return 1
  awk -F'\t' -v id="$1" -v arch="$2" '$1 == id && $2 == arch { print $3 "\t" $4 "\t" $5 "\t" $6 "\t" $7; found = 1; exit }
    END { exit !found }' "$ANFS_ISO_RELEASES"
}

# Record the newest release of <id> <arch>: version file sha names
_anfs_iso_cache_put() {
  local tmp
  mkdir -p "$(dirname "$ANFS_ISO_RELEASES")"
  tmp="$ANFS_ISO_RELEASES.tmp.$$"
  { [[ ! -f "$ANFS_ISO_RELEASES" ]] || awk -F'\t' -v id="$1" -v arch="$2" '!($1 == id && $2 == arch)' "$ANFS_ISO_RELEASES"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "$(date +%Y-%m-%d)"
  } > "$tmp" && mv -f "$tmp" "$ANFS_ISO_RELEASES"
}

# _ANFS_ISO_V's values but arch, as "k=v;k=v" (the cache's names column), and back
_anfs_iso_names_str() {
  local k out=""
  for k in "${!_ANFS_ISO_V[@]}"; do
    [[ "$k" == arch || "$k" == file ]] || out+="${out:+;}$k=${_ANFS_ISO_V[$k]}"
  done
  printf '%s' "$out"
}
_anfs_iso_names_load() {
  local kv
  local -a kvs=()
  IFS=';' read -r -a kvs <<< "$1"
  for kv in "${kvs[@]}"; do [[ -z "$kv" ]] || _ANFS_ISO_V[${kv%%=*}]="${kv#*=}"; done
}

# A release <id>'s entry pins (releases: {<version>: {sha256: {<arch>: <hex>}, <name>: <value>}}):
# "<names><US><sha256 for arch>"; 1 when it pins none of <version>. Resolved with no network.
_anfs_iso_pinned() {
  local f out
  f=$(_anfs_iso_catalog_of "$1") || return 1
  out=$(ID="$1" V="$2" A="$3" SEP="$ANFS_US" yq -r '.[] | select(.id == strenv(ID)) | (.releases // {}) | to_entries | .[]
    | select((.key | tostring) == strenv(V)) | .value
    | ((.sha256 | .[strenv(A)]) // "") as $s
    | (to_entries | map(select(.key != "sha256")) | map(.key + "=" + (.value | tostring)) | join(";")) + strenv(SEP) + $s' "$f" 2>/dev/null)
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}

# Run <id>'s find: steps into _ANFS_ISO_V (arch set already), keeping the versions <prefix> asks
# for. Reads the publisher's pages: the network.
_anfs_iso_find() {
  local id="$1" want="${2:-}" f from re as url body m best
  local -a vals=()
  f=$(_anfs_iso_catalog_of "$id") || return 1
  while IFS="$ANFS_US" read -r from re as; do
    url=$(_anfs_iso_fill "$from") || { anfs_warn "$id: find: $from names a value no earlier step finds"; return 1; }
    re=$(_anfs_iso_fill "$re") || { anfs_warn "$id: find: $re names a value no earlier step finds"; return 1; }
    body=$(curl -fsSL --max-time 60 "$url" 2>/dev/null) || { anfs_warn "$id: could not read $url"; return 1; }
    vals=()
    while IFS= read -r m; do
      [[ "$m" =~ $re ]] || continue
      m="${BASH_REMATCH[1]:-${BASH_REMATCH[0]}}"
      [[ "$as" != version ]] || _anfs_iso_version_ok "$m" "$want" || continue
      vals+=("$m")
    done < <(grep -oE -- "$re" <<< "$body" || true)
    if [[ ${#vals[@]} -eq 0 ]]; then
      anfs_warn "$id: nothing in $url matches $re${want:+ for @$want}"
      return 1
    fi
    best=$(printf '%s\n' "${vals[@]}" | sort -V | tail -n1)
    _ANFS_ISO_V[$as]="$best"
  done < <(ID="$id" SEP="$ANFS_US" yq -r '.[] | select(.id == strenv(ID)) | .find[] | [.from // "", .match // "", .as // "version"] | join(strenv(SEP))' "$f" 2>/dev/null)
  [[ -n "${_ANFS_ISO_V[version]:-}" ]] || { anfs_warn "$id: its find: steps find no version"; return 1; }
}

# A product release's file, URLs and checksum URL from its templates, _ANFS_ISO_V filled
_anfs_iso_product_fill() {
  local id="$1" t
  ANFS_ISO_R[file]=$(_anfs_iso_fill "$(anfs_iso_get "$id" file)") ||
    { anfs_warn "$id: file: ${ANFS_ISO_R[file]} needs a value only its find: steps give (no release of that version found)"; return 1; }
  _anfs_iso_name_ok "${ANFS_ISO_R[file]}" || { anfs_warn "$id: its file: names no file in the store"; return 1; }
  _ANFS_ISO_V[file]="${ANFS_ISO_R[file]}"
  ANFS_ISO_R_URLS=()
  while IFS= read -r t; do
    [[ -z "$t" ]] || ANFS_ISO_R_URLS+=("$(_anfs_iso_fill "$t" || true)")
  done < <(anfs_iso_get "$id" url)
  ANFS_ISO_R_SUM_URLS=()
  while IFS= read -r t; do
    [[ -z "$t" ]] || ANFS_ISO_R_SUM_URLS+=("$(_anfs_iso_fill "$t" || true)")
  done < <(anfs_iso_get "$id" checksum_url)
  ANFS_ISO_R[sum_url]="${ANFS_ISO_R_SUM_URLS[0]:-}"
}

# The sha256 the first of ANFS_ISO_R_SUM_URLS that lists the release's file gives it, into
# ANFS_ISO_R[sha] (and the one that did, ANFS_ISO_R[sum_url]); "" when none does
_anfs_iso_product_sum() {
  local u sum
  for u in "${ANFS_ISO_R_SUM_URLS[@]}"; do
    sum=$(anfs_iso_checksum "$u" "${ANFS_ISO_R[file]}" 2>/dev/null) || sum=""
    if [[ -n "$sum" ]]; then
      ANFS_ISO_R[sha]="$sum" ANFS_ISO_R[sum_url]="$u"
      return 0
    fi
  done
  return 1
}

# anfs_iso_release [--offline] [--arch ARCH] <id>[@<version>]
#   The release a reference names, into ANFS_ISO_R and ANFS_ISO_R_URLS. A fixed entry is its one
#   release. A product's is the cache's when it is the one asked for; else (not --offline, nor
#   ANFS_ISO_OFFLINE=true) its find: steps are run, and the newest is cached when no version was
#   asked for. A version find: cannot see (Debian's current/ has the newest only) is taken as it
#   is: its URLs are made from the templates (an archive), and pull checks what they give.
#   Returns 1 when there is no such release, 2 when --offline and it is not known yet.
anfs_iso_release() {
  local offline="${ANFS_ISO_OFFLINE:-false}" asked="" ref id want="" picked version file sha names date sum
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --offline) offline=true; shift ;;
      --arch) asked="$2"; shift 2 ;;
      *) break ;;
    esac
  done
  ref="$1" id="${1%%@*}"
  [[ "$ref" != *@* ]] || want="${ref#*@}"
  ANFS_ISO_R=() ANFS_ISO_R_URLS=() ANFS_ISO_R_SUM_URLS=() _ANFS_ISO_V=()
  anfs_iso_known "$id" || { anfs_warn "no ISO '$id' in the catalogue"; return 1; }

  if ! _anfs_iso_is_product "$id"; then
    # one file: the architecture asked for is the one it is used as, whatever it says
    picked=$(_anfs_iso_pick_arch "$id" "") || return 1
    ANFS_ISO_R[id]="$id" ANFS_ISO_R[arch]="${asked:-${picked%% *}}"
    version=$(anfs_iso_get "$id" version)
    if [[ -n "$want" ]] && ! { [[ -n "$version" ]] && _anfs_iso_version_ok "$version" "$want"; }; then
      anfs_warn "$id is one release (${version:-no version}): there is no $id@$want"
      return 1
    fi
    ANFS_ISO_R[version]="$version"
    ANFS_ISO_R[file]=$(_anfs_iso_name "$id")
    mapfile -t ANFS_ISO_R_URLS < <(anfs_iso_get "$id" url)
    [[ -n "${ANFS_ISO_R_URLS[0]:-}" ]] || ANFS_ISO_R_URLS=()
    sum=$(anfs_iso_get "$id" checksum)
    sum="${sum,,}"
    ANFS_ISO_R[sha]="${sum#sha256:}"
    ANFS_ISO_R[sum_url]=$(anfs_iso_get "$id" checksum_url)
    ANFS_ISO_R[ref]="$id${version:+@$version}"
    return 0
  fi

  picked=$(_anfs_iso_pick_arch "$id" "$asked") || return 1
  ANFS_ISO_R[id]="$id" ANFS_ISO_R[arch]="${picked%% *}"
  _ANFS_ISO_V[arch]="${picked#* }"

  # a release the entry pins: its sum and values from the catalogue, no page read
  if [[ -n "$want" ]] && IFS="$ANFS_US" read -r names sha < <(_anfs_iso_pinned "$id" "$want" "${ANFS_ISO_R[arch]}"); then
    _anfs_iso_names_load "$names"
    _ANFS_ISO_V[version]="$want"
    _anfs_iso_product_fill "$id" || return 1
    sha="${sha,,}"
    ANFS_ISO_R[version]="$want" ANFS_ISO_R[sha]="${sha#sha256:}" ANFS_ISO_R[ref]="$id@$want"
    return 0
  fi
  if IFS=$'\t' read -r version file sha names date < <(_anfs_iso_cached "$id" "${ANFS_ISO_R[arch]}") &&
     _anfs_iso_version_ok "$version" "$want"; then
    _anfs_iso_names_load "$names"
    _ANFS_ISO_V[version]="$version"
    _anfs_iso_product_fill "$id" || return 1
    ANFS_ISO_R[version]="$version" ANFS_ISO_R[sha]="$sha" ANFS_ISO_R[ref]="$id@$version"
    return 0
  fi
  ! $offline || return 2

  if ! _anfs_iso_find "$id" "$want"; then
    # a version the publisher's page does not list: its URLs from the templates, as given
    [[ -n "$want" ]] || return 1
    _ANFS_ISO_V=([arch]="${picked#* }" [version]="$want")
    anfs_warn "$id: taking $want as it is (its URLs from the templates: an archive)"
  fi
  _anfs_iso_product_fill "$id" || return 1
  ANFS_ISO_R[version]="${_ANFS_ISO_V[version]}" ANFS_ISO_R[ref]="$id@${_ANFS_ISO_V[version]}"
  sum=$(anfs_iso_get "$id" checksum)
  sum="${sum,,}"
  ANFS_ISO_R[sha]="${sum#sha256:}"
  [[ -n "${ANFS_ISO_R[sha]}" ]] || _anfs_iso_product_sum || true
  # the newest is the cache's: what naming the product reads from now on
  [[ -n "$want" ]] ||
    _anfs_iso_cache_put "$id" "${ANFS_ISO_R[arch]}" "${ANFS_ISO_R[version]}" "${ANFS_ISO_R[file]}" "${ANFS_ISO_R[sha]}" "$(_anfs_iso_names_str)"
  return 0
}

# anfs_iso_file [--offline] [--arch ARCH] <ref>: where its release's file is in the store, there
# or not (1: no usable name, or no such release; 2: --offline and not known yet)
anfs_iso_file() {
  local -a opts=()
  local rc=0
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --offline) opts+=("$1"); shift ;;
      --arch) opts+=("$1" "$2"); shift 2 ;;
      *) break ;;
    esac
  done
  anfs_iso_release "${opts[@]}" "$1" || { rc=$?; return "$rc"; }
  if ! _anfs_iso_name_ok "${ANFS_ISO_R[file]}"; then
    anfs_warn "$1: its entry names no file in the store (filename: '${ANFS_ISO_R[file]}'; a name, with no /)"
    return 1
  fi
  echo "$ANFS_ISO_HOME/${ANFS_ISO_R[file]}"
}

# Record beside a file in the store the release it is there for (<file>.id: <ref>:<arch>), so it
# is still known once its entry has moved on to another file (iso ls: outdated). Best effort.
_anfs_iso_record_id() {
  [[ -f "$2" ]] || return 0
  printf '%s\n' "$1" > "$2.id" 2>/dev/null || true
}

# The id, and the reference without the architecture, a <file>.id records
_anfs_iso_rec_id() { local r="${1%:*}"; printf '%s\n' "${r%%@*}"; }
_anfs_iso_rec_ref() { printf '%s\n' "${1%:*}"; }

anfs_iso_fetch_id() {
  local file
  local -a force=() opts=() args=()
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --force) force=(--force); shift ;;
      --arch) opts+=(--arch "$2"); shift 2 ;;
      *) break ;;
    esac
  done
  anfs_iso_release "${opts[@]}" "$1" || return 1
  if [[ ${#ANFS_ISO_R_URLS[@]} -eq 0 ]]; then
    # An entry `iso add` made from a file: there is nowhere to download it from
    _anfs_iso_name_ok "${ANFS_ISO_R[file]}" || { anfs_warn "$1: its entry names no file in the store"; return 1; }
    file="$ANFS_ISO_HOME/${ANFS_ISO_R[file]}"
    if [[ -f "$file" ]] && { [[ -z "${ANFS_ISO_R[sha]}" ]] || _anfs_iso_verified "$file" "${ANFS_ISO_R[sha]}"; }; then
      _anfs_iso_record_id "${ANFS_ISO_R[ref]}:${ANFS_ISO_R[arch]}" "$file"
      echo "$file"
      return 0
    fi
    anfs_warn "$1: no url in the catalogue, and its file is not in the store"
    return 1
  fi
  args=(--name "${ANFS_ISO_R[file]}")
  [[ -n "${ANFS_ISO_R[sha]}" || ${#ANFS_ISO_R_SUM_URLS[@]} -lt 2 ]] || _anfs_iso_product_sum || true
  if [[ -n "${ANFS_ISO_R[sha]}" ]]; then args+=(--sha256 "${ANFS_ISO_R[sha]}")
  elif [[ -n "${ANFS_ISO_R[sum_url]}" ]]; then args+=(--checksum-url "${ANFS_ISO_R[sum_url]}")
  fi
  local rec="${ANFS_ISO_R[ref]}:${ANFS_ISO_R[arch]}"
  file=$(anfs_iso_fetch "${force[@]}" "${args[@]}" "${ANFS_ISO_R_URLS[@]}") || return 1
  _anfs_iso_record_id "$rec" "$file"
  echo "$file"
}

# --- file names to releases -----------------------------------------------------------------

# <template> as an anchored ERE into _ANFS_ISO_RE, {arch} the publisher's word <theirs>, each
# other {name} a group; the names, in order, into _ANFS_ISO_RE_NAMES
_anfs_iso_template_re() {
  local t="$1" theirs="$2" out="" c name
  _ANFS_ISO_RE_NAMES=()
  while [[ -n "$t" ]]; do
    if [[ "$t" =~ ^\{([a-z_]+)\} ]]; then
      name="${BASH_REMATCH[1]}"
      t="${t#"${BASH_REMATCH[0]}"}"
      if [[ "$name" == arch ]]; then
        out+=$(_anfs_iso_re_quote "$theirs")
      else
        out+='(.+)'
        _ANFS_ISO_RE_NAMES+=("$name")
      fi
      continue
    fi
    c="${t:0:1}" t="${t:1}"
    out+=$(_anfs_iso_re_quote "$c")
  done
  _ANFS_ISO_RE="^$out\$"
}
_anfs_iso_re_quote() {
  local s="$1" out="" c i
  for (( i = 0; i < ${#s}; i++ )); do
    c="${s:i:1}"
    case "$c" in [.\[\]\(\)\*\+\?\^\$\|\\\{\}]) out+="\\$c" ;; *) out+="$c" ;; esac
  done
  printf '%s' "$out"
}

# anfs_iso_names_of <file name>...: for each name an entry gives its file, "<name><TAB><ref>
# <TAB><arch>": a fixed entry's file, a product's newest (the cache's), or any release of a
# product whose file: template it fits (an older one on a disk). Names no entry gives are left
# out. No network.
anfs_iso_names_of() {
  local id name arch version fname kind catalog f pairs tmpl pair i ref
  local -A got=()
  local -a products=()
  while IFS="$ANFS_US" read -r id name arch version fname kind catalog; do
    [[ -n "$fname" && -z "${got[$fname]:-}" ]] || continue
    got[$fname]="$id${version:+@$version}"$'\t'"$arch"
  done < <(_anfs_iso_entries)
  while IFS= read -r f; do
    while IFS="$ANFS_US" read -r id pairs tmpl; do
      [[ -n "$tmpl" ]] && products+=("$id$ANFS_US$pairs$ANFS_US$tmpl")
    done < <(SEP="$ANFS_US" yq -r ".[] | select(has(\"find\")) | [.id, ($_ANFS_ISO_ARCH_EXPR), .file // \"\"] | join(strenv(SEP))" "$f" 2>/dev/null)
  done < <(anfs_iso_catalogs)
  for name in "$@"; do
    if [[ -n "${got[$name]:-}" ]]; then
      printf '%s\t%s\n' "$name" "${got[$name]}"
      continue
    fi
    for i in "${products[@]}"; do
      IFS="$ANFS_US" read -r id pairs tmpl <<< "$i"
      local -a ps=()
      IFS=, read -r -a ps <<< "$pairs"
      ref=""
      for pair in "${ps[@]}"; do
        _anfs_iso_template_re "$tmpl" "${pair#*=}"
        [[ "$name" =~ $_ANFS_ISO_RE ]] || continue
        local n version=""
        for n in "${!_ANFS_ISO_RE_NAMES[@]}"; do
          [[ "${_ANFS_ISO_RE_NAMES[$n]}" != version ]] || version="${BASH_REMATCH[$((n + 1))]}"
        done
        ref="$id${version:+@$version}"$'\t'"${pair%%=*}"
        break
      done
      [[ -z "$ref" ]] || { printf '%s\t%s\n' "$name" "$ref"; break; }
    done
  done
}

# anfs_iso_adopt [--arch ARCH] <ref> <file>: put a local copy of <ref>'s release into the store,
# checked against its sha256 (the entry's pinned sum, the cache's, else its publisher's checksum
# file), its sum and release recorded. Prints its path in the store. 1 when it is not that
# release's file (an older one, or damaged), or cannot be copied.
anfs_iso_adopt() {
  local -a opts=()
  local src want file got
  [[ "${1:-}" != --arch ]] || { opts=(--arch "$2"); shift 2; }
  src="$2"
  anfs_iso_release "${opts[@]}" "$1" || return 1
  _anfs_iso_name_ok "${ANFS_ISO_R[file]}" || { anfs_warn "$1: its entry names no file in the store"; return 1; }
  file="$ANFS_ISO_HOME/${ANFS_ISO_R[file]}"
  if [[ -z "${ANFS_ISO_R[sha]}" ]]; then
    if [[ ${#ANFS_ISO_R_SUM_URLS[@]} -gt 0 ]]; then _anfs_iso_product_sum || true
    elif [[ -n "${ANFS_ISO_R[sum_url]}" ]]; then
      ANFS_ISO_R[sha]=$(anfs_iso_checksum "${ANFS_ISO_R[sum_url]}" "${ANFS_ISO_R[file]}") || ANFS_ISO_R[sha]=""
    fi
  fi
  want="${ANFS_ISO_R[sha]}"
  mkdir -p "$ANFS_ISO_HOME"
  # chmod: a copy from exFAT is executable
  if ! { cp "$src" "$file.part" && chmod 644 "$file.part"; }; then
    rm -f "${file:?}.part"
    anfs_warn "could not copy $src into the store"
    return 1
  fi
  if [[ -n "$want" ]]; then
    echo "Verifying ${file##*/}" >&2
    got=$(anfs_iso_sha256 "$file.part")
    if [[ "$got" != "$want" ]]; then
      rm -f "${file:?}.part"
      anfs_warn "${ANFS_ISO_R[ref]}: ${src##*/} is not its file (sha256 $got, not $want): another release, or damaged"
      return 1
    fi
  else
    anfs_warn "${ANFS_ISO_R[ref]}: ${file##*/} not verified (no sha256 for it); pull checks it when it next fetches it"
  fi
  mv -f "$file.part" "$file"
  if [[ -n "$want" ]]; then echo "$want" > "$file.sha256"; else rm -f "${file:?}.sha256"; fi
  _anfs_iso_record_id "${ANFS_ISO_R[ref]}:${ANFS_ISO_R[arch]}" "$file"
  echo "$file"
}

# --- the iso command ------------------------------------------------------------------------
# One group for every tool that uses ISOs: the tool calls anfs_iso_cli beside its own
# declarations (after cli.sh and table.sh), and the commands below are its `iso` commands.

anfs_iso_cli() {
  cli_group iso "ISOs: the catalogue, and the store every tool shares"
  cli_cmd "iso list" "The ISOs in the store, or the catalogue's with -c

The store: ISO STATUS FILE SIZE, ISO the releases the file is (<id>@<version>).
  verified    its sha256 is recorded
  unverified  none is
  outdated    a release its entry has moved on from (iso prune deletes it)
  unlisted    no entry names it
  unknown     a catalogue cannot be read
  partial     a download not finished
-c, the catalogue: ISO STATUS ARCH VERSION FILE SIZE, one row per entry and
architecture: present, unverified, missing, invalid (its file name), or
unresolved (a product whose release no iso update has found yet).
An id, a file name or a glob over either takes some: iso ls 'deb*'" --alias ls \
    --opt "-c --catalog: The catalogue's entries, not the store's files" --arg "[iso...]"
  cli_cmd "iso catalogs" "The catalogue files, in priority order, and how many entries each has

SOURCE CATALOG ENTRIES STATUS: yours (~/.config/anfs/isos.yml, source local)
first, then each source's isos/isos.yml. ok; unreadable (not a list of entries
with ids: its entries count for nothing); none yet (yours, before iso add)."
  cli_cmd "iso update" "Ask the publishers for each product's newest release

A product is an entry with find: steps (the pages its publisher lists its
releases in). What they say is kept (~/.cache/anfs/iso-releases.tsv), so
ls -c, show and pull read it with no network. ISO STATUS ARCH VERSION WAS:
new, updated, same, or failed (the last release found is kept)." --arg "[iso...]"
  cli_cmd "iso show" "Each entry: where it is defined, its releases, files and sums

An id, or a glob over the ids. A product shows its find: steps and templates,
then per architecture the release found; a fixed entry its URLs and sum, and
the other ids that name the same file." --arg "iso..."
  cli_cmd "iso pull" "Download releases into the store and verify them

<id> is the newest release (found now when no iso update has), <id>@13 the
newest 13.x, <id>@13.7.0 that one. A file that is there is left." --alias get \
    --opt "-f --force: Download again" --opt "--arch ARCH: amd64 or arm64 (default: this machine's)" \
    --arg "iso..."
  cli_cmd "iso add" "Add an entry of your own, from a URL or a file

In ~/.config/anfs/isos.yml, first in priority. A URL is recorded, and fetched
by pull; a file is copied into the store and pinned by its sha256. The id is
the file's name without its extension unless given." \
    --opt "--id ID: Its id" --opt "--name TEXT: A description" --opt "--arch ARCH: amd64 or arm64" \
    --opt "--sha256 HEX: Pin the content" --opt "--checksum-url URL: The publisher's checksum file" \
    --opt "-f --force: Replace the entry of that id" --arg "url|file"
  cli_cmd "iso remove" "Delete ISOs from the store, or entries of your own with -c

Ids (every release of it in the store), <id>@<version>, file names, or a glob
over either. The entry stays: pull fetches it again when it has a url (a file
iso add copied in, or one no entry names, is gone for good). -c: entries of
your own from the catalogue instead, by id or glob; their files stay." --alias rm \
    --opt "-c --catalog: Remove entries of your own (~/.config/anfs/isos.yml), not files" \
    --opt "-y --yes: Do not ask before deleting" --arg "iso..."
  cli_cmd "iso path" "Print a release's path in the store, there or not" \
    --opt "--arch ARCH: amd64 or arm64 (default: this machine's)" --arg "iso"
  cli_cmd "iso prune" "Delete the files in the store no entry names now

Strays and outdated releases. Refused while a catalogue cannot be read, or when
there are no entries at all." --opt "-y --yes: Do not ask before deleting"
}

_anfs_iso_need() {
  anfs_require yq "https://github.com/mikefarah/yq, which ppm installs"
}

_anfs_iso_unknown() {
  anfs_die "no ISO '$1' in the catalogue (list them with: $CLI_TOOL iso ls -c)"
}

# Warn about each catalogue file that cannot be read; true when there is one
_anfs_iso_warn_bad() {
  local f bad=1
  while IFS= read -r f; do
    anfs_warn "$(anfs_display "$f") is not a list of entries with an id (see: yq . $(anfs_display "$f")); nothing in it is read"
    bad=0
  done < <(anfs_iso_bad_catalogs)
  return "$bad"
}

# The size of a file in bytes ("" when it is not there)
_anfs_iso_bytes() {
  [[ ! -f "$1" ]] || { wc -c < "$1" | tr -d ' '; }
}

# Every entry that counts (an id's first, in priority order), a row per architecture: id, name,
# arch (ours), version, file name, kind (fixed, product, or pinned), the catalogue file. A
# product's version and file are the cache's newest ("" before any is found); each release it
# pins is a row too (pinned), so the file an image names is never a stray. One yq per file.
_anfs_iso_entries() {
  local f id name pairs fname url version tmpl kind pinned pair cid carch cver cfile rest pv pn kv
  local -A seen=() cver_of=() cfile_of=()
  if [[ -f "$ANFS_ISO_RELEASES" ]]; then
    while IFS=$'\t' read -r cid carch cver cfile rest; do
      cver_of["$cid $carch"]="$cver" cfile_of["$cid $carch"]="$cfile"
    done < "$ANFS_ISO_RELEASES"
  fi
  while IFS= read -r f; do
    while IFS="$ANFS_US" read -r id name pairs fname url version kind pinned tmpl; do
      [[ -n "$id" && -z "${seen[$id]:-}" ]] || continue
      seen[$id]=1
      local -a ps=() pvs=()
      IFS=, read -r -a ps <<< "$pairs"
      if [[ "$kind" == true ]]; then
        for pair in "${ps[@]}"; do
          anfs_row "$id" "$name" "${pair%%=*}" "${cver_of["$id ${pair%%=*}"]:-}" "${cfile_of["$id ${pair%%=*}"]:-}" product "$f"
        done
        # the releases it pins, each architecture's file from the template (the newest's row
        # already says one that is also the newest)
        IFS='|' read -r -a pvs <<< "$pinned"
        for pv in "${pvs[@]}"; do
          [[ -n "$pv" ]] || continue
          for pair in "${ps[@]}"; do
            [[ "${cver_of["$id ${pair%%=*}"]:-}" != "${pv%%=*}" ]] || continue
            _ANFS_ISO_V=([arch]="${pair#*=}" [version]="${pv%%=*}")
            local -a pns=()
            IFS=';' read -r -a pns <<< "${pv#*=}"
            for kv in "${pns[@]}"; do [[ -z "$kv" ]] || _ANFS_ISO_V[${kv%%:*}]="${kv#*:}"; done
            pn=$(_anfs_iso_fill "$tmpl") || continue
            anfs_row "$id" "$name" "${pair%%=*}" "${pv%%=*}" "$pn" pinned "$f"
          done
        done
        continue
      fi
      if [[ -z "$fname" ]]; then
        fname="${url%%\?*}"
        fname="${fname##*/}"
      fi
      for pair in "${ps[@]}"; do
        anfs_row "$id" "$name" "${pair%%=*}" "$version" "$fname" fixed "$f"
      done
    done < <(SEP="$ANFS_US" yq -r ".[] | [.id, .name // \"\", ($_ANFS_ISO_ARCH_EXPR), .filename // \"\",
      ((.url | select(tag == \"!!seq\") | .[0]) // .url // \"\"), (.version // \"\" | tostring),
      (has(\"find\") | tostring),
      ((.releases // {}) | to_entries | map((.key | tostring) + \"=\" + (.value | to_entries
        | map(select(.key != \"sha256\")) | map(.key + \":\" + (.value | tostring)) | join(\";\"))) | join(\"|\")),
      .file // \"\"] | join(strenv(SEP))" "$f" 2>/dev/null)
  done < <(anfs_iso_catalogs)
}

# present, missing, or unverified: there, with no recorded sum
_anfs_iso_state() {
  if [[ ! -f "$1" ]]; then echo missing
  elif [[ -f "$1.sha256" ]]; then echo present
  else echo unverified
  fi
}

_anfs_iso_size() {
  [[ ! -f "$1" ]] || ls -lhL "$1" | awk '{ print $5 }'
}

# The files in the store no entry names now (strays, and releases an entry has moved on from),
# their .sha256, .part and .id with them; one path per line
_anfs_iso_strays() {
  local id name arch version fname rest f base
  local -A named=()
  while IFS="$ANFS_US" read -r id name arch version fname rest; do
    [[ -z "$fname" ]] || named[$fname]=1
  done < <(_anfs_iso_entries)
  for f in "$ANFS_ISO_HOME"/*; do
    [[ -f "$f" ]] || continue
    base="${f##*/}"
    base="${base%.sha256}"
    base="${base%.part}"
    base="${base%.id}"
    [[ -n "${named[$base]:-}" ]] || echo "$f"
  done
}

# True when no glob was given (the array named <var> is empty), or one matches a word: an id, a
# file name. Usage: _anfs_iso_wanted <var> <word>...
_anfs_iso_wanted() {
  local -n _wanted_pats="$1"
  local p w
  shift
  [[ ${#_wanted_pats[@]} -gt 0 ]] || return 0
  for p in "${_wanted_pats[@]}"; do
    for w in "$@"; do
      # shellcheck disable=SC2053 # the pattern is a glob
      [[ -n "$w" && "$w" == $p ]] && return 0
    done
  done
  return 1
}

# iso catalogs: a row per catalogue file, yours first (there or not), then each source's
cmd_iso_catalogs() {
  local i f
  _anfs_iso_need
  {
    if [[ -f "$ANFS_ISO_LOCAL_CATALOG" ]]; then
      _anfs_iso_catalog_row "$ANFS_ISO_LOCAL_CATALOG" local
    else
      anfs_row local "$ANFS_ISO_LOCAL_CATALOG" 0 "none yet"
    fi
    gitsrc_collect
    for i in "${!GITSRC_NAMES[@]}"; do
      f="$(gitsrc_dir "${GITSRC_NAMES[$i]}")/isos/isos.yml"
      [[ ! -f "$f" ]] || _anfs_iso_catalog_row "$f" "${GITSRC_NAMES[$i]}"
    done
  } | anfs_table "SOURCE CATALOG ENTRIES STATUS" "source catalog entries status"
}
_anfs_iso_catalog_row() {
  local f="$1" n=0 status=ok
  if ! grep -qvE '^[[:space:]]*(#.*|---)?$' "$f" 2>/dev/null; then
    n=0
  elif yq -e 'tag == "!!seq" and all_c(tag == "!!map" and has("id"))' "$f" >/dev/null 2>&1; then
    n=$(yq 'length' "$f" 2>/dev/null) || n=0
  else
    status=unreadable
  fi
  anfs_row "$2" "$f" "$n" "$status"
}

cmd_iso_list() {
  if ${CLI_OPT[catalog]:-false}; then
    _anfs_iso_list_catalog "$@"
  else
    _anfs_iso_list_store "$@"
  fi
}

# iso ls -c [glob...]: the catalogue, each entry and architecture with whether its file is in
# the store
_anfs_iso_list_catalog() {
  local -a pats=("$@")
  local id name arch version fname kind catalog f size bad=false
  _anfs_iso_need
  # Before the rows: an unreadable catalogue's entries are not among them
  ! _anfs_iso_warn_bad || bad=true
  size=_anfs_iso_size
  ! anfs_json_on || size=_anfs_iso_bytes
  while IFS="$ANFS_US" read -r id name arch version fname kind catalog; do
    _anfs_iso_wanted pats "$id" "$fname" "$id${version:+@$version}" || continue
    f="$ANFS_ISO_HOME/$fname"
    if [[ "$kind" == product && -z "$fname" ]]; then
      anfs_row "$id" unresolved "$arch" "" "" "" "$name" "$catalog"
    elif _anfs_iso_name_ok "$fname"; then
      anfs_row "$id" "$(_anfs_iso_state "$f")" "$arch" "$version" "$fname" "$($size "$f")" "$name" "$catalog"
    else
      # an entry with no file name, or one that is not a name in the store, has no file
      anfs_row "$id" invalid "$arch" "$version" "$fname" "" "$name" "$catalog"
    fi
  done < <(_anfs_iso_entries) |
    anfs_table "ISO STATUS ARCH VERSION FILE SIZE" "iso status architecture version file size name catalog"
  [[ -n "$(anfs_iso_catalogs)" ]] || anfs_json_on ||
    anfs_warn "no ISO catalogue: isos/isos.yml in a source, or $(anfs_display "$ANFS_ISO_LOCAL_CATALOG") ($CLI_TOOL iso add)"
  ! $bad
}

# iso ls [glob...]: the files in the store, each with the releases that name it (else the one it
# was fetched for, from <file>.id) and its status
_anfs_iso_list_store() {
  local -a pats=("$@")
  local id name arch version fname kind catalog f base ids rec rid plain state size rows="" bad=false
  local -A named=() known=()
  _anfs_iso_need
  ! _anfs_iso_warn_bad || bad=true
  size=_anfs_iso_size
  ! anfs_json_on || size=_anfs_iso_bytes
  while IFS="$ANFS_US" read -r id name arch version fname kind catalog; do
    known[$id]=1
    _anfs_iso_name_ok "$fname" || continue
    [[ " ${named[$fname]:-} " == *" $id${version:+@$version} "* ]] ||
      named[$fname]+="${named[$fname]:+ }$id${version:+@$version}"
  done < <(_anfs_iso_entries)

  # a file no entry names now and nothing recorded: an older release, if a template fits it
  local -a loose=()
  local -A fits=()
  for f in "$ANFS_ISO_HOME"/*; do
    base="${f##*/}"
    [[ -f "$f" && ! -f "$f.id" && -z "${named[$base]:-}" ]] || continue
    case "$base" in *.sha256|*.id|*.part) continue ;; esac
    loose+=("$base")
  done
  if [[ ${#loose[@]} -gt 0 ]]; then
    while IFS=$'\t' read -r base rec arch; do fits[$base]="$rec:$arch"; done < <(anfs_iso_names_of "${loose[@]}")
  fi

  for f in "$ANFS_ISO_HOME"/*; do
    [[ -f "$f" ]] || continue
    base="${f##*/}"
    case "$base" in *.sha256|*.id) continue ;; esac
    if [[ "$base" == *.part ]]; then
      base="${base%.part}"
      # a download again beside a whole file: the file's row is the one
      [[ ! -f "$ANFS_ISO_HOME/$base" ]] || continue
      ids="${named[$base]:-}" state=partial
    else
      ids="${named[$base]:-}"
      if [[ -n "$ids" ]]; then
        if [[ -f "$f.sha256" ]]; then state=verified; else state=unverified; fi
      else
        rec="${fits[$base]:-}"
        [[ ! -f "$f.id" ]] || rec="$(head -n1 "$f.id")"
        rid=""
        [[ -z "$rec" ]] || rid=$(_anfs_iso_rec_id "$rec")
        ids=""
        [[ -z "$rec" ]] || ids=$(_anfs_iso_rec_ref "$rec")
        state=unlisted
        # fetched for an entry that names another file now
        [[ -z "$rid" || -z "${known[$rid]:-}" ]] || state=outdated
        # a catalogue that cannot be read may name it: not known to be unlisted
        ! $bad || state=unknown
      fi
    fi
    plain=""
    for rid in $ids; do plain+=" ${rid%%@*}"; done
    # shellcheck disable=SC2086 # the ids are words
    _anfs_iso_wanted pats $ids $plain "$base" || continue
    rows+="$(anfs_row "$ids" "$state" "$base" "$($size "$f")")"$'\n'
  done
  printf '%s' "$rows" | anfs_table "ISO STATUS FILE SIZE" "iso[] status file size"
  if [[ -z "$rows" ]] && ! anfs_json_on; then
    if [[ ${#pats[@]} -gt 0 ]]; then
      anfs_warn "nothing in the store matches ${pats[*]} (the catalogue: $CLI_TOOL iso ls -c ${pats[*]})"
    else
      anfs_warn "nothing in the store ($(anfs_display "$ANFS_ISO_HOME")): $CLI_TOOL iso pull <id> (the catalogue: $CLI_TOOL iso ls -c)"
    fi
  fi
  ! $bad
}

# The ids <id|glob>... name, in catalogue order and each once, into _ANFS_ISO_IDS. An id the
# catalogue does not have, or a glob that matches none, is an error. <id>@<version> keeps its
# version.
_anfs_iso_resolve() {
  local arg id matched
  local -a all=()
  local -A seen=()
  _ANFS_ISO_IDS=()
  mapfile -t all < <(anfs_iso_ids)
  for arg in "$@"; do
    if [[ "$arg" != *[\*\?\[]* ]]; then
      anfs_iso_known "$arg" || _anfs_iso_unknown "$arg"
      [[ -n "${seen[$arg]:-}" ]] || { seen[$arg]=1; _ANFS_ISO_IDS+=("$arg"); }
      continue
    fi
    matched=false
    for id in "${all[@]}"; do
      # shellcheck disable=SC2053 # the pattern is a glob
      [[ "$id" == $arg ]] || continue
      matched=true
      [[ -n "${seen[$id]:-}" ]] || { seen[$id]=1; _ANFS_ISO_IDS+=("$id"); }
    done
    $matched || anfs_die "no ISO in the catalogue matches $arg (list them with: $CLI_TOOL iso ls -c)"
  done
}

cmd_iso_show() {
  local id catalog file field value recorded size others first=true
  local -A named=()
  local eid ename earch ever efname ekind ecat
  _anfs_iso_need
  _anfs_iso_resolve "$@"
  while IFS="$ANFS_US" read -r eid ename earch ever efname ekind ecat; do
    [[ -z "$efname" || " ${named[$efname]:-} " == *" $eid "* ]] || named[$efname]+="${named[$efname]:+ }$eid"
  done < <(_anfs_iso_entries)
  for id in "${_ANFS_ISO_IDS[@]}"; do
    $first || echo
    first=false
    catalog=$(_anfs_iso_catalog_of "${id%%@*}") || _anfs_iso_unknown "$id"
    echo "id:            $id"
    if _anfs_iso_is_product "$id"; then
      _anfs_iso_show_product "$id" "$catalog"
      continue
    fi
    file=$(anfs_iso_file "$id") || return 1
    recorded=""
    [[ ! -f "$file.sha256" ]] || recorded=$(cat "$file.sha256")
    size=$(_anfs_iso_size "$file")
    for field in name architecture version url checksum checksum_url; do
      while IFS= read -r value; do
        [[ -z "$value" ]] || printf '%-14s %s\n' "$field:" "$value"
      done < <(anfs_iso_get "$id" "$field")
    done
    echo "catalog:       $(anfs_display "$catalog")"
    echo "file:          $(anfs_display "$file")"
    others=" ${named[${file##*/}]:-} "
    others="${others// ${id%%@*} / }"
    others="${others# }"
    others="${others% }"
    [[ -z "$others" ]] || echo "same file:     $others"
    echo "state:         $(_anfs_iso_state "$file")${size:+ ($size)}"
    echo "sha256:        ${recorded:-not recorded}"
  done
}

# A product's entry: its steps and templates, then per architecture the release the cache has
_anfs_iso_show_product() {
  local id="$1" catalog="$2" value pair version file sha names date f size
  local -a ps=()
  value=$(anfs_iso_get "$id" name)
  [[ -z "$value" ]] || echo "name:          $value"
  echo "arch:          $(_anfs_iso_arch_pairs "$id" | sed 's/,/, /g')"
  while IFS="$ANFS_US" read -r f value; do
    echo "find:          $f"
    echo "  match:       $value"
  done < <(ID="${id%%@*}" SEP="$ANFS_US" yq -r '.[] | select(.id == strenv(ID)) | .find[] | [.from // "", .match // ""] | join(strenv(SEP))' "$catalog" 2>/dev/null)
  echo "file:          $(anfs_iso_get "$id" file)"
  while IFS= read -r value; do
    [[ -z "$value" ]] || echo "url:           $value"
  done < <(anfs_iso_get "$id" url)
  value=$(anfs_iso_get "$id" checksum_url)
  [[ -z "$value" ]] || echo "checksum_url:  $value"
  echo "catalog:       $(anfs_display "$catalog")"
  IFS=, read -r -a ps <<< "$(_anfs_iso_arch_pairs "$id")"
  for pair in "${ps[@]}"; do
    if IFS=$'\t' read -r version file sha names date < <(_anfs_iso_cached "${id%%@*}" "${pair%%=*}"); then
      f="$ANFS_ISO_HOME/$file"
      size=$(_anfs_iso_size "$f")
      printf '%-14s %s\n' "${pair%%=*}:" "$version, found $date"
      printf '  %-12s %s\n' "file:" "$(anfs_display "$f") ($(_anfs_iso_state "$f")${size:+, $size})"
      printf '  %-12s %s\n' "sha256:" "${sha:-none found}"
    else
      printf '%-14s %s\n' "${pair%%=*}:" "no release found yet ($CLI_TOOL iso update ${id%%@*})"
    fi
  done
}

# iso update [id|glob...]: each product's newest release, asked of its publisher
cmd_iso_update() {
  local id pair was version file sha names date status rc=0 rows=""
  local -a ids=() ps=()
  _anfs_iso_need
  if [[ $# -gt 0 ]]; then
    _anfs_iso_resolve "$@"
    for id in "${_ANFS_ISO_IDS[@]}"; do
      if _anfs_iso_is_product "$id"; then ids+=("${id%%@*}")
      else anfs_json_on || anfs_info "$id is a fixed release: nothing to ask its publisher"
      fi
    done
  else
    while IFS= read -r id; do
      ! _anfs_iso_is_product "$id" || ids+=("$id")
    done < <(anfs_iso_ids)
    [[ ${#ids[@]} -gt 0 ]] || anfs_json_on || anfs_info "No product in the catalogue: every entry is a fixed release"
  fi
  for id in "${ids[@]}"; do
    IFS=, read -r -a ps <<< "$(_anfs_iso_arch_pairs "$id")"
    for pair in "${ps[@]}"; do
      was=""
      IFS=$'\t' read -r was file sha names date < <(_anfs_iso_cached "$id" "${pair%%=*}") || was=""
      # what is cached is what a release without a version reads: set it aside to ask again
      if ANFS_ISO_OFFLINE=false _anfs_iso_update_one "$id" "${pair%%=*}"; then
        version="${ANFS_ISO_R[version]}"
        if [[ -z "$was" ]]; then status=new
        elif [[ "$was" == "$version" ]]; then status=same was=""
        else status=updated
        fi
        rows+="$(anfs_row "$id" "$status" "${pair%%=*}" "$version" "$was" "${ANFS_ISO_R[file]}")"$'\n'
      else
        rc=1
        rows+="$(anfs_row "$id" failed "${pair%%=*}" "$was" "" "")"$'\n'
      fi
    done
  done
  printf '%s' "$rows" | anfs_table "ISO STATUS ARCH VERSION WAS" "iso status architecture version was file"
  return "$rc"
}

# Find <id>'s newest for <arch> now, the cache's line set aside (and kept when the lookup fails)
_anfs_iso_update_one() {
  local id="$1" arch="$2" saved="" tmp
  if [[ -f "$ANFS_ISO_RELEASES" ]]; then
    saved=$(awk -F'\t' -v id="$id" -v arch="$arch" '$1 == id && $2 == arch' "$ANFS_ISO_RELEASES")
    tmp="$ANFS_ISO_RELEASES.tmp.$$"
    awk -F'\t' -v id="$id" -v arch="$arch" '!($1 == id && $2 == arch)' "$ANFS_ISO_RELEASES" > "$tmp" && mv -f "$tmp" "$ANFS_ISO_RELEASES"
  fi
  if anfs_iso_release --arch "$arch" "$id"; then
    return 0
  fi
  [[ -z "$saved" ]] || printf '%s\n' "$saved" >> "$ANFS_ISO_RELEASES"
  return 1
}

cmd_iso_pull() {
  local ref file rc=0
  local -a opts=()
  _anfs_iso_need
  ! ${CLI_OPT[force]:-false} || opts+=(--force)
  [[ -z "${CLI_OPT[arch]:-}" ]] || opts+=(--arch "${CLI_OPT[arch]}")
  # Every id is checked before anything is downloaded
  for ref in "$@"; do
    anfs_iso_known "$ref" || _anfs_iso_unknown "$ref"
  done
  for ref in "$@"; do
    if file=$(anfs_iso_fetch_id "${opts[@]}" "$ref"); then
      anfs_json_on || anfs_info "$ref: $(anfs_display "$file") ($(_anfs_iso_size "$file"))"
      anfs_result id "$ref" file "$file"
    else
      anfs_warn "$ref: could not be downloaded and verified"
      rc=1
    fi
  done
  return "$rc"
}

# Write $ANFS_ISO_LOCAL_CATALOG through <yq args...>, in place: the file may be a link into a
# customization repo, which a rename would replace
_anfs_iso_catalog_write() {
  local out
  out=$(yq "$@") || anfs_die "could not write $(anfs_display "$ANFS_ISO_LOCAL_CATALOG")"
  mkdir -p "$(dirname "$ANFS_ISO_LOCAL_CATALOG")"
  printf '%s\n' "$out" > "$ANFS_ISO_LOCAL_CATALOG"
}

cmd_iso_add() {
  local src="$1" id="${CLI_OPT[id]:-}" sha="${CLI_OPT[sha256]:-}" sum_url="${CLI_OPT[checksum-url]:-}"
  local force=${CLI_OPT[force]:-false} url="" fname file="" got catalog
  local entry='{"id": strenv(ID), "name": strenv(NAME), "architecture": strenv(ARCH), "url": strenv(URL),
    "filename": strenv(FNAME), "checksum": strenv(SUM), "checksum_url": strenv(SUM_URL)}
    | with_entries(select(.value != ""))'
  _anfs_iso_need
  [[ -z "$sha" || -z "$sum_url" ]] || cli_usage_err "--sha256 or --checksum-url, not both"
  sha="${sha,,}"
  sha="${sha#sha256:}"
  [[ -z "$sha" || "$sha" =~ ^[0-9a-f]{64}$ ]] || cli_usage_err "--sha256 takes 64 hex digits"

  if [[ "$src" == *://* ]]; then
    url="$src"
    fname="${src%%\?*}"
    fname="${fname##*/}"
    [[ -n "$fname" ]] || anfs_die "$src names no file"
  else
    [[ -f "$src" ]] || anfs_die "$src is not a URL or a file"
    [[ -z "$sum_url" ]] || cli_usage_err "--checksum-url is for a URL; a file is hashed"
    fname="${src##*/}"
    file="$ANFS_ISO_HOME/$fname"
  fi
  [[ -n "$id" ]] || id="${fname%.*}"
  [[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || cli_usage_err "'$id' is not an id (letters, digits, . _ -); give one with --id"
  if catalog=$(_anfs_iso_catalog_of "$id") && ! $force; then
    anfs_fail 73 "the catalogue has '$id' already ($(anfs_display "$catalog")); -f replaces it with yours"
  fi

  if [[ -n "$file" ]]; then
    got=$(anfs_iso_sha256 "$src")
    [[ -z "$sha" || "$sha" == "$got" ]] || anfs_die "$src: its sha256 is $got, not $sha"
    if [[ ! "$src" -ef "$file" ]]; then
      if [[ -f "$file" ]] && ! $force && [[ "$(anfs_iso_sha256 "$file")" != "$got" ]]; then
        anfs_fail 73 "the store has another $fname already; -f replaces it"
      fi
      mkdir -p "$ANFS_ISO_HOME"
      cp "$src" "$file"
    fi
    echo "$got" > "$file.sha256"
    _anfs_iso_record_id "$id:${CLI_OPT[arch]:-amd64}" "$file"
    sha="$got"
  else
    # default name: the URL's last part, as the downloader's
    fname=""
  fi

  export ID="$id" NAME="${CLI_OPT[name]:-}" ARCH="${CLI_OPT[arch]:-}" URL="$url" FNAME="$fname"
  export SUM="${sha:+sha256:$sha}" SUM_URL="$sum_url"
  if [[ -s "$ANFS_ISO_LOCAL_CATALOG" ]]; then
    _anfs_iso_catalog_write "(. // []) | del(.[] | select(.id == strenv(ID))) | . + [$entry]" "$ANFS_ISO_LOCAL_CATALOG"
  else
    _anfs_iso_catalog_write -n "[$entry]"
  fi
  if [[ -n "$file" ]]; then
    anfs_json_on || anfs_info "Added $id: $(anfs_display "$file"), sha256 $sha"
  else
    anfs_json_on || anfs_info "Added $id: $url (fetch it with: $CLI_TOOL iso pull $id)"
  fi
  anfs_result id "$id" file "$(anfs_iso_file --offline "$id")" catalog "$ANFS_ISO_LOCAL_CATALOG"
}

cmd_iso_remove() {
  if ${CLI_OPT[catalog]:-false}; then
    _anfs_iso_remove_entries "$@"
  else
    _anfs_iso_remove_files "$@"
  fi
}

# anfs_iso_files_of <var> <ref> [arch]: the store's files a reference names, into the array
# named <var>, the newest release first: <id> is every release of it there (the entry's files,
# those its .id files say were fetched for it, and those its file: template fits), <id>@<version>
# those of that version; [arch] only that architecture's. None there: the array is empty.
anfs_iso_files_of() {
  local -n _files_of="$1"
  local ref="$2" id="${2%%@*}" only="${3:-}" want="" f base rec rref eid ename earch ever efname rest
  [[ "$ref" != *@* ]] || want="${ref#*@}"
  local -A seen=()
  local -a loose=() later=()
  # the entry's own files: one with no version first; the releases (newest found, pinned) are
  # sorted with the others below
  while IFS="$ANFS_US" read -r eid ename earch ever efname rest; do
    [[ "$eid" == "$id" && -n "$efname" ]] && _anfs_iso_name_ok "$efname" || continue
    [[ -z "$only" || "$earch" == "$only" ]] || continue
    _anfs_iso_version_ok "$ever" "$want" || [[ -z "$ever" && -z "$want" ]] || continue
    f="$ANFS_ISO_HOME/$efname"
    [[ -e "$f" || -e "$f.part" ]] || continue
    [[ -z "${seen[$f]:-}" ]] || continue
    seen[$f]=1
    if [[ -n "$ever" ]]; then later+=("$ever"$'\t'"$f"); else _files_of+=("$f"); fi
  done < <(_anfs_iso_entries)
  for f in "$ANFS_ISO_HOME"/*; do
    [[ -f "$f" ]] || continue
    case "$f" in *.sha256|*.id|*.part) continue ;; esac
    if [[ -f "$f.id" ]]; then
      rec=$(head -n1 "$f.id")
    else
      loose+=("${f##*/}")
      continue
    fi
    _anfs_iso_files_of_take "$rec" "$f"
  done
  if [[ ${#loose[@]} -gt 0 ]]; then
    while IFS=$'\t' read -r base rref earch; do
      _anfs_iso_files_of_take "$rref:$earch" "$ANFS_ISO_HOME/$base"
    done < <(anfs_iso_names_of "${loose[@]}")
  fi
  # the newest first: the entry's own file, then the others by version, highest first
  if [[ ${#later[@]} -gt 0 ]]; then
    while IFS= read -r f; do _files_of+=("${f#*$'\t'}"); done < <(printf '%s\n' "${later[@]}" | sort -t$'\t' -k1,1Vr)
  fi
}
# One file of anfs_iso_files_of's, its record <rec>: kept when it is <id>'s, of <want>
_anfs_iso_files_of_take() {
  local rec="$1" f="$2" rref
  [[ "$(_anfs_iso_rec_id "$rec")" == "$id" && -z "${seen[$f]:-}" ]] || return 0
  [[ -z "$only" || "$rec" != *:* || "${rec##*:}" == "$only" ]] || return 0
  rref=$(_anfs_iso_rec_ref "$rec")
  [[ -z "$want" ]] || { [[ "$rref" == *@* ]] && _anfs_iso_version_ok "${rref#*@}" "$want"; } || return 0
  seen[$f]=1
  later+=("${rref#*@}"$'\t'"$f")
}

# iso rm <id|file|glob>...: delete files from the store, with their sum, .part and .id
_anfs_iso_remove_files() {
  local arg id f base path matched name arch version fname kind catalog rest hit
  local -a files=() lost=() fids=() of=()
  local -A seen=() named=() first_id=()
  _anfs_iso_need
  while IFS="$ANFS_US" read -r id name arch version fname kind catalog; do
    _anfs_iso_name_ok "$fname" || continue
    named[$fname]+="${named[$fname]:+ }$id"
    [[ -n "${first_id[$fname]:-}" ]] || first_id[$fname]="$id"
  done < <(_anfs_iso_entries)

  # Every argument is resolved before anything is deleted
  for arg in "$@"; do
    if [[ "$arg" != *[\*\?\[]* ]] && anfs_iso_known "$arg"; then
      of=()
      anfs_iso_files_of of "$arg"
      if [[ ${#of[@]} -eq 0 ]]; then
        # nothing of it here: said so below. A name that is not one in the store is an error
        local frc=0
        path=$(ANFS_ISO_OFFLINE=true anfs_iso_file "$arg") || frc=$?
        [[ $frc -ne 1 ]] || return 1
        [[ $frc -eq 0 ]] || path="$ANFS_ISO_HOME/${arg%%@*}"
        of=("$path")
      fi
      for path in "${of[@]}"; do
        [[ -n "${seen[$path]:-}" ]] || { seen[$path]=1; files+=("$path"); fids+=("$arg"); }
      done
      continue
    fi
    # a file name, or a glob over the store's files and the ids that name them
    matched=false
    for f in "$ANFS_ISO_HOME"/*; do
      [[ -f "$f" ]] || continue
      base="${f##*/}"
      case "$base" in *.sha256|*.id) continue ;; esac
      base="${base%.part}"
      path="$ANFS_ISO_HOME/$base"
      # shellcheck disable=SC2053 # the pattern is a glob
      if [[ "$base" != $arg ]]; then
        hit=false
        for id in ${named[$base]:-}; do [[ "$id" != $arg ]] || hit=true; done
        $hit || continue
      fi
      matched=true
      [[ -n "${seen[$path]:-}" ]] || { seen[$path]=1; files+=("$path"); fids+=("${first_id[$base]:-}"); }
    done
    if ! $matched; then
      [[ "$arg" == *[\*\?\[]* ]] || _anfs_iso_unknown "$arg"
      anfs_die "nothing in the store matches $arg (list it with: $CLI_TOOL iso ls)"
    fi
  done

  local i
  for i in "${!files[@]}"; do
    f="${files[$i]}"
    [[ -f "$f" ]] || continue
    # no url to pull it from again: an entry iso add made from a file, or no entry at all
    if [[ -z "${fids[$i]}" || -z "$(anfs_iso_get "${fids[$i]}" url)" ]]; then lost+=("${f##*/}"); fi
  done
  local names=()
  for f in "${files[@]}"; do [[ ! -e "$f" && ! -e "$f.part" ]] || names+=("${f##*/}"); done
  if [[ ${#names[@]} -gt 0 ]]; then
    if [[ ${#lost[@]} -gt 0 ]]; then
      anfs_confirm "this deletes ${names[*]} from $(anfs_display "$ANFS_ISO_HOME"); nothing can pull ${lost[*]} again (no url in the catalogue)" "Delete?"
    else
      anfs_confirm "this deletes ${names[*]} from $(anfs_display "$ANFS_ISO_HOME")" "Delete?"
    fi
  fi
  for i in "${!files[@]}"; do
    f="${files[$i]}"
    if [[ -e "$f" || -e "$f.sha256" || -e "$f.part" || -e "$f.id" ]]; then
      rm -f "${f:?}" "${f:?}.sha256" "${f:?}.part" "${f:?}.id"
      anfs_json_on || anfs_info "Deleted $(anfs_display "$f")"
    else
      anfs_json_on || anfs_info "${fids[$i]:-${f##*/}}: not in the store"
    fi
    anfs_result id "${fids[$i]}" file "$f"
  done
}

# iso rm -c <id|glob>...: drop entries of your own from $ANFS_ISO_LOCAL_CATALOG; their files stay
_anfs_iso_remove_entries() {
  local arg id catalog matched local_display
  local -a ids=() mine=()
  local -A seen=()
  _anfs_iso_need
  local_display="$(anfs_display "$ANFS_ISO_LOCAL_CATALOG")"
  [[ ! -s "$ANFS_ISO_LOCAL_CATALOG" ]] || mapfile -t mine < <(yq -r '.[].id // ""' "$ANFS_ISO_LOCAL_CATALOG" 2>/dev/null)
  for arg in "$@"; do
    if [[ "$arg" != *[\*\?\[]* ]]; then
      catalog=$(_anfs_iso_catalog_of "$arg") || _anfs_iso_unknown "$arg"
      [[ "$catalog" == "$ANFS_ISO_LOCAL_CATALOG" ]] ||
        anfs_die "$arg is defined in $(anfs_display "$catalog"): -c removes an entry of yours ($local_display) only; a source's catalogue is changed in the source"
      [[ -n "${seen[$arg]:-}" ]] || { seen[$arg]=1; ids+=("$arg"); }
      continue
    fi
    matched=false
    for id in "${mine[@]}"; do
      # shellcheck disable=SC2053 # the pattern is a glob
      [[ -n "$id" && "$id" == $arg ]] || continue
      matched=true
      [[ -n "${seen[$id]:-}" ]] || { seen[$id]=1; ids+=("$id"); }
    done
    $matched || anfs_die "none of your entries ($local_display) matches $arg; a source's catalogue is changed in the source"
  done

  anfs_confirm "this removes the entries ${ids[*]} from $local_display (their files stay in the store: $CLI_TOOL iso rm deletes them)" "Remove?"
  for id in "${ids[@]}"; do
    ID="$id" _anfs_iso_catalog_write 'del(.[] | select(.id == strenv(ID)))' "$ANFS_ISO_LOCAL_CATALOG"
    if anfs_json_on; then
      :
    elif catalog=$(_anfs_iso_catalog_of "$id"); then
      anfs_info "Removed the entry $id from $local_display; $(anfs_display "$catalog")'s $id is the catalogue's again"
    else
      anfs_info "Removed the entry $id from $local_display"
    fi
    anfs_result id "$id" catalog "$ANFS_ISO_LOCAL_CATALOG"
  done
}

cmd_iso_path() {
  local -a opts=()
  _anfs_iso_need
  anfs_iso_known "$1" || _anfs_iso_unknown "$1"
  [[ -z "${CLI_OPT[arch]:-}" ]] || opts=(--arch "${CLI_OPT[arch]}")
  anfs_iso_file "${opts[@]}" "$1" || return 1
}

cmd_iso_prune() {
  local f
  local -a strays=()
  _anfs_iso_need
  # A catalogue that cannot be read names nothing, and with no entries every file is a stray:
  # neither is a reason to empty the store
  ! _anfs_iso_warn_bad || anfs_die "not pruning: the files that catalogue names cannot be told from the strays"
  [[ -n "$(_anfs_iso_entries)" ]] ||
    anfs_die "not pruning: the catalogue has no entries, so every file in $(anfs_display "$ANFS_ISO_HOME") would go"
  mapfile -t strays < <(_anfs_iso_strays)
  if [[ ${#strays[@]} -eq 0 ]]; then
    anfs_json_on || anfs_info "Nothing to prune in $(anfs_display "$ANFS_ISO_HOME")"
    anfs_result deleted 0
    return 0
  fi
  for f in "${strays[@]}"; do
    printf '  %-6s %s\n' "$(_anfs_iso_size "$f")" "${f##*/}"
  done >&2
  anfs_confirm "this deletes ${#strays[@]} files no catalogue entry names from $(anfs_display "$ANFS_ISO_HOME")" "Delete them?"
  rm -f "${strays[@]}"
  anfs_json_on || anfs_info "Deleted ${#strays[@]} files"
  anfs_result deleted "${#strays[@]}"
}

# What cli.sh asks for on a tab press: the ids, read off the catalogue files' `- id:` lines, and
# <id>@<version> for each release the cache has. No yq, no source list (so every clone's
# catalogue, listed or not): a tab press has a budget (iso.bats). An entry whose id is not its
# first key is not offered.
complete_iso() {
  local f line id arch version rest
  local -A seen=()
  for f in "$ANFS_ISO_LOCAL_CATALOG" "$ANFS_SOURCES_HOME"/*/isos/isos.yml; do
    [[ -f "$f" ]] || continue
    while IFS= read -r line; do
      [[ "$line" =~ ^[[:space:]]*-[[:space:]]+id:(.*)$ ]] || continue
      line="${BASH_REMATCH[1]%%[[:space:]]#*}"
      line="${line//[[:space:]\"\']/}"
      [[ -z "$line" || -n "${seen[$line]:-}" ]] || { seen[$line]=1; printf '%s\n' "$line"; }
    done < "$f"
  done
  [[ -f "$ANFS_ISO_RELEASES" ]] || return 0
  while IFS=$'\t' read -r id arch version rest; do
    [[ -z "${seen[$id]:-}" || -z "$version" || -n "${seen[$id@$version]:-}" ]] || { seen[$id@$version]=1; printf '%s\n' "$id@$version"; }
  done < "$ANFS_ISO_RELEASES"
}
