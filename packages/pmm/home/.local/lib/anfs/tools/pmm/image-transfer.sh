#!/usr/bin/env bash
# pmm library: a build moved between hosts: `image import` (an export made a build here), and
# `image push` / `image pull` over a transport. Sourced by ~/.local/bin/pmm; functions only.
#
# import is the primitive. An export (image-export.sh: the qcow2, its UEFI vars, its manifest)
# becomes this host's current build of the image: the disk as <key>.qcow2 in
# $_PMM_IMAGE_BUILDS/<org>/<name>/<arch>/, the root image's ssh key in <org>/<root>/.key/ when
# this host has none, and a meta.yml whose imported: says where it came from. It is verified
# first: the checksums, and the resource key, which must be the one this host's resource of
# the image has (the whole from: chain alike), else it is refused; -f imports it anyway, stale
# (a machine's up builds it here then). An imported build is current while the resource key
# stays the same (build_imported_current), though its parents are not built here.
#
# A transport moves an export between this host and a place. push is export here + put; pull is
# get + import here. A place is written <scheme>://... or a plain ssh host:
#
#   <host>           ssh (the tailnet's host name, or anything in ~/.ssh/config): rsync over
#                    ssh, resumable (--partial) and compressed; put runs `pmm image import`
#                    there, get runs `pmm image export -c` there
#   s3://<bucket>/<prefix>   (not yet) Cloudflare R2 or any S3 API: put uploads the three files
#                    under <prefix>/<image>/<arch>/<key>/ and a <prefix>/<image>/<arch>/current
#                    naming the key; get reads current and downloads them
#   oci://<registry>/<repo>  (not yet) an OCI registry (an RWS tenant service; oras): put pushes
#                    an artifact <repo>/<image>:<arch>-<key> (and :<arch>) with the three files
#                    as layers; get pulls :<arch>
#
# A transport <t> is two functions; adding one changes neither push nor pull:
#   xfer_<t>_put <place> <manifest>          the export beside <manifest> is there afterwards, a
#                                            build there where the place runs pmm (ssh)
#   xfer_<t>_get <place> <image> <arch> <dir>   the place's export of <image> for <arch> copied
#                                            into <dir>; prints the manifest's path
#
# ANFS_PMM_SSH and ANFS_PMM_RSYNC are the commands (default ssh, rsync), for a ProxyJump-free test or
# wrapper. On the far side pmm is run as $ANFS_PMM_REMOTE_PMM in a non-interactive shell, whose PATH
# has no rc's additions: ANFS_PMM_REMOTE_PATH is put in front of it.

: "${ANFS_PMM_SSH:=ssh}"
: "${ANFS_PMM_RSYNC:=rsync}"
: "${ANFS_PMM_REMOTE_PMM:=pmm}"
: "${ANFS_PMM_REMOTE_PATH:=\$HOME/.local/bin:/opt/homebrew/bin:/home/linuxbrew/.linuxbrew/bin:/usr/local/bin}"

# Where pushed and pulled files wait for their import (`image import --inbox` prints it)
xfer_inbox() { echo "$ANFS_PMM_CACHE_HOME/inbox"; }

# The transport for a place: ssh | s3 | oci; 64 for a scheme there is none for
xfer_kind() {
  case "$1" in
    s3://*|r2://*) echo s3 ;;
    oci://*) echo oci ;;
    *://*) cli_usage_err "no transport for ${1%%://*}:// (a host for ssh, s3://, oci://)" ;;
    -*|"") cli_usage_err "a host is an ssh host name, not '$1'" ;;
    *) echo ssh ;;
  esac
}

# --- import ---------------------------------------------------------------------------------------

# `pmm image import [-f] [-n] [--move] [--name N] [--arch A] <file>`: an export made this host's
# current build of its image. <file> is the qcow2 or its manifest.
cmd_image_import() {
  local file="${1:-}" force=${CLI_OPT[force]:-false} dry=${CLI_OPT[dry-run]:-false} move=${CLI_OPT[move]:-false}
  local want_name="${CLI_OPT[name]:-}" want_arch="${CLI_OPT[arch]:-}" from="${CLI_OPT[from]:-}"
  local man dir name arch key defkey mykey id bname mdir vars stale=false why="" root keyd priv cloud
  if ${CLI_OPT[inbox]:-false}; then
    mkdir -p "$(xfer_inbox)"
    xfer_inbox
    return 0
  fi
  [[ -n "$file" ]] || cli_usage_err "import takes an exported qcow2 or its manifest"
  [[ -f "$file" ]] || anfs_fail 66 "$file: no such file"
  if [[ "$file" == *.manifest.yml ]]; then man="$file"
  else man=$(export_manifest "$file")
  fi
  [[ -f "$man" ]] || anfs_fail_next 65 "pmm image export <image>" "$(tilde "$man"): no manifest beside $(tilde "$file"); an export writes one"
  dir=$(cd "$(dirname "$man")" && pwd)
  [[ "$(yq -r '.format // ""' "$man" 2>/dev/null)" == "$PMM_EXPORT_FORMAT" ]] ||
    anfs_fail 65 "$(tilde "$man") is not a $PMM_EXPORT_FORMAT manifest"
  [[ "$(yq -r .backend "$man")" == qemu ]] || anfs_fail 65 "$(tilde "$man"): only qemu builds are imported"
  name=$(yq -r .image "$man") arch=$(yq -r .arch "$man") key=$(yq -r .key "$man")
  defkey=$(yq -r '.resource_key // ""' "$man")
  file="$dir/$(yq -r .file "$man")"
  [[ "$key" =~ ^[0-9a-f]{16}$ ]] || anfs_fail 65 "$(tilde "$man"): its key is not a build key"
  [[ -z "$want_arch" || "$(arch_norm "$want_arch")" == "$arch" ]] || anfs_fail 65 "$(tilde "$file") is an $arch build, not $(arch_norm "$want_arch") (--arch)"
  [[ -z "$want_name" ]] || name="$want_name"

  # this host's resource of it, and whether it is the one the build is of
  if id=$(canon "$name" 2>/dev/null) && [[ -n "$id" ]]; then
    bname=$(img_bname "$id")
    [[ "$(img_backend "$id")" == qemu ]] || anfs_fail 65 "$id is a $(img_backend "$id") image here"
    grep -qx "$arch" <<< "$(img_arches "$id")" || anfs_fail 65 "$id is not built for $arch here ($(img_arches "$id" | paste -sd, -))"
    mykey=$(def_key "$id" "$arch" 2>/dev/null) || mykey=""
    if [[ -z "$defkey" ]]; then why="the export's build was stale where it was made (no resource key)"
    elif [[ -z "$mykey" ]]; then why="$id's resource key cannot be computed here (pmm image validate $id)"
    elif [[ "$mykey" != "$defkey" ]]; then why="$id's resource here ($mykey) is not the one the build is of ($defkey)"
    fi
  else
    id=$(yq -r .id "$man") bname="$name"
    why="no resource of $name here (anfs source create the source it is in)"
  fi
  if [[ -n "$why" ]]; then
    $force || anfs_fail_next 65 "pmm image import -f $(tilde "$file")" "$why; refused (-f imports it, stale: a machine's up builds it here)"
    anfs_warn "$why; imported stale"
    stale=true
  fi
  mdir=$(meta_dir "$bname" "$arch")
  [[ "$want_name" == "" || "$want_name" == "$(yq -r .image "$man")" ]] || anfs_info "Imported as $name"

  if $dry; then
    anfs_info "Would verify $(tilde "$file") and make it $id ($arch)'s build $key in $(tilde "$mdir")$($stale && echo ", stale")"
    anfs_result image "$id" arch "$arch" key "$key" disk "$mdir/$key.qcow2" stale? "$stale" dry_run? true
    return 0
  fi

  # the same build, already the current one: nothing to do
  if [[ "$(meta_get "$bname" "$arch" .cache_key)" == "$key" && -f "$mdir/$key.qcow2" ]] && ! $stale; then
    anfs_info "$id ($arch) has the build $key already"
    ! $move || _import_drop "$man" "$file"
    anfs_result image "$id" arch "$arch" key "$key" disk "$mdir/$key.qcow2" stale? false imported? false
    return 0
  fi
  [[ -f "$file" ]] || anfs_fail 66 "$(tilde "$file"): the manifest's qcow2 is not there"

  anfs_info "Verifying $(tilde "$file")"
  [[ "$(_sha256 < "$file")" == "$(yq -r .sha256 "$man")" ]] || anfs_fail 65 "$(tilde "$file"): its checksum is not the manifest's (a partial copy? push or pull again)"
  vars=$(yq -r '.efivars.file // ""' "$man")
  if [[ -n "$vars" ]]; then
    vars="$dir/$vars"
    [[ -f "$vars" ]] || anfs_fail 66 "$(tilde "$vars"): the manifest's UEFI vars are not there"
    [[ "$(_sha256 < "$vars")" == "$(yq -r .efivars.sha256 "$man")" ]] || anfs_fail 65 "$(tilde "$vars"): its checksum is not the manifest's"
  elif [[ "$arch" == arm64 ]]; then
    anfs_fail 65 "$(tilde "$man"): an arm64 build has UEFI vars, and this export has none"
  fi

  # the root image's key: this host's is kept; an ISO image has the key in its disk, so its must
  # be the export's
  root=$(yq -r .ssh_key.name "$man") cloud=$(yq -r .ssh_key.cloud "$man") priv=$(yq -r '.ssh_key.private // ""' "$man")
  keyd="$(img_key_dir "$id")"; keyd="${keyd%/*/.key}/$root/.key"
  if [[ -n "$priv" && -f "$keyd/id_ed25519" && "$(base64 < "$keyd/id_ed25519" | tr -d '\n')" != "$priv" && "$cloud" != true ]]; then
    anfs_fail 65 "this host's key for $root ($(tilde "$keyd")) is not the export's, and $root's builds have their key in them; refused"
  fi

  mkdir -p "$mdir"
  # a disk with a build's key is that build and is never written twice (machines are on it)
  if [[ -f "$mdir/$key.qcow2" ]]; then
    anfs_info "$(tilde "$mdir/$key.qcow2") is there already; recording it"
  elif $move; then
    mv "$file" "$mdir/$key.qcow2.part"
  else
    anfs_info "Copying to $(tilde "$mdir/$key.qcow2")"
    cp "$file" "$mdir/$key.qcow2.part"
  fi
  [[ ! -f "$mdir/$key.qcow2.part" ]] || mv "$mdir/$key.qcow2.part" "$mdir/$key.qcow2"
  if [[ -n "$vars" && ! -f "$mdir/$key-efivars.fd" ]]; then cp "$vars" "$mdir/$key-efivars.fd"; fi
  if [[ -n "$priv" && ! -f "$keyd/id_ed25519" ]]; then
    mkdir -p "$keyd" && chmod 700 "$keyd"
    ( umask 077; base64 --decode <<< "$priv" > "$keyd/id_ed25519" )
    yq -r '.ssh_key.public // ""' "$man" > "$keyd/id_ed25519.pub"
    anfs_info "Key for $root: $(tilde "$keyd/id_ed25519")"
  fi

  ID="$id" NAME="${bname%@*}" ARCH="$arch" KEY="$key" USER_="$(yq -r .user "$man")" BUILT="$(yq -r '.built_at // ""' "$man")" \
  TESTED="$(yq -r '.tested_key // ""' "$man")" AT="$(now_iso)" FROM="${from:-$(yq -r .id "$man")}" DEFKEY="$defkey" \
  STALE="$stale" SUM="$(yq -r .sha256 "$man")" \
    yq -n '.id = strenv(ID) | .name = strenv(NAME) | .arch = strenv(ARCH) | .backend = "qemu"
           | .cache_key = strenv(KEY) | .disk = strenv(KEY) + ".qcow2" | .user = strenv(USER_)
           | .built_at = strenv(BUILT)
           | .imported = {"at": strenv(AT), "from": strenv(FROM), "sha256": strenv(SUM),
                          "resource_key": (strenv(DEFKEY) | select(. != "" and strenv(STALE) != "true") // null)}
           | .tested_key = (strenv(TESTED) | select(. == strenv(KEY)) // null) | .exports = []' > "$mdir/.meta.tmp"
  mv "$mdir/.meta.tmp" "$(meta_file "$bname" "$arch")"
  ! $move || _import_drop "$man" "$file"
  anfs_info "Imported $id ($arch): $key$($stale && echo " (stale)")"
  anfs_result image "$id" arch "$arch" key "$key" disk "$mdir/$key.qcow2" stale? "$stale" imported? true
}

# --move: the export's files, once imported, are not kept (the inbox)
_import_drop() {
  local man="$1" file="$2" vars
  vars=$(yq -r '.efivars.file // ""' "$man")
  rm -f "$file" "$man" ${vars:+"$(dirname "$man")/$vars"}
}

# --- push and pull -------------------------------------------------------------------------------

# `pmm image push [-n] [--arch A] <image> <place>`: export the build (compressed; an export of
# it already there is used), put it there, a build there
cmd_image_push() {
  local place="$2" dry=${CLI_OPT[dry-run]:-false} arch="${CLI_OPT[arch]:-}" id t bname key
  t=$(xfer_kind "$place")
  id=$(img_canon_or_die "$1")
  arch=$(img_pick_arch "$id" "$arch")
  bname=$(img_bname "$id")
  build_disk "$bname" "$arch" >/dev/null || anfs_die_next "pmm image build $id" "$id has no $arch build"
  key=$(meta_get "$bname" "$arch" .cache_key)
  if $dry; then
    anfs_info "Would export $id ($arch) $key, compressed, to $(tilde "$ANFS_PMM_DATA_HOME/exports/")"
    anfs_info "Would copy it to $place ($t) and import it there"
    anfs_result image "$id" arch "$arch" key "$key" to "$place" transport "$t" dry_run? true
    return 0
  fi
  CLI_OPT[yes]=true
  export_build "$id" "$arch" "" true
  "xfer_${t}_put" "$place" "$EXP_MANIFEST"
  anfs_info "Pushed $id ($arch) $key to $place"
  anfs_result image "$id" arch "$arch" key "$key" to "$place" transport "$t" file "$EXP_FILE"
}

# `pmm image pull [-n] [-f] [--arch A] <image> <place>`: the place's build of the image, exported
# there, copied here and imported
cmd_image_pull() {
  local name="$1" place="$2" dry=${CLI_OPT[dry-run]:-false} arch="${CLI_OPT[arch]:-}" t dir man
  t=$(xfer_kind "$place")
  arch=$(arch_norm "${arch:-$(host_arch)}")
  dir="$(xfer_inbox)"
  if $dry; then
    anfs_info "Would export $name ($arch) on $place ($t), copy it to $(tilde "$dir") and import it"
    anfs_result image "$name" arch "$arch" from "$place" transport "$t" dry_run? true
    return 0
  fi
  mkdir -p "$dir"
  man=$("xfer_${t}_get" "$place" "$name" "$arch" "$dir") || exit $?
  CLI_OPT[move]=true CLI_OPT[from]="$place" CLI_OPT[name]="" CLI_OPT[arch]=""
  cmd_image_import "$man"
}

# --- ssh ------------------------------------------------------------------------------------------

# Run pmm on <host>: xfer_ssh_pmm <host> <arg>... (each argument quoted for the far shell)
xfer_ssh_pmm() {
  local host="$1" a line="PATH=\"$ANFS_PMM_REMOTE_PATH:\$PATH\" $ANFS_PMM_REMOTE_PMM"
  shift
  for a in "$@"; do line+=" $(shq "$a")"; done
  "$ANFS_PMM_SSH" -o BatchMode=yes "$host" "$line"
}

# rsync over $ANFS_PMM_SSH: resumable (a partial file is kept and continued), compressed on the wire
xfer_rsync() {
  local -a opts=(-t --partial --compress)
  [[ -t 1 ]] && ! anfs_json_on && opts+=(--progress)
  "$ANFS_PMM_RSYNC" "${opts[@]}" -e "$ANFS_PMM_SSH -o BatchMode=yes" "$@"
}

# The files of the export whose manifest is <man>, one per line
xfer_files() {
  local man="$1" dir v
  dir=$(dirname "$man")
  echo "$dir/$(yq -r .file "$man")"
  v=$(yq -r '.efivars.file // ""' "$man")
  [[ -z "$v" ]] || echo "$dir/$v"
  echo "$man"
}

xfer_ssh_put() {
  local host="$1" man="$2" inbox key name arch have
  name=$(yq -r .image "$man") arch=$(yq -r .arch "$man") key=$(yq -r .key "$man")
  # the build there already: nothing to copy
  have=$(xfer_ssh_pmm "$host" --json image show "$name" 2>/dev/null </dev/null |
    A="$arch" yq -p json -o yaml -r '.builds[] | select(.arch == strenv(A) and .state == "built") | .key' 2>/dev/null) || have=""
  if [[ "$have" == "$key" ]]; then
    anfs_info "$host has $name ($arch) $key already"
    return 0
  fi
  inbox=$(xfer_ssh_pmm "$host" image import --inbox </dev/null) ||
    anfs_fail 69 "$host: could not run pmm there (ssh $host; ppm install anfs/pmm there)"
  inbox=$(tail -n1 <<< "$inbox")
  [[ "$inbox" == /* ]] || anfs_fail 69 "$host: pmm there did not say where its inbox is"
  anfs_info "Copying to $host:$inbox"
  local -a files=()
  mapfile -t files < <(xfer_files "$man")
  xfer_rsync "${files[@]}" "$host:$inbox/" >&2 || anfs_fail 69 "the copy to $host failed; push again to continue it"
  anfs_info "Importing on $host"
  xfer_ssh_pmm "$host" image import --move --from "$(hostname -s 2>/dev/null || hostname)" "$inbox/$(basename "$man")" </dev/null >&2 ||
    anfs_fail 65 "the import on $host failed (see above)"
}

xfer_ssh_get() {
  local host="$1" name="$2" arch="$3" dir="$4" out rman rdir v
  anfs_info "Exporting $name ($arch) on $host" >&2
  out=$(xfer_ssh_pmm "$host" --json image export -c -y --arch "$arch" "$name" </dev/null) ||
    anfs_fail 69 "$host: pmm image export $name failed there"
  rman=$(grep '"result"' <<< "$out" | tail -n1 | yq -p json -o yaml -r '.result.manifest // ""' 2>/dev/null) || rman=""
  [[ "$rman" == /* ]] || anfs_fail 69 "$host: pmm image export did not say where its manifest is"
  rdir=$(dirname "$rman")
  xfer_rsync "$host:$rman" "$dir/" >&2 || anfs_fail 69 "could not copy the manifest from $host"
  local man="$dir/$(basename "$rman")"
  # this host has that build already: the manifest is enough for import to say so
  if _have_build "$name" "$arch" "$(yq -r .key "$man")"; then echo "$man"; return 0; fi
  local -a files=("$host:$rdir/$(yq -r .file "$man")")
  v=$(yq -r '.efivars.file // ""' "$man")
  [[ -z "$v" ]] || files+=("$host:$rdir/$v")
  anfs_info "Copying from $host to $(tilde "$dir")" >&2
  xfer_rsync "${files[@]}" "$dir/" >&2 || anfs_fail 69 "the copy from $host failed; pull again to continue it"
  echo "$man"
}

# True when this host's current <arch> build of <name> is <key>, its disk there
_have_build() {
  local id bname
  id=$(canon "$1" 2>/dev/null) || return 1
  bname=$(img_bname "$id")
  [[ "$(meta_get "$bname" "$2" .cache_key)" == "$3" && -f "$(meta_dir "$bname" "$2")/$3.qcow2" ]]
}

# --- later transports (documented above; not yet) ---------------------------------------------------

xfer_s3_put()  { anfs_fail 69 "s3:// (Cloudflare R2, any S3 API) is not a transport yet; push to an ssh host"; }
xfer_s3_get()  { anfs_fail 69 "s3:// (Cloudflare R2, any S3 API) is not a transport yet; pull from an ssh host"; }
xfer_oci_put() { anfs_fail 69 "oci:// (a registry: oras) is not a transport yet; push to an ssh host"; }
xfer_oci_get() { anfs_fail 69 "oci:// (a registry: oras) is not a transport yet; pull from an ssh host"; }
