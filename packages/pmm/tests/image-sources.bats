#!/usr/bin/env bats
# image-sources.sh / image.sh: finding images across sources, and the from: chain
load helper

setup() { setup_images; }

@test "list and path: local shadows a source; source/name picks one" {
  add_source acme
  image "$T/srcs/acme/images/web" "$(deb_yml)"
  image "$T/srcs/acme/images/db" "$(deb_yml)"
  image "$_PMM_IMAGES_DIR/web" "$(deb_yml)"
  load_images
  [ "$(canon web)" = local/web ]
  [ "$(canon acme/web)" = acme/web ]
  [ "$(canon db)" = acme/db ]
  run cli_run "image list"
  [[ "$output" == *"local/web"$'\t'"unbuilt"$'\t'"-"* ]]
  [[ "$output" == *"acme/web"$'\t'"shadowed"$'\t'"-"* ]]
  _ANFS_TABLE=aligned run cli_run "image list"
  # KEY, DISK, BACKEND, USER, SSHKEY, TESTED are --columns/--json only (units/cli/06's L1)
  [[ "${lines[0]}" =~ ^IMAGE\ +STATUS\ +ARCH\ +BUILT\ +HELD$ ]]
  run cli_run "image list" --columns=image,key
  [[ "$output" == *"local/web"$'\t'"-"* ]]
  ANFS_JSON=true run cli_run "image list"
  run yq -p json -r '.[] | select(.status == "shadowed") | .image' <<< "$output"
  [ "$output" = "acme/web" ]
  run cli_run "image path" acme/db
  [ "$output" = "$HOME/.local/share/anfs/sources/acme/anfs/images/db" ]
  # none: the images' directory, where pmm image cd goes with none (anfs-glxb9)
  run cli_run "image path"
  [ "$status" -eq 0 ]
  [ "$output" = "$_PMM_IMAGES_DIR" ]
  run cli_run "image path" --disk
  [ "$status" -eq 64 ]
  run cli_run "image list" --names
  [ "$status" -eq 64 ]
  [[ "$output" == *"pmm: unknown option '--names'"* ]]
  [[ "$output" == *"pmm: usage: pmm image list"* ]]
}

@test "machines/images/ (before 0.15): read for one release when a source has no images/, with a warning once; images/ wins beside it" {
  add_source old
  add_source both
  rmdir "$T/srcs/old/images"
  image "$T/srcs/old/machines/images/legacy" "$(deb_yml)"
  image "$T/srcs/both/images/new" "$(deb_yml)"
  image "$T/srcs/both/machines/images/stale" "$(deb_yml)"
  run load_images
  [[ "$output" == *"old/anfs: machines/images/ is deprecated, read for one release: move it to images/"*"git mv machines/images images"* ]]
  [[ "$output" == *"both/anfs: machines/images/ is not read beside images/"* ]]
  load_images 2>/dev/null
  [ "$(canon legacy)" = old/legacy ]
  [ "$(img_dir old/legacy)" = "$HOME/.local/share/anfs/sources/old/anfs/machines/images/legacy" ]
  [ "$(canon new)" = both/new ]
  not canon stale
  # once per source and process
  run load_images
  [ -z "$output" ]
  # the machines' catalog never reads it as a machine
  load_machines
  not canon legacy
}

@test "from: resolves in the same or a lower-priority source, never a higher one" {
  add_source hi
  add_source lo
  image "$T/srcs/lo/images/base" "$(deb_yml)"
  image "$T/srcs/lo/images/app" "from: top"
  image "$T/srcs/hi/images/top" "$(deb_yml)"
  image "$T/srcs/hi/images/svc" "from: base"
  load_images
  [ "$(img_chain hi/svc | paste -sd' ' -)" = "hi/svc lo/base" ]
  run img_chain lo/app
  [ "$status" -ne 0 ]
  [[ "$output" == *"from: top not found in its source or below"* ]]
}

@test "from: naming its own name is the next layer down; cycles are refused" {
  add_source hi
  add_source lo
  image "$T/srcs/lo/images/base" "$(deb_yml)"
  image "$T/srcs/hi/images/base" "from: base"
  image "$T/srcs/hi/images/a" "from: b"
  image "$T/srcs/hi/images/b" "from: a"
  load_images
  [ "$(img_root hi/base)" = lo/base ]
  [ "$(img_distro hi/base)" = debian ]
  run img_chain hi/a
  [ "$status" -ne 0 ]
  [[ "$output" == *"cycle"* ]]
}

@test "steps: every file in an image's own provision/, in name order; a child does not rerun its parent's" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  mkdir -p "$_PMM_IMAGES_DIR/d/provision"
  echo 'echo app' > "$_PMM_IMAGES_DIR/d/provision/50-app.sh"
  echo 'echo base' > "$_PMM_IMAGES_DIR/d/provision/10-base.sh"
  echo 'sources: pushed' > "$_PMM_IMAGES_DIR/d/provision/30-kit.anfs"
  # a directory is not a step, nor is what is in it
  mkdir -p "$_PMM_IMAGES_DIR/d/provision/tree"; echo 'echo no' > "$_PMM_IMAGES_DIR/d/provision/tree/00-no.sh"
  image "$_PMM_IMAGES_DIR/c" "from: d"
  mkdir -p "$_PMM_IMAGES_DIR/c/provision"
  echo 'echo c' > "$_PMM_IMAGES_DIR/c/provision/01-c.sh"
  image "$_PMM_IMAGES_DIR/e" "$(deb_yml)"
  load_images
  [ "$(img_steps local/d | paste -sd' ' -)" = "$_PMM_IMAGES_DIR/d/provision/10-base.sh $_PMM_IMAGES_DIR/d/provision/30-kit.anfs $_PMM_IMAGES_DIR/d/provision/50-app.sh" ]
  [ "$(img_steps local/c)" = "$_PMM_IMAGES_DIR/c/provision/01-c.sh" ]
  [ -z "$(img_steps local/e)" ]
}

@test "test.sh: the image's own, else the nearest up its chain; with none, image test says so and succeeds" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  image "$_PMM_IMAGES_DIR/c" "from: d"
  image "$_PMM_IMAGES_DIR/g" "from: c"
  load_images
  [ -z "$(img_test_script local/g)" ]
  wait_ssh() { return 0; }
  run cmd_image_build g
  echo "$output"
  [ "$status" -eq 0 ]
  run cli_run "image test" g
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/g has no test.sh; nothing to test"* ]]
  echo 'true' > "$_PMM_IMAGES_DIR/d/test.sh"
  [ "$(img_test_script local/g)" = "$_PMM_IMAGES_DIR/d/test.sh" ]
  echo 'true' > "$_PMM_IMAGES_DIR/c/test.sh"
  [ "$(img_test_script local/g)" = "$_PMM_IMAGES_DIR/c/test.sh" ]
  [ "$(img_test_script local/d)" = "$_PMM_IMAGES_DIR/d/test.sh" ]
}

@test "show: the answer file, vars, each ISO, each step and the test with paths; a child lists both images' steps" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml 'vars: {TIMEZONE: UTC, TASKSEL: "standard, ssh-server"}')"
  mkdir -p "$_PMM_IMAGES_DIR/d/provision" "$ANFS_CACHE_ISOS_HOME"
  echo 'echo base' > "$_PMM_IMAGES_DIR/d/provision/10-base.sh"
  echo 'true' > "$_PMM_IMAGES_DIR/d/test.sh"
  : > "$ANFS_CACHE_ISOS_HOME/a.iso"
  image "$_PMM_IMAGES_DIR/c" "from: d"
  mkdir -p "$_PMM_IMAGES_DIR/c/provision"
  echo 'echo c' > "$_PMM_IMAGES_DIR/c/provision/20-c.sh"
  echo 'sources: host' > "$_PMM_IMAGES_DIR/c/provision/30-kit.anfs"
  echo 'x' > "$_PMM_IMAGES_DIR/c/provision/40-site.yml"
  load_images
  run cli_run "image show" d
  echo "$output"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: local/d" ]
  [[ "$output" == *$'\nAnswer: ~/.config/anfs/tools/pmm/images/d/preseed.cfg\n'* ]]
  [[ "$output" == *$'\nVars:\n  - TIMEZONE=UTC\n  - TASKSEL=standard, ssh-server\n'* ]]
  [[ "$output" == *$'\nISOs:\n  - arm64: t-arm64  (~/.cache/anfs/isos/a.iso, present)\n  - amd64: t-amd64  (~/.cache/anfs/isos/b.iso, missing)\n'* ]]
  [[ "$output" == *$'\nProvision:\n  - 10-base.sh       ~/.config/anfs/tools/pmm/images/d/provision/10-base.sh\n  - finalize         (pmm) '*"/defaults/finalize.sh"* ]]
  [[ "$output" == *$'\nTest: ~/.config/anfs/tools/pmm/images/d/test.sh\n'* ]]
  [[ "$output" == *$'\nLogs: ~/.local/state/anfs/tools/pmm/logs/d-arm64/\n'* ]]
  # the child: its root's answer file and test, its parent's steps, then its own, finalize; a
  # step nothing provides is said
  run cli_run "image show" c
  echo "$output"
  [[ "$output" == *$'\nFrom:\n  - local/d\n'* ]]
  [[ "$output" == *$'\nAnswer: ~/.config/anfs/tools/pmm/images/d/preseed.cfg\n'* ]]
  # the paths line up after the longest label
  [[ "$output" == *"10-base.sh       ~/.config/anfs/tools/pmm/images/d/provision/10-base.sh"*"20-c.sh          ~/.config/anfs/tools/pmm/images/c/provision/20-c.sh"*"30-kit.anfs      ~/.config/anfs/tools/pmm/images/c/provision/30-kit.anfs"$'\n'*"40-site.yml      ~/.config/anfs/tools/pmm/images/c/provision/40-site.yml  (nothing provides .yml steps)"*"finalize         (pmm)"* ]]
  [[ "$output" == *$'\nTest: ~/.config/anfs/tools/pmm/images/d/test.sh\n'* ]]
  # --json: the same, as one object
  ANFS_JSON=true run cli_run "image show" c
  echo "$output"
  j="$output"
  q() { yq -p json -r "$1" <<< "$j"; }
  [ "$(q .id)" = local/c ]
  [ "$(q '.from | join(",")')" = local/d ]
  [ "$(q .answer)" = "$_PMM_IMAGES_DIR/d/preseed.cfg" ]
  [ "$(q .vars.TASKSEL)" = "standard, ssh-server" ]
  [ "$(q '.iso.arm64 | .id + " " + .state')" = "t-arm64 present" ]
  [ "$(q '[.provision[] | .step + ":" + .provisioner] | join("|")')" = "10-base.sh:sh|20-c.sh:sh|30-kit.anfs:anfs|40-site.yml:yml|finalize:sh" ]
  [ "$(q '.provision[0] | .image + " " + .file')" = "local/d $_PMM_IMAGES_DIR/d/provision/10-base.sh" ]
  [ "$(q '.provision[4].image')" = null ]
  [ "$(q .test)" = "$_PMM_IMAGES_DIR/d/test.sh" ]
  [ "$(q '.builds | length')" = 0 ]
  # an image with no test says so; a tart image has a base and no answer file
  image "$_PMM_IMAGES_DIR/m" "backend: tart
distro: macos
base: ghcr.io/x/macos:latest"
  load_images
  run cli_run "image show" m
  [[ "$output" == *$'\nBase: ghcr.io/x/macos:latest\n'* ]]
  [[ "$output" != *"Answer"* ]]
  [[ "$output" != *"finalize"* ]]     # a tart build ends with a reboot, not pmm's finalize step
  [[ "$output" == *$'\nTest: (none: image test has nothing to run)\n'* ]]
}

@test "show: a vars: value with lines of its own is one variable, shown on one line" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  printf 'vars:\n  RECIPE: |\n    one\n    X=two\n  BS: a\\nb\n' >> "$_PMM_IMAGES_DIR/d/image.yml"
  load_images
  run cli_run "image show" d
  echo "$output"
  [[ "$output" == *$'\nVars:\n  - RECIPE=one\\nX=two\n  - BS=a\\nb'* ]]
  [[ "$output" != *"  X=two"* ]]
  ANFS_JSON=true run cli_run "image show" d
  [ "$(yq -p json -r '.vars | keys | join(",")' <<< "$output")" = "RECIPE,BS" ]
  [ "$(yq -p json -r .vars.RECIPE <<< "$output")" = "one"$'\n'"X=two" ]
  [ "$(yq -p json -r .vars.BS <<< "$output")" = 'a\nb' ]
}

@test "new --from: a child with an empty provision/ and a README, in the local source; it validates" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  load_images
  run cli_run "image new" web --from d
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Created local/web: ~/.config/anfs/tools/pmm/images/web"* ]]
  [ "$(yq -r .from "$_PMM_IMAGES_DIR/web/image.yml")" = d ]
  [ -d "$_PMM_IMAGES_DIR/web/provision" ] && [ -z "$(ls "$_PMM_IMAGES_DIR/web/provision")" ]
  [ -f "$_PMM_IMAGES_DIR/web/README.md" ]
  [ ! -e "$_PMM_IMAGES_DIR/web/preseed.cfg" ]
  run pmm_validate image web
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/web"$'\timage\tok\t'* ]]
  [ "$(img_chain local/web | paste -sd' ' -)" = "local/web local/d" ]
  # an existing name is refused, whatever is asked for
  run cli_run "image new" web --from d
  [ "$status" -eq 73 ]
  [[ "$output" == *"exists"* ]]
  run cli_run "image new" d --copy d
  [ "$status" -eq 73 ]
  # what it is built on has to be there
  run cli_run "image new" x --from nosuch
  [ "$status" -eq 1 ]
  [ ! -e "$_PMM_IMAGES_DIR/x" ]
  # --json: JSON Lines and nothing else, its result last
  ANFS_JSON=true run cli_run "image new" web2 --from d
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r 'select(has("result")) | .result.id + " " + .result.dir' <<< "$output")" = "local/web2 $_PMM_IMAGES_DIR/web2" ]
}

@test "new --from: with its source it is that image; a plain name that is another image from there is said" {
  add_source user
  add_source core
  image "$T/srcs/user/images/deb" "from: deb"
  image "$T/srcs/core/images/deb" "$(deb_yml)"
  load_images
  # the name is user/deb; core/deb was asked for
  run cli_run "image new" web --from core/deb
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq -r .from "$_PMM_IMAGES_DIR/web/image.yml")" = core/deb ]
  [ "$(img_chain local/web | paste -sd' ' -)" = "local/web core/deb" ]
  [[ "$output" != *"is built on"* ]]
  run cli_run "image new" web3 --from deb
  [ "$(img_chain local/web3 | paste -sd' ' -)" = "local/web3 user/deb core/deb" ]
  [[ "$output" != *"is built on"* ]]
  # from core, deb is core/deb: the image it will be built on is not the one the name is here
  run cli_run "image new" low --from deb --source core
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"core/low is built on core/deb, not user/deb"* ]]
  # a higher source's image cannot be built on: written as asked, and it does not validate
  run cli_run "image new" low2 --from user/deb --source core
  [ "$status" -eq 0 ]
  [ "$(yq -r .from "$T/srcs/core/images/low2/image.yml")" = user/deb ]
  [[ "$output" == *"core/low2 does not validate yet"* ]]
}

@test "new --copy: a root, the whole directory under the new name; --source puts it in a source" {
  add_source acme
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml 'vars: {TIMEZONE: UTC}')"
  mkdir -p "$_PMM_IMAGES_DIR/d/provision" "$_PMM_IMAGES_DIR/d/files"
  echo 'echo base' > "$_PMM_IMAGES_DIR/d/provision/10-base.sh"
  echo 'true' > "$_PMM_IMAGES_DIR/d/test.sh"; echo f > "$_PMM_IMAGES_DIR/d/files/f"
  load_images
  run cli_run "image new" d2 --copy d --source acme
  echo "$output"
  [ "$status" -eq 0 ]
  n="$T/srcs/acme/images/d2"
  [ ! -e "$_PMM_IMAGES_DIR/d2" ]
  diff -r "$_PMM_IMAGES_DIR/d" "$n"
  [ "$(canon d2)" = acme/d2 ]
  [ -z "$(img_get acme/d2 .from)" ]
  [[ "$output" == *"Its README.md and description: are local/d's"* ]]
  run pmm_validate image d2
  [ "$status" -eq 0 ]
  # the override of a shipped image: its own name, from a higher source
  run cli_run "image new" d2 --from d2
  [ "$status" -eq 0 ]
  [ "$(canon d2)" = local/d2 ]
  [ "$(img_chain local/d2 | paste -sd' ' -)" = "local/d2 acme/d2" ]
  run cli_run "image new" y --from d --source nosuch
  [ "$status" -eq 1 ]
  [[ "$output" == *"no source 'nosuch'"* ]]
}

@test "new --source --commit: the image committed in its source, and only it; local is never committed" {
  add_source acme
  export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name Test && git config --global user.email t@example.com
  git -C "$T/srcs/acme" init -q -b main
  echo x > "$T/srcs/acme/README" && git -C "$T/srcs/acme" add README && git -C "$T/srcs/acme" commit -q -m seed
  echo y > "$T/srcs/acme/other"
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  load_images
  run cli_run "image new" web --from d --source acme --commit
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"committed $(git -C "$T/srcs/acme" rev-parse --short HEAD) in "* ]]
  [ "$(git -C "$T/srcs/acme" log -1 --format=%s)" = "pmm image create web" ]
  [ "$(git -C "$T/srcs/acme" show --name-only --format= HEAD | sort | tr '\n' ' ')" = \
    "images/web/README.md images/web/image.yml images/web/provision/.gitkeep " ]
  [ "$(git -C "$T/srcs/acme" status --porcelain)" = "?? other" ]
  # without it: where to commit it; local: nothing to commit, nothing said
  run cli_run "image new" web2 --from d --source acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in "*"(--commit does it)"* ]]
  run cli_run "image new" web3 --from d --commit
  [ "$status" -eq 0 ]
  [[ "$output" != *"commit"* ]]
  [ "$(git -C "$T/srcs/acme" rev-list --count HEAD)" -eq 2 ]
}

@test "new: neither --from nor --copy and no terminal is a usage error; so are both, and a bad name" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  load_images
  run cli_run "image new" web </dev/null
  echo "$output"
  [ "$status" -eq 64 ]
  [[ "$output" == *"--from <image> (a child) or --copy <image> (a root) is required"* ]]
  [[ "$output" == *"pmm: usage: pmm image create"* ]]
  run cli_run "image new" web --from d --copy d
  [ "$status" -eq 64 ]
  run cli_run "image new" a/b --from d
  [ "$status" -eq 64 ]
  [ ! -e "$_PMM_IMAGES_DIR/web" ]
}

@test "install source/: its images first; validate-only with ANFS_PMM_INSTALL=validate, built otherwise" {
  add_source acme
  image "$T/srcs/acme/images/web" "$(deb_yml)"
  image "$T/srcs/acme/images/bad" "distro: plan9"
  machine "$T/srcs/acme/machines/m1" "image: web"
  load_machines     # install is a machine command: it loads the images' catalog itself
  ANFS_PMM_INSTALL=validate run cli_run install acme/
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/web"$'\timage\tok\t'* ]]
  [[ "$output" == *"distro 'plan9' has no installer"* ]]
  [[ "$output" != *"acme/m1"* ]]     # the images did not validate: it stops there
  rm -rf "$T/srcs/acme/images/bad"
  cmd_image_build() { echo "build $*"; }
  ANFS_PMM_INSTALL=validate run cli_run install acme/
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/web"$'\timage\tok\t'*"acme/m1"$'\tmachine\tok\t'* ]]
  ANFS_PMM_INSTALL=bogus run cli_run install acme/
  [ "$status" -ne 0 ]
  # a whole source: asked about, so no terminal and no -y is 77 and nothing is built
  ANFS_PMM_INSTALL=create run cli_run install acme/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" != *"build acme/web"* ]]
  ANFS_PMM_INSTALL=create run cli_run install -y acme/
  [[ "$output" == "build acme/web"* ]]
}

@test "completion: the image group's sub-commands, and images by file name" {
  add_source acme
  image "$T/srcs/acme/images/web" "$(deb_yml)"
  image "$_PMM_IMAGES_DIR/mine" "$(deb_yml)"
  run "$PMM" __complete image ""
  [[ "$output" == *"new"$'\t'*"build"$'\t'*"test"$'\t'*"export"$'\t'*"prune"$'\t'* ]]
  run "$PMM" __complete image create web --from ""
  [ "$(sort <<< "$output" | paste -sd' ' -)" = "acme/web mine web" ]
  run "$PMM" __complete image create web --source ""
  [ "$output" = acme ]
  run "$PMM" __complete image build ""
  [ "$(sort <<< "$output" | paste -sd' ' -)" = "acme/web mine web" ]
  # what `pmm run` takes
  run "$PMM" __complete run ""
  [ "$(sort <<< "$output" | paste -sd' ' -)" = "acme/web mine web" ]
}

# bats test_tags=timing
@test "completion: image names in under 100 ms" {
  [[ -n "${EPOCHREALTIME:-}" ]] || skip "no microsecond clock in this bash"
  add_source acme
  image "$T/srcs/acme/images/web" "$(deb_yml)"
  image "$_PMM_IMAGES_DIR/mine" "$(deb_yml)"
  local start end best=999999 i
  # The best of three, as registry.bats measures the library: the first run pays for a cold file cache
  for i in 1 2 3; do
    start="${EPOCHREALTIME/[.,]/}"
    "$PMM" __complete image build "" >/dev/null
    end="${EPOCHREALTIME/[.,]/}"
    (( end - start >= best )) || best=$(( end - start ))
  done
  echo "best of three: $(( best / 1000 )) ms"
  (( best / 1000 < 100 ))
}
