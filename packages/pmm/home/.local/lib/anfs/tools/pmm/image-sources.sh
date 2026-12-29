#!/usr/bin/env bash
# pmm library: image resources across the sources; the image path and new commands, and what
# `pmm install` does with a source's images. Sourced by ~/.local/bin/pmm; defines functions only.

# An image is its id, `source/name`. The name alone is its identity on disk: the build
# directories and the ssh key.

# Finding resources is anfs's one lookup library (lib/anfs/resolve.sh). An image is a directory
# with an image.yml, in a source's images/ (machines/images/ before 0.15: still read for one
# release when the source has no images/, with a warning) or in $_PMM_IMAGES_DIR, which comes first.
#
# There is one catalog per process, and machines are the other kind (sources.sh): canon,
# all_ids and effective_ids answer for whichever was loaded last. The `image` commands run with
# this one loaded. What a machine needs to know about its image is asked in a subshell that
# loads it (image_def_dir, image_build and image_ensure_built in settings.sh), so the machines'
# catalog is still there afterwards.
load_images()   { anfs_catalog images image.yml "$PMM_LOCAL_SOURCE" "$_PMM_IMAGES_DIR" machines/images; }
source_dir()    { anfs_source_kdir "$1"; }
source_index()  { anfs_source_index "$1"; }
img_name()      { echo "${1#*/}"; }
img_src()       { echo "${1%%/*}"; }
img_dir()       { anfs_dir "$1"; }

# canon (a plain name resolves to the highest-priority source defining it, searching from
# priority index <min>: from: passes its own source's index, so a parent is in the same or a
# lower-priority source), or die naming the spec
img_canon_or_die() {
  canon "$1" || anfs_die_next "pmm image list" "image '$1' not found"
}

cmd_image_path() {
  local disk=${CLI_OPT[disk]:-false} arch="" id
  [[ -z "${CLI_OPT[arch]:-}" ]] || arch=$(arch_norm "${CLI_OPT[arch]}")
  # none: the local images' directory, where pmm image cd goes with none
  if [[ $# -eq 0 ]]; then
    ! $disk || cli_usage_err "--disk names an image's build: which image?"
    printf '%s\n' "$_PMM_IMAGES_DIR"
    return 0
  fi
  id=$(img_canon_or_die "$1")
  if $disk; then
    arch="${arch:-$(host_arch)}"
    local d
    d=$(build_disk "$(img_bname "$id")" "$arch") || anfs_die_next "pmm image build $id" "$id has no $arch build"
    echo "$d"
  else
    img_dir "$id"
  fi
}

# `pmm image create <name> [--from <image>] [--copy <image>] [--source <source>]`: a new resource,
# in $_PMM_IMAGES_DIR unless --source names a source (its id, anfs source list: <org> or
# <org>/<name>; the image is then <org>/<name>). --from: a child of that image (image.yml, an
# empty provision/, a README). --copy: that image's whole directory under the new name, which is
# how a root image is started (the answer file, the steps and the test are the image's own). It
# only creates, so it never asks about what is there: an existing directory is refused (73). In a
# source, --commit commits it there (lib/anfs/commit.sh).
cmd_image_create() {
  local name="$1" from="${CLI_OPT[from]:-}" copy="${CLI_OPT[copy]:-}" src="${CLI_OPT[source]:-}"
  local dest base id how parent org=""
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || cli_usage_err "'$name' is not an image name (letters, digits, . _ -)"
  [[ -z "$from" || -z "$copy" ]] || cli_usage_err "--from or --copy, not both"
  if [[ -z "$from$copy" ]]; then
    [[ -t 0 ]] || cli_usage_err "--from <image> (a child) or --copy <image> (a root) is required"
    read -r -p "Build on an image (from) or copy one (copy)? " how
    case "$how" in
      f|from) read -r -p "From which image? " from ;;
      c|copy) read -r -p "Copy which image? " copy ;;
    esac
    [[ -n "$from$copy" ]] || cli_usage_err "--from <image> (a child) or --copy <image> (a root) is required"
  fi
  if [[ -z "$src" || "$src" == "$PMM_LOCAL_SOURCE" ]]; then
    src="$PMM_LOCAL_SOURCE" dest="$_PMM_IMAGES_DIR/$name"
  else
    # a source id (anfs source list: <org>/<label>; <org> alone its default source, <org>/anfs);
    # the image's id is its organisation's
    gitsrc_collect
    [[ "$(gitsrc_index "$src")" != 9999 ]] || anfs_die_next "anfs source list" "no source '$src'"
    dest="$(gitsrc_dir "$src")/images/$name"
    org="${src%%/*}"
  fi
  [[ ! -e "$dest" ]] || anfs_fail 73 "$(tilde "$dest") exists"
  base=$(canon "${from:-$copy}") || anfs_die_next "pmm image list" "image '${from:-$copy}' not found"

  if [[ -n "$copy" ]]; then
    mkdir -p "$(dirname "$dest")"
    cp -R "$(img_dir "$base")" "$dest"
  else
    mkdir -p "$dest/provision"
    : > "$dest/provision/.gitkeep"
    # from: as it was asked for: with its source, it is that image and no other of the name
    [[ "$from" == */* ]] || from=$(img_name "$base")
    printf '%s\n' "# $name: built on $(img_name "$base")" "description: $name" "from: $from" > "$dest/image.yml"
    cat > "$dest/README.md" <<EOF
# $name

Built on \`$(img_name "$base")\`: its build is this one's starting disk, so its user, its ssh key and
everything its own steps installed are already there.

- \`provision/*\` are the steps, run in name order (none yet). A \`.sh\` step is a script run
  as root in the guest; another extension is another provisioner's
- \`files/\` is copied to the guest for them (\`\$ANFS_PMM_IMAGE_FILES\`)
- \`test.sh\` is what \`pmm image test $name\` runs; without one it is $(img_name "$base")'s

\`pmm image show $name\` lists what a build reads; \`pmm image build --test $name\` builds it.
EOF
  fi
  # into a source: what --commit commits there (the local images are no source)
  [[ -z "$org" ]] || anfs_wrote "$dest"
  id="${org:-$src}/$name"
  load_images
  anfs_json_on || echo "Created $id: $(tilde "$dest")"
  [[ -z "$copy" ]] || anfs_json_on || echo "Its README.md and description: are $base's, to be rewritten"
  # a plain from: is the name as $src sees it, which may not be the image the name is here
  if [[ -n "$from" ]] && parent=$(img_parent "$id") && [[ "$parent" != \?* && "$parent" != "$base" ]]; then
    warn "$id is built on $parent, not $base: from: $from resolves in ${org:-$src} or a lower-priority organisation"
  fi
  validate_image_quiet "$id" || warn "$id does not validate yet (pmm image validate $id)"
  anfs_result id "$id" dir "$dest"
}

# The images half of `pmm install <source>/`: build every image the source defines (with
# ANFS_PMM_INSTALL=validate, only validate them). True when the source has none. Run with the image
# catalog loaded.
images_install() {
  local src="$1" id
  local -a images=()
  source_dir "$src" >/dev/null || return 0
  for id in $(all_ids); do
    [[ "$(img_src "$id")" == "$src" ]] && images+=("$id")
  done
  [[ ${#images[@]} -gt 0 ]] || return 0
  case "$ANFS_PMM_INSTALL" in
    validate) cli_run "image validate" "${images[@]}" ;;
    *) cli_run "image build" "${images[@]}" ;;
  esac
}
