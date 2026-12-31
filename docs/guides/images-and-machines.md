# An image of your own, and machines from it

So you want virtual machines that start with your software already in them: a web server set up
the way you like it, a build box with your toolchain, a test machine you can throw away and get
back in a minute. You don't want to install the same packages by hand in every new machine, and
you'd like the same machine on your laptop and on the server in the cupboard. This guide takes
you from nothing to a running machine of your own image, and then to that image on another host.

**At the end** you have an image of your own, built on one anfs ships (Debian 13 here), with the
steps that set it up and a test that proves it works; machines made from it, alone or a
project's in a `pmm.yml`; and the same build on a second host without building it twice.

**What you need first:**

- anfs installed ([Just the package manager](core-alone.md) is enough), on a Mac with Apple
  silicon or a Linux machine.
- On Linux, KVM: `/dev/kvm` there and writable by you (the `kvm` group). Without it pmm still
  works, emulated and about ten times slower, and says so.
- The network, the first time: the Debian cloud image is downloaded once.

**The tool you'll use** is **pmm**, which builds images and runs virtual machines from them, the
way cloud instances run from a machine image: an image is built once, and any number of machines
start from that build. It runs them on qemu (on macOS and Linux alike). Its own help is the
reference: `pmm help` lists the commands and the topics (`pmm help images`, `pmm help resource`,
`pmm help projects`), and every command has `--help`. The tool's code is in
[packages/pmm](../../packages/pmm/).

```sh
ppm install anfs/pmm        # pmm, and qemu with it (Homebrew on macOS, the distro's packages on Linux)
```

```mermaid
flowchart LR
  A["debian-13<br/>shipped with anfs"] -->|"from:"| B["web<br/>your image: its steps, files, test"]
  B -->|"pmm image build --test"| C["web's build"]
  C -->|"pmm run web"| D["machine web1"]
  C -->|"pmm.yml, pmm up"| E["a project's machines"]
  C -->|"pmm image push web host2"| F["the same build<br/>on host2"]
```

## 1. Start the image

An image is a directory, `images/<name>/`, holding everything its build reads. anfs ships
`debian-13` and `fedora-44`, made from each distribution's own cloud image, which are what
machines normally start from (and `debian-13-netinst` and `fedora-44-netinst`, installed from
the ISO, for images that go onto hardware). Yours starts from one of them:

```sh
pmm image create web --from debian-13
cd "$(pmm image path web)"  # or pmm image cd web, with pmm's shell function loaded
```

That writes `~/.config/anfs/tools/pmm/images/web/`: an `image.yml`, an empty `provision/` and a README.

```yaml
# ~/.config/anfs/tools/pmm/images/web/image.yml
description: nginx with my site
from: debian-13
machine: {size: medium}     # optional: the size its machines get unless they say otherwise
```

`from:` means your build starts from debian-13's finished disk: its account (`pmm`), its ssh
key and everything its own steps installed are already there, and only your steps run on top.
Images in `~/.config/anfs/tools/pmm/images` are yours on this host alone; an image of the same name as a
shipped one wins over it, so `from: debian-13` in an image named `debian-13` changes the shipped
image for you without copying it.

## 2. The steps that set it up

Every file in `provision/` is a step, run in name order during the build. Its extension says what
runs it: a `.sh` step is a script run as root in the machine being built (an `.anfs` step
installs the anfs toolkit in it; `pmm help images`). Files the steps need go in `files/`, which is
copied in first, at `$ANFS_PMM_IMAGE_FILES`:

```bash
#!/bin/bash
# provision/50-nginx.sh
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q nginx
install -m 644 "$ANFS_PMM_IMAGE_FILES/site.conf" /etc/nginx/conf.d/site.conf
systemctl enable nginx
```

Don't clean up at the end: every build finishes with pmm's own last step (package caches, logs,
fresh ssh host keys and machine id at each machine's first boot), which no image can skip.

## 3. Its test

`test.sh` is what `pmm image test` runs, as root, in a throwaway boot of the build: nothing it
does is kept. Without one of its own, an image runs the one of the image it is built on, so `web`
gets debian-13's until you write yours, which replaces it:

```bash
#!/bin/bash
# test.sh
set -euo pipefail
systemctl is-active --quiet nginx && echo "ok  nginx is running"
curl -fsS http://localhost/ >/dev/null && echo "ok  the site answers"
```

## 4. Build it

```sh
pmm image validate web       # the files, the from: chain, the steps; build checks this too
pmm image show web           # every file a build reads, and the builds there are
pmm image build --test web   # debian-13 first if it has no build here, then web, then its test
```

A build prints a line per step with its time (`-v` shows the steps' output; a failed step shows
the end of its log). It is kept by a key made of everything it read: `pmm image build` again
does nothing until a file changes, and then builds anew. `pmm image list` shows each image's
builds (`--columns=image,arch,built,tested` adds the key of the build that last passed its test).

A build is of one architecture, the host's by default: arm64 on a Mac, usually amd64 on Linux.
`--arch` builds the other, emulated and much slower.

## 5. Machines from it

The quickest is one machine, from the command line:

```sh
pmm run web --name web1 -p 8080:80   # made and started; the site on localhost:8080
pmm shell web1                       # logged in as pmm, with passwordless sudo
pmm exec web1 -- systemctl status nginx
pmm down web1                        # stopped; pmm up web1 starts it again
pmm rm web1                          # gone; the image and its build stay
```

`ssh web1` works too, once your `~/.ssh/config` includes `~/.ssh/config.d/*.conf`.

`pmm down` asks the guest to power off and waits 60 seconds, then 30 more after an ACPI
powerdown, before it ends the machine. One that needs longer to stop cleanly (a nested hypervisor,
a NAS) says so in its `machine.yml`, in seconds: `down: {timeout: 300, acpi_timeout: 120}`.

A machine stays on the build it was made from. After you change the image and build it again,
`pmm reset web1` moves the machine onto the new build: a fresh disk. While any machine is on a
build, pmm keeps that build (`pmm image prune` deletes only the ones nothing is on).

## 6. A project's machines: pmm.yml

For machines that belong to a piece of work, write them down beside it. A **project** is a
directory with a `pmm.yml`, in Docker Compose's shape: `machines:` instead of `services:`.

```sh
cd ~/src/mysite
pmm init web                 # a starter pmm.yml: one machine from web, every other key commented
```

```yaml
# ~/src/mysite/pmm.yml
machines:
  web:
    image: web
    size: small                        # or cpus:, memory:, disk: of its own
    ports: ["8080:80"]
    volumes: ["./site:/srv/site:ro"]   # this directory's site/, mounted in the machine
    provision:                         # this machine's own steps: after its first up
      - sh: provision/web.sh
    user_data: |                       # its first boot (cloud-init), once
      #cloud-config
      packages: [git]
```

```sh
pmm up                       # builds the image if it must, then every machine, each after its depends_on:
pmm ps                       # the project's running machines
pmm snapshot create web clean
pmm reset web clean          # back to the snapshot
pmm down
```

Three places can set a machine up, each for its own job: the image's steps are in the build,
done once for every machine; a machine's `provision:` steps run in that machine after its first
`pmm up` (and again with `pmm apply`); `user_data:` is cloud-init's first boot, run again
only when `pmm reset` gives the machine a fresh disk. `pmm help resource` lists every key, and
`pmm help user-data` the first boot's.

A project's machine is `web` inside the directory and `mysite/web` everywhere else. Networks of
the project's own (`networks:`, fixed addresses, machines that reach each other) are Linux's,
with `ppm install anfs/pmm-network` once (libvirt); on macOS a machine on one does not start, so
there a machine has qemu's own network and `ports:` is how you reach it (`pmm help networks`).

## 7. On another host: export, push and pull

A build can leave this host instead of being built again on the next one:

```sh
pmm image export -c web          # one standalone qcow2 (debian-13's disk folded in) and its manifest
pmm image push web host2         # export, copy over ssh, import there
pmm image pull web host2         # host2's build copied here
```

- **Export** writes to `~/.local/share/anfs/tools/pmm/exports/` (`-o` elsewhere): the disk, its firmware
  variables on arm64, and a manifest of checksums and keys. The manifest holds the image's
  private ssh key (it is written readable by you only): treat it as a secret.
  `pmm image import <file>` makes it a build on the host it is copied to.
- **Push and pull** need pmm on the other host and ssh to it without a password (a tailnet name
  or anything in `~/.ssh/config`). The copy is rsync: compressed, and a broken one continues
  where it stopped when you run it again. A host that has the build already copies nothing.
- **The other host needs the same image**: an import is refused unless the image's files there
  are the ones the build was made from, all the way down its `from:` chain (your `web`, and the
  same anfs release's `debian-13`). An image in `~/.config/anfs/tools/pmm/images` is on one host only, so
  for one you use on several, put it in your organisation's own source:
  `pmm image create web --from debian-13 --source <org>/<label> --commit`, then `anfs source push`, and
  `anfs source pull` on the other host. `pmm image import -f` takes a build anyway, marked
  stale: the next `pmm up` of a machine on it builds the image there.
- A build moves to a host of its own architecture: an arm64 build from a Mac runs on an arm64
  host, emulated anywhere else.

Push and pull go over ssh only: `s3://` and `oci://` destinations are planned and refused today.
Only qemu images move this way; a macOS guest's image (`backend: tart`, on a Mac only) has no
export.

