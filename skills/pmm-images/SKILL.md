---
name: pmm-images
description: "Create or edit pmm VM image and machine resources — the image.yml, cloud image or answer file (preseed.cfg / kickstart.ks), provision steps, files/, test.sh and README in an anfs source (a repo's images/<name>/, or ~/.config/anfs/tools/pmm/images/<name>/), a machine's machine.yml (machines/<name>/: image, size, volumes, ports, media, provision, user_data) or a pmm.yml's machines, and the ISOs they use (iso's catalog, isos/isos.yml, and its store). Use when the user wants a new VM image or machine, to add software or configuration to one (a provision step), to change a shipped image such as debian-13 without forking it (from: its own name), to point an image at an ISO or a distro's cloud image, to add an ISO to the catalog or pull one, to write a machine's user_data, to write a provisioner (what runs a kind of step, e.g. ansible), or to make `pmm image validate` or `pmm validate` pass."
---

# pmm image resources

pmm builds VM images and runs machines from them, the way instances run from an AMI: an image is
built once, any number of machines run from the build. An **image resource** is one directory,
and it holds everything a build reads. Nothing is hidden in pmm except the last step (finalize).

```
images/<name>/
  image.yml                    what it is
  preseed.cfg | kickstart.ks | answer.toml   an ISO root image's answer file (Debian | Fedora | Proxmox): required
  provision/*                  the steps, run in name order, each by its extension's provisioner
  files/                       copied to the guest for the steps
  test.sh                      what `pmm image test` runs
  README.md                    what the image is for and what a machine gets
```

`pmm image show <image>` prints exactly what a build will read: the answer file, the variables,
the ISO for each arch and whether it is downloaded, every step with its path, the test, the log
directory. Read it before changing an image and again after.

## Where resources live

pmm reads resources from **sources**, in priority order. A plain name is the first source that
has it; `<org>/<name>` picks one (`pmm image list` shows the shadowed ones):

1. `local`: `~/.config/anfs/tools/pmm/images/<name>/` (`$_PMM_IMAGES_DIR`), not in git
2. every anfs source with an `images/` directory (a kind of its own; `machines/images/` before
   pmm 0.15 is still read for one release, with a warning: `git mv machines/images images`), in anfs's priority order (`anfs source list`: this machine's `~/.config/anfs/machine.yml`, the
   organisations' declarations, then the tool's own list; `anfs/kernel` ships `debian-13` and `fedora-44`, and their ISO installs `-netinst`; `anfs/extensions` ships images by capability, `rails-dev` for one, for the machines an organization's source defines (lgat's `lgat/solana-dev` is in its own source); the anfs/anfs source adds `anfs-dev` and
   `anfs-test-macos`). A source with `resolve: explicit` is passed over by a plain
   name: only `<org>/<name>` reaches its images (`lgat/solana-dev`)

A source is a clone under `~/.local/share/anfs/sources/<org>/<label>/`. pmm reads resources straight
from it: `pmm image cd <image>` lands in the repo, and edits are committed there (pmm never
commits). Scratch or machine-only: the local source.

Before writing one, read a shipped image as a model: `pmm image cd debian-13`.

## Kinds of image

**A child (`from:`)** is a qcow2 overlay on another image's build. It has no ISO and no answer
file: it inherits the parent's user, ssh key, architectures and `test.sh`, and runs only its own
steps on top. This is almost always what is wanted.

    pmm image create web --from debian-13          # image.yml, an empty provision/, a README

**A root from a cloud image** (`cloud_image:`) starts from the distro's own cloud qcow2
(cloud-init built in, no installer): a copy of it is booted with a NoCloud seed that gives pmm's
login, then the steps run. core's `debian-13` and `fedora-44` are these, and they are what
machines run from (units/machines/09). The image keeps no ssh key: every boot pmm makes of it, a
child's build, `image test`, a machine, gets the key from a seed, so the image is generic (an
export, a push). A child of one is one too.

**A root from an ISO** installs unattended with its own answer file: core's `debian-13-netinst`
and `fedora-44-netinst`, for images that leave pmm (an export to hardware, a ventoy stick, cim).
Its key is in the image, and its machines get no seed (`user_data:` is refused on them). Start
one by copying an image of the same distro and changing the copy:

    pmm image create my-debian --copy debian-13-netinst    # the whole directory under a new name

`image new` writes to the local source; `--source <org>/<label>` writes into a source's clone instead.
There, `--commit` commits the new image's directory (and nothing else).
It refuses a directory that exists (exit 73).

**A Proxmox VE root** (`distro: proxmox`, amd64 only; stack's `proxmox` is one) installs from
Proxmox's ISO with an `answer.toml` (its automated installation). pmm embeds it, with pmm's own
first-boot script (the user, its key, sudo, qemu-guest-agent, vmbr0 to dhcp, the no-subscription
repositories), in a derived ISO (`proxmox-auto-install-assistant prepare-iso`, natively or in a
podman/docker container) and boots that as a CD. Keep in the copy's `answer.toml`:
`[first-boot] source = "from-iso"` (validate requires it), `reboot-mode = "power-off"`,
`root-ssh-keys = ["${SSH_PUBKEY}"]`, and `[network] source = "from-dhcp"`. Builds need an amd64
host with KVM; on a Mac only `validate` and `show` are of use.

`from:` resolves like a dependency: to the same or a **lower**-priority source. An image in
`user` may build on `anfs/debian-13`; `core` cannot build on yours.

## image.yml

```yaml
description: One line on what it is       # not part of the build key
from: debian-13                           # a child. A root has the next four instead:

distro: debian                            # debian | fedora | proxmox (qemu); macos (tart)
arch: [arm64, amd64]
cloud_image:                              # a cloud image root: releases in the catalog, per arch
  arm64: debian-13-generic@20261209-2687
  amd64: debian-13-generic@20261209-2687
iso:                                      # or an ISO root (not both): releases in the catalog
  arm64: debian-netinst@13.7.0
  amd64: debian-netinst@13.7.0
vars:                                     # an ISO root's: every ${VAR} the answer file uses
  HOSTNAME: debian
  TIMEZONE: UTC

build: {cpus: 2, memory: 2048, disk: 20G} # what the build boots with; disk is the image's size
machine:                                  # for machines run from it; never read by a build
  profile: medium
  min: {cpus: 2, memory: 4G, disk: 20G}
user: {name: pmm, password_hash: <crypt>, authorized_keys: [...]}   # a root's; default pmm, locked
timeouts: {install: 3600, ssh: 600}
```

- `build:` is the build's; `machine:` is what `pmm run` gives a machine by default. A machine's
  own settings win over both.
- A child ignores `distro`, `arch`, `iso`, `cloud_image` and `base` (its root's apply), and
  `validate` warns.
- A cloud image root has no answer file and no `vars:` (`validate` warns about either); its
  `user.authorized_keys` go in its seed.
- `backend: tart` with `base: <oci image>` is a macOS image (Apple silicon); see
  anfs/anfs's `anfs-test-macos`.

### ISOs

`iso.<arch>` is a **release in the ISO catalog** (`<id>@<version>`), not a URL. The catalog
is `isos/isos.yml` in each source, with `~/.config/anfs/isos.yml` first; `iso catalog ls` shows it.
Most entries are products that find their releases (`find:`, `iso catalog pull`); an image names
one its entry **pins**, with the sum per architecture:

```yaml
# isos/isos.yml in the image's source (the same or a lower-priority one works too)
- id: debian-netinst
  name: Debian netinst
  arch: [amd64, arm64]
  find:
    - from: https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/SHA256SUMS
      match: 'debian-([0-9.]+)-amd64-netinst\.iso'
  file: debian-{version}-{arch}-netinst.iso
  url:
    - https://cdimage.debian.org/debian-cd/current/{arch}/iso-cd/{file}
    - https://cdimage.debian.org/cdimage/archive/{version}/{arch}/iso-cd/{file}
  releases:                               # required for the release an image names
    13.7.0: {sha256: {amd64: a7ef94ac..., arm64: 6e93fa17...}}
```

The sum is part of the build key and is read with no network, so a release whose sum is not
pinned (only found, or only in a `checksum_url`) fails `validate`. A fixed entry (no `find:`,
`architecture:` and `checksum: sha256:<hex>`) works too, named by its id.
A cloud image is named the same way (`cloud_image.<arch>: <id>@<version>`), from the same
catalog: core's `debian-13-generic` (Debian publishes only SHA512SUMS, so its sha256 are
pinned by hand after checking against them) and `fedora-cloud-base`. A newer cloud image is a
new release pinned under `releases:` and `cloud_image:` pointed at it.
`iso catalog create <url> --id <id> --sha256 <hex>` adds such an entry to your own catalog;
`iso pull <id>@<version>` downloads ahead of a build. To use a mirror, repeat the id in
`~/.config/anfs/isos.yml` with another `url` and the same `releases:`.

### Variables and the answer file

`${NAME}` in `preseed.cfg` / `kickstart.ks` is replaced by `vars.NAME`; `$${NAME}` is a literal
`${NAME}`; any other `$` (`$releasever`, `$(cmd)`) is left alone. pmm sets these itself, and
`vars:` cannot override them: `USER`, `FULLNAME`, `PASSWORD_HASH` (preseed), `KS_PASSWORD`
(kickstart), `SSH_PUBKEY`, `IMAGE`, `ARCH`. `HOSTNAME` is the image's name unless `vars:` sets
it. **Nothing else has a default**: a name the file uses that `vars:` does not set is an error
from `validate`, with the file and line. Comments are rendered too, so don't write `${X}` in one.

The answer file must end by powering the VM off (pmm waits for that), create the user, and
authorize the image's key: Debian's copies `/pmm/authorized_keys`, which pmm appends to the
installer's initrd; Fedora's uses `sshkey --username=${USER} "${SSH_PUBKEY}"`. Keep those lines
when editing a copy.

## Provision steps

Every file in `provision/` is a step, run in name order (`10-base.sh`, `50-app.sh`) after the
install (a root) or on the parent's disk (a child). A step's **extension names the provisioner**
that runs it. pmm ships two:

- **`.sh`**: a script, run as root in the guest. It sees `ANFS_PMM_IMAGE_NAME`, `ANFS_PMM_IMAGE_ARCH`,
  `ANFS_PMM_IMAGE_BACKEND`, `ANFS_PMM_IMAGE_DISTRO`, `ANFS_PMM_IMAGE_USER`, `ANFS_PMM_IMAGE_SSH_PUBKEY` and
  `ANFS_PMM_IMAGE_FILES`: where `files/` was copied in the guest, empty when the image has none.
- **`.anfs`**: installs the anfs toolkit as the image's user. A YAML file, not a script (see
  anfs/anfs's `anfs-dev` image):

  ```yaml
  # provision/50-toolkit.anfs
  sources: host            # this machine's source clones are copied in and install.sh links
                           # them (--sources) | pushed (the default): the guest fetches
                           # install.sh and clones them itself
  repo: lgat               # optional: install.sh --repo, the guest's own repo (priority 1); in host
                           # mode a host source's copy, else a git URL
  packages: [anfs/zsh]               # optional: installed after the toolkit
  installer: https://example.org/install.sh   # optional, pushed: where install.sh is fetched
                                              # from (default: anfs-io/system's main)
  ```

  Those four keys are all there are: `validate` refuses any other (a misspelt `sources:` would
  silently be `pushed`). The guest gets the tool's own sources (anfs/kernel, anfs/extensions), `repo:` and, when
  `repo:` is an organisation's `.anfs`, the repos its declaration names. Without `repo:` an
  image's step gets the tool's sources only. A **machine's** step (`provision: [{anfs: x.anfs}]`
  in a source's machine.yml) also gets the source that defines it, by convention
  (`lgat/solana`: lgat): the provisioner writes the guest's `~/.config/anfs/machine.yml` with it,
  and host mode copies only it and the tool's sources. `sources: [cnfs]` (host mode) or
  `sources: {pushed: [cnfs]}` names the guest's sources instead, `[]` none. The person's own
  source (the machine's highest-priority one, priority 1) goes in no VM: left out by convention,
  refused when named (anfs-j9p7).

A `.sh` step (it runs in the guest, on the guest's bash: a Linux guest's is 5.2 or newer, a
vanilla macOS guest's `/bin/bash` 3.2, so write a macOS image's steps for that; the runner of a kind
of step runs on the host and sources the floor first, below):

```bash
#!/usr/bin/env bash
# web: nginx with this image's site
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q nginx
install -m 644 "$ANFS_PMM_IMAGE_FILES/site.conf" /etc/nginx/conf.d/site.conf
systemctl enable nginx
```

- A step that fails stops the build, and the end of its output is shown (`-v` shows it all; the
  whole log is in the `logs` directory `image show` prints).
- Don't start what must not run during the build, and don't clean up: every qemu build ends
  with pmm's finalize step (package caches, logs, ssh host keys, machine-id), which an image
  cannot skip or replace. (A tart build has none: it ends with a reboot.)
- A step nothing provides (`50-site.yml` with no `yml` provisioner installed) fails `validate`,
  and so does a file with no extension: nothing in `provision/` is silently skipped. A directory
  there is not a step. `validate` warns about an empty one.
- An ISO image must leave DHCP running on every ethernet interface: pmm configures nothing in
  that guest. `debian-13-netinst` does (dhcpcd); a child inherits it. A cloud image's seed asks
  cloud-init for DHCP on every interface itself.

## Writing a provisioner

A provisioner is an executable named for the extension it runs: `yml` runs `provision/*.yml`.
pmm looks in `~/.config/anfs/tools/pmm/provisioners/<ext>` (yours, and where a package stows one:
`packages/<pkg>/home/.config/anfs/tools/pmm/provisioners/yml`, with what it needs declared in `package.yml`,
e.g. `brew: [ansible]`), then `~/.local/lib/anfs/tools/pmm/provisioners/<ext>` (pmm's `sh` and `anfs`). pmm
does not change to gain one. Read `sh` (twenty lines) and `anfs` first: `ls "$(dirname "$(command -v pmm)")/../lib/pmm/provisioners"`.

It is called with a verb, in the image's directory, with an empty stdin:

| Verb | Does |
| --- | --- |
| `check` | Print what is missing on the host (a binary, a version) and exit non-zero; print nothing when ready. `validate` shows the text |
| `fingerprint <step>` | Print, one per line, every file the step's result depends on, the step first. A directory is the whole tree under it (a symlink in it counts as its target's name: what it points at is not read); a path is absolute or from the image's directory. pmm hashes them into the build key, so leave one out and a change to it rebuilds nothing. A path that is not there, or a first line that is not the step, fails `validate` and the build. Exit non-zero (with why on stderr) for a step you cannot run: `validate` reports it |
| `run <step>` | Run the step against the guest. stdout and stderr are the step's log; a non-zero exit fails the build |

What it is told, in its environment:

| Variable | |
| --- | --- |
| `ANFS_PMM_IMAGE_NAME`, `ANFS_PMM_IMAGE_ARCH`, `ANFS_PMM_IMAGE_BACKEND`, `ANFS_PMM_IMAGE_DISTRO` | what is being built |
| `ANFS_PMM_IMAGE_USER` | the image's user |
| `ANFS_PMM_IMAGE_DIR` | the resource directory |
| `ANFS_PMM_IMAGE_WORK_DIR` | an empty directory for this call, deleted after it. A `fingerprint` whose inputs are not files writes one here and prints its path |
| `ANFS_PMM_IMAGE_GUEST_EXEC` | `run` only, like the rest: a command line that runs its arguments as root in the guest, stdin passed through |
| `ANFS_PMM_IMAGE_GUEST_PUSH` | a command line: `<local path> <absolute guest path>`, copied as root (a directory: its contents into that directory) |
| `ANFS_PMM_IMAGE_GUEST_TRANSPORT` | `ssh`, and then `ANFS_PMM_IMAGE_GUEST_HOST`, `_PORT`, `_USER`, `_KEY` |
| `ANFS_PMM_IMAGE_FILES` | where `files/` is in the guest; empty when the image has none |
| `ANFS_PMM_IMAGE_SSH_PUBKEY` | the image's public key |

```bash
#!/usr/bin/env bash
# tgz: pmm provisioner for .tgz steps: the archive, unpacked over / in the guest
set -euo pipefail
source "$HOME/.local/lib/anfs/bash.sh"     # every anfs entry point: the bash floor, first
case "${1:-}" in
  check)       command -v tar >/dev/null || { echo "tar is not installed"; exit 1; } ;;
  fingerprint) echo "$2" ;;
  run)         $ANFS_PMM_IMAGE_GUEST_EXEC tar -C / --no-same-owner -xzf - < "$2" ;;
  *)           echo "tgz: unknown verb '${1:-}'" >&2; exit 1 ;;
esac
```

- **Use `ANFS_PMM_IMAGE_GUEST_EXEC` and `ANFS_PMM_IMAGE_GUEST_PUSH`, unquoted, and nothing else to reach
  the guest** unless the tool brings its own connection. They are the same on every backend (a
  tart guest's sudo needs a password; pmm deals with it), and pass arguments as given: no
  quoting for the far shell. Use the `GUEST_HOST`, `_PORT`, `_USER` and `_KEY` only after
  checking `ANFS_PMM_IMAGE_GUEST_TRANSPORT` is `ssh`; that user is not root, and on a tart guest is
  the stock account, not the image's user.
- **A provisioner that runs on the host** (ansible against the guest) lists its whole input tree
  in `fingerprint`: the playbook, `roles/`, the vars files.
- **The provisioner's own file is not in the build key.** If a new version of it should rebuild
  the images that use it, print `$0` in `fingerprint` too.
- pmm keeps the order of the steps, `files/`, the log and finalize. Don't clean up the guest.
- Test it with a throwaway child: `pmm image create t --from debian-13`, one step, `pmm image
  validate t`, `pmm image build -v t`.

## test.sh

Runs as root in a throwaway boot of the build (`-snapshot`: nothing it does is kept), with the
`ANFS_PMM_IMAGE_*` a `.sh` step sees (`ANFS_PMM_IMAGE_FILES` is empty: `files/` is not copied). Print
`ok  <what>` lines; a non-zero exit fails the test. An image without one uses the nearest one up
its `from:` chain, so a child's own `test.sh` should repeat what still matters from its parent's
and add its own. With none anywhere, `image test` says so and succeeds.

## Changing a shipped image without forking it

Give a **higher-priority** source an image of the **same name** whose `from:` is that name:

    pmm image create debian-13 --from debian-13            # local; or --source user
    $EDITOR "$(pmm image path debian-13)/provision/50-mine.sh"

`debian-13` now means yours, and `from: debian-13` in it is the next layer down (core's), so
your image is core's plus your steps. `pmm run debian-13` and every image of yours that is
`from: debian-13` get it at their next build. An image in a lower-priority source does not: its
`from:` never resolves upward, so an image in a source below yours stays on core's. `pmm image list` shows core's
as `shadowed`; both are built (core's build is recorded beside yours), and
`pmm image show debian-13` lists the steps of each.

- Adding the override does not rebuild core's: its build is found by its key and stays the disk
  that machines and other images are already on. Machines made before it stay on core's build
  until `pmm reset <machine>`.
- Removing the override (delete the directory) makes `debian-13` core's again, on that same
  build. Yours is then superseded: `pmm image prune` deletes it once no machine is on it.
- `pmm image build -f debian-13` is refused while a machine or another image's build is on the
  disk it would replace. Change the resource instead (a new key is a new disk), or remove
  what is on it first.

This adds to an image. To change what its **installer** does (partitioning, the mirror, the
package set), make a root under a new name with `--copy`.

## Machines

A machine runs from an image's build (or is blank: an empty disk and `media:`). It is **defined**,
a resource of kind `machines` (`machines/<name>/machine.yml` in a source, the local source's in
`~/.config/anfs/tools/pmm/machines/`, or an entry under a project's `pmm.yml` `machines:`: `pmm
help projects`), or was **run** (`pmm run <image>`: the command line's settings, kept in its
`state.yml`, no resource). No command writes a machine resource: `pmm show --json` prints a run
one's settings to copy into a machine.yml.

```yaml
# machines/<name>/machine.yml (after lgat's lgat-solana)
description: One line
image: solana-dev                # a name or <org>/<name>; none with media: is a blank machine
size: medium                     # machines/sizes.yml; cpus, memory and disk override it
cpus: 4
memory: 6G
disk: 80G                        # grows the disk; growing the filesystem is the image's job
volumes: ["~/spaces/lgat:/workspace"]   # HOST:GUEST[:ro]; a relative HOST is from the directory
ports: ["8080:80"]               # host:guest, on 127.0.0.1
provision:                       # after its first up; again by `pmm apply` or `up --provision`
  - sh: provision/10-forward.sh  # <provisioner>: <path from the resource's directory>
```

The other keys (`pmm help resource` is the reference): `media` (ISO ids or files, booted when the
disk does not), `disks` (more qemu disks), `networks` (Linux), `environment` (what its steps see),
`depends_on` (a project's machines), `user`, `arch`, `name`, `gui` (`window`, `vnc`, `none`),
`nested`, `down` (how long `pmm down` waits, in seconds: `{timeout: 300, acpi_timeout: 120}`; unset,
60 and 30 on qemu, 120 on tart), `user_data` (below), `x-*` (ignored). `shares:`, `interfaces:` and `profile:` are gone:
`validate` names the new key.

- **Its name**: a source's resource makes `<source>-<name>` (`lgat/solana` is `lgat-solana`; a
  directory already so named is not prefixed again), a local one its plain name, `name:` any.
- **A step of the machine, not the image**: what every machine needs is an image step; a
  `provision:` step is one machine's, sees `ANFS_PMM_MACHINE_NAME` and `ANFS_PMM_MACHINE_SOURCE`,
  and an `anfs` step there gets the source that defines it.
- It stays on the build it was made from until `pmm reset <machine>`; its disk, key and
  `state.yml` are in `organizations/<org>/machines/<name>/` (the organisation that runs it).

There is no `pmm machine` group: a machine's commands are pmm's own.

| Command | Does |
| --- | --- |
| `pmm validate [<machine>...]` | machine.yml or a pmm.yml against the rules; `up` runs it first |
| `pmm list`, `pmm show <machine>` | every machine, defined, made or running; one's settings, build, snapshots |
| `pmm up [-n] [<machine>...]`, `pmm down` | make it the first time and start it; shut it down |
| `pmm apply [-n] <machine>` | a running machine's `provision:` steps again |
| `pmm shell`, `pmm exec <machine> -- <argv>`, `pmm logs` | log in; one command; what its last up logged |
| `pmm snapshot create\|list\|remove`, `pmm reset <machine> [<snapshot>]` | save its disk; back to one, or onto the current build |
| `pmm remove [-n] <machine>` | the machine and its snapshots; its resource is kept |

## A machine's first boot: user_data

A machine on a cloud image (a pmm.yml entry, a machine.yml) can say what its first boot does, in
cloud-init's terms; `pmm help user-data` is the reference:

```yaml
machines:
  t1:
    image: debian-13
    user_data: |                 # or a map, or a file's path (a machine.yml: user-data.yaml beside it)
      #cloud-config
      users:
        - name: tester
          sudo: ALL=(ALL) NOPASSWD:ALL     # a test machine's user only
          shell: /bin/bash
          ssh_authorized_keys: [ssh-ed25519 AAAA... me]
      packages: [git]
      write_files: [{path: /etc/motd, content: hello}]
      runcmd: [[touch, /var/tmp/first-boot]]
      mounts: [[tmpfs, /scratch, tmpfs, "size=256m", "0", "0"]]
```

- It runs **once**, at first boot; `pmm up` returns when it has (and warns when cloud-init failed:
  `pmm exec t1 -- cloud-init status --long`). `pmm reset t1` (onto the build, a fresh disk) runs
  it again; a reset to a snapshot does not; `pmm apply` never does (it reruns `provision:`).
- pmm adds its own login: the machine's `user:` (else the image's) is cloud-init's default user
  with passwordless sudo and the image's key; don't set `system_info.default_user`.
- A tart (macOS) machine has no cloud-init: pmm applies `users`, `ssh_authorized_keys`,
  `write_files`, `packages` (the guest's Homebrew) and `runcmd` itself over ssh at its first up,
  and says which other keys it skipped; its login is the first of `users:` (with the image's key;
  its password and admin are the document's).
- What belongs in an image (built once, every machine) is a provision step; what is one
  machine's (a test user, a marker, a mount) is its `user_data`. Plain images, specifics in the
  machine's file.
- `pmm exec <machine> -- <argv>` passes each word as one argument (nothing is parsed again);
  `pmm shell <machine> -- '<line>'` is a line for the guest's shell.

## iso: the catalog and the store

`iso` (anfs/iso's tool; `anfs iso` is it) owns the catalog (the entries: ISOs, above) and the
**store**, `~/.cache/anfs/isos/`, each file checked against its pinned sha256. pmm (an image's ISO
or cloud image, a machine's `media:`) and ventoy share it: a build or an up fetches what is not
there. An argument is an id, `<source>/<id>`, `<id>@<version>` or a file name; `ANFS_ISO_ARCH`
(or `--arch`) picks the architecture.

| Command | Does |
| --- | --- |
| `iso catalog ls`, `iso catalog show <id>` | the entries and whether the store has each (`unresolved`: a product no `catalog pull` has found a release of); one's releases, files and sums |
| `iso catalog pull [-n] [<id>...]` | asks the publishers for each product's newest release |
| `iso catalog create <url-or-file> --id <id> --sha256 <hex>` | an entry of your own, in `~/.config/anfs/isos.yml` |
| `iso source ls`, `iso source cd [<source>]` | the catalog files, in priority order; go to one |
| `iso pull [-n] <id>...`, `iso path <id>` | download and verify ahead of a build; the release's file in the store |
| `iso ls`, `iso rm`, `iso prune [-n]` | what the store has; delete (`pmm image prune` deletes no ISO) |

An image's pinned release is never a stray to `prune`, however new the release `catalog pull`
finds. `iso validate` has no rules yet (a skip row): pmm's `image validate` checks the ISO and
cloud image rules itself.

## Builds and the key

`pmm image build <image>` builds its parents first and is a no-op while the **build key** is
unchanged: a hash of `image.yml` (without `description`, `machine`, `timeouts`, and the `arch`
`iso` and `cloud_image` lists), the answer file, each step (what its provisioner's `fingerprint`
names), `files/`, the pinned sum of the ISO or cloud image this arch starts from, pmm's finalize step and the parent's key. `README.md` is not in it. `pmm image list` says `stale` when the resource changed since the build. A machine
stays on the build it was made from until `pmm reset <machine>`.

## Sharing a build between hosts

A long build (solana-dev, about two hours) is made once and copied, not built on every host:

    pmm image push solana-dev mbp2          # from the host that built it; mbp2: an ssh host (tailnet name)
    pmm image pull solana-dev sapphire      # or from the host that wants it
    pmm image push -n solana-dev mbp2       # what it would do

Either exports the build (one compressed qcow2, its `from:` chain in it, and a manifest), copies
it with rsync over ssh (run it again to continue a broken copy) and runs `pmm image import`
on the receiving host. The receiver must have the **same resource** (its sources at the same
commits: the resource key covers the whole chain); otherwise the import is refused, and `-f`
imports it stale, which a machine's `up` builds again. An imported build needs none of its
parents built there. Both hosts need pmm; `--arch` picks the build (both Macs and the Pis are
arm64). By hand: `pmm image export -c <image>`, copy the three files, `pmm image import <file>`.
`s3://` (R2) and `oci://` (a registry) are later transports, not yet.

## A test VM

A machine an agent brings up to test something is its job's, never a directory of its own: its pmm
project goes in `$(agm job path <job> vms -p)/<name>/pmm.yml` (the paths register's vm, anfs-61j5z),
`agm job show <job>` lists it, and its machine is removed (`pmm remove`) before the job is. With no
job, ask the person where it goes. Its screen is never `gui: window` (a window on the person's
desktop): `gui: vnc` at most (VNC on 127.0.0.1), and none unless the test needs one. Its image is
an `<org>/<name>` that resolves now (`pmm validate`): `anfs/debian-13`, not the old
`core/debian-13`.

## Workflow

1. `pmm image create <name> --from <image>` (or `--copy`), then edit.
2. `pmm image validate <name>` (or `./images/<name>`, a checkout's): a row a rule (THING RULE
   STATUS DETAIL), exit 1 on a fail; fix every fail, read every warn. `image build` runs the same
   first and refuses on a fail. (Its ISO and cloud image rules read iso's catalog themselves.)
3. `pmm image show <name>`: every file you expect a build to read is listed, with the right path.
4. `pmm image build --test <name>`: several minutes for an ISO root (the installer), about a
   minute for a cloud image root or a child. `--console` shows the installer when it hangs.
5. `pmm run <name> --rm`, `pmm shell <name>`: look at the result.
6. Write the README: what it is, its user, what a child inherits. Commit in the source's repo.

## What `image validate` says

Each row's DETAIL; its RULE is the key it is about (`iso`, `build`, `provision`), the file
(`image.yml`, `preseed.cfg`) or `image`.

| Message | Fix |
| --- | --- |
| `no answer file: a debian image installs with its own preseed.cfg` | a root needs one: `--copy` a shipped image, or copy its file |
| `preseed.cfg:12: unknown variable ${X}` | set `X` under `vars:`, or write `$${X}` for a literal |
| `iso.arm64: no ISO '<id>' in the catalog` | add the entry to the source's `isos/isos.yml` (`iso list`) |
| `the catalog entry '<id>' pins no sha256` | give the entry `checksum: sha256:<hex>` |
| `iso.arm64: an inline url and sha256 are gone` | move them to a catalog entry and name its id |
| `iso.amd64 is missing` | every arch in `arch:` needs an id, or drop the arch |
| `cloud_image.arm64: the catalog pins no sha256` | pin the release's sum under the entry's `releases:` |
| `iso: and cloud_image: are two kinds of root` | keep one: a cloud image, or an ISO with its answer file |
| `preseed.cfg is ignored: a cloud image is not installed` | delete it, or make the root an ISO one |
| `scripts/ is never run` / `scripts: is gone` | rename the directory `provision/`; delete the key |
| `anfs: is gone: a step holds it now` | move the key's contents to `provision/50-toolkit.anfs` |
| `nothing provides .yml steps` | install the package that ships that provisioner, or the file is not a step: move it out of `provision/` |
| `provision/README has no extension` | a step's extension names its provisioner; notes go in `README.md` |
| `.yml steps: ansible is not installed` | what that provisioner's `check` printed: install it |
| `memory: is build.memory now` | move `cpus`, `memory`, `disk` under `build:` |
| `from: <x> not found in its source or below` | the parent is in a higher-priority source, or misspelt |
| `distro: is ignored on a from: image` | delete it: a child's distro, arch, ISO, `vars:` and `user:` are its root's |
| `build.mem is not a setting` | `build:` has `cpus`, `memory` (MB) and `disk` (`20G`) |

Only report an image as working after `pmm image validate` passes and `pmm image build --test`
built and tested it. If you could not run the build, say so.
