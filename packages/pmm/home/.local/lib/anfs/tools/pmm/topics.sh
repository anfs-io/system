#!/usr/bin/env bash
# pmm library: the help topics (`pmm help <topic>`, cli.sh's cli_topic): the concepts too
# long for --help (units/cli/06-ux-review, H4). Sourced by bin/pmm and the tests.

cli_topic machines "What a machine is: defined or run, names, builds, its files"
cli_topic projects "A pmm.yml: a directory's own machines, in Compose's terms"
cli_topic resource "machine.yml: image, media, size, volumes, networks, provision, user_data"
cli_topic networks "A host's networks (networks.yml) and a project's (Linux)"
cli_topic images "An image's directory: image.yml, the answer file or installer, steps, files"
cli_topic provisioners "What runs a provision step: check, fingerprint, run"
cli_topic builds "How a build is cached, finalized and kept"
cli_topic user-data "A machine's first boot: user_data:, cloud-init, the seed"

topic_machines() {
  cat <<'EOF'
A machine is defined, or was run from an image. `pmm run debian-13` makes one
from the image and starts it: its settings are the command line's, kept with
its disk until `pmm remove`, and no resource is written. `pmm up web1`
starts a machine that is defined (making it first), or one an earlier `run`
made. `pmm show` prints a machine's settings (`--json`: as keys): keeping one
that was run is writing them into machines/<name>/machine.yml (pmm help
resource).

A machine's name is its disk, its snapshots, what `up` and `shell` act on.
A source's resource makes the machine <source>-<name> (lgat/solana is
lgat-solana; a directory already named lgat-... is not prefixed again), a
local one ($_PMM_MACHINES_DIR) its plain name, and machine.yml's name: any
name. A <machine> is that name, `source/name`, or a plain resource name,
which resolves to the highest-priority source that defines it: local, then
the anfs sources in order. A name is one machine: of two resources that
give one name, the lower-priority one is shadowed. In a project (pmm help
projects) a plain name is the file's machine first.

A machine runs from an image's build, the way an instance runs from an AMI:
any number per image, each on the build it was created from until `pmm
reset` moves it onto the current one. `pmm image` manages the images: `pmm
image build debian-13`, then `pmm run debian-13`.

Files: a machine in the organisation that runs it,
organizations/<org>/machines/<name>/ (anfs path show machine; this host's own
organisation for a catalog machine): its disk, its key (ssh/), state.yml (the
build it is on, and for one that was run from an image its settings) and its
snapshots (snapshots/); runtime state in $ANFS_PMM_STATE_HOME/run/<name>/. macOS guests (tart) are in tart's own store as
pmm-<name>.

`ssh <machine>` works for running machines where ~/.ssh/config includes
~/.ssh/config.d/*.conf: anfs/pmm's 05-pmm.conf there includes
$ANFS_PMM_STATE_HOME/ssh_config, which up and down rewrite.
EOF
}

topic_projects() {
  cat <<'EOF'
A project is a directory with a pmm.yml: pmm finds it in the current
directory or the nearest parent (short of $HOME and /), or `-f FILE` before
the command (or _PMM_FILE) names it. `pmm init [image]` writes a starter. It
is Compose's shape: machines: as Compose's services:, each with the keys of
a machine.yml (pmm help resource), the project's own networks:, and x-
keys pmm ignores:

  name: lab                     # optional: the project's name
  machines:
    mac:
      image: anfs-test-macos
      volumes: ["./:/work"]     # HOST:GUEST; HOST from the file's directory
      gui: window
      provision:
        - sh: provision/mac.sh
    deb: {image: debian-13, networks: [back], depends_on: [mac]}
  networks:
    back: {kind: isolated, subnet: 10.30.0.0/24}   # <project>_back
    lan: {external: true}                          # a host network

In a project a plain name is the file's machine first, then the catalog's
(-d says which); up, down, provision and machine validate with no machine are the
file's (up: each after its depends_on:); list and ps show the project's
machines (-a: all).

A file's machine is <project>/<name> everywhere else: <project> is the
directory's name, as Compose's, or the file's name:. Two directories of one
name are one project, as in Compose: give one a name:. Its disk and record
are in machines/<project>/<name>/ of its directory's organisation (a space's;
a job's test VM's in the job, jobs/<job>/machines/), its ssh Host is
<name>.<project>, and moving or deleting the directory leaves it an orphan
(pmm list), which `pmm remove <project>/<name>` removes; a `pmm up` in its
new place (the same project's file) takes it back. A machine made
before pmm 0.5, under <directory>-<hash>, is renamed in `pmm list -a`: the
project's next `pmm up` adopts it (stop it first).

A project's own networks are made with its first machine on one, named
<project>_<name>, and go with the last (`pmm rm`). `pmm network install
<project>_<name>` where its pmm.yml is (or with -f) makes one before any
machine is on it, so what the host needs around it (its firewall's rules) can
be there first.
EOF
}

topic_resource() {
  cat <<'EOF'
machines/<name>/machine.yml in a source, or in $_PMM_MACHINES_DIR:

  image: debian-13     an image, name or source/name; required unless media:
                       is given
  media: [proxmox]     ISOs (a CD) and disk images (a USB drive) to boot from
                       when the disk does not: a file, or an id in the ISO
                       catalog (`iso catalog ls`; downloaded into
                       ~/.cache/anfs/isos when the machine starts, or ahead of
                       time by `iso pull`). With no image: a blank machine, an
                       empty disk for what the media install (qemu)
  size: medium         a named size (below)
  cpus: 4              each of these overrides the size
  memory: 8G           8G, 512M, or a number of MB
  disk: 40G            grows the machine's disk; growing the filesystem is the
                       image's job (a blank machine: its disk's size, 20G
                       unless set)
  disks:               more disks of its own (qemu), for Ceph OSDs or a ZFS
    - name: osd        pool: name (the guest's /dev/disk/by-id/virtio-<name>;
      size: 20G        lowercase, at most 20), size, format (qcow2, the
      format: qcow2    default, or raw). Made beside its disk when the machine
                       is (or at the next up, added later), attached at every
                       up, kept across down, gone with remove, new and empty
                       after a reset onto the build. In its snapshots: a qcow2
                       one as a layer, as its disk; a raw one as a copy (a
                       clone on APFS, btrfs, XFS). Its size and format are
                       what they were when it was made
  volumes:            HOST:GUEST[:ro] (Compose's short syntax; or {source,
    - ~/src:/src:ro    target, read_only}): mounted at GUEST. HOST may be ~,
                       a variable of anfs path list (VARIABLE:
                       ${ANFS_DATA_SOURCES_HOME}/...; another is
                       refused), or end in /* (each directory in
                       it, at GUEST/<name>); in a pmm.yml a relative HOST is
                       from its directory. tart: under "/Volumes/My Shared
                       Files/<tag>", linked at GUEST after boot (a new
                       top-level path on macOS needs the image's
                       /etc/synthetic.conf). qemu (9p): a cloud image's
                       user gets the host user's uid at first boot, so
                       it writes them (pmm help user-data)
  ports: ["8080:80"]   host:guest, on 127.0.0.1; for a machine on no network
  networks: [lab]      the networks it is on (Linux, qemu), Compose's two
                       forms; the first is where ssh goes (pmm help networks)
    lab:               a host network, made with the machine if it is not
                       (in a pmm.yml: one of its networks:)
      ipv4_address: 10.20.0.11
                       optional: kept for it either way, and its name resolves
                       there
      mac_address: 52:54:00:..
                       optional: minted once and kept
  environment:         KEY: value (or - KEY=value): what its provision steps
                       see
  depends_on: [db]     a pmm.yml's machines that `up` starts first
  x-anything:          an extension: pmm ignores it
  user: admin          who `pmm shell` logs in as (default: the image's user);
                       on a cloud image, the account its seed makes
  user_data: |         its first boot, cloud-init's #cloud-config (a cloud
    #cloud-config      image's machines: pmm help user-data); a map, or a
    packages: [git]    file's path, too
  arch: arm64          default: the host's
  name: lgat-dev       a source's machine's name, instead of <source>-<name>
                       (pmm help machines); not in a pmm.yml
  gui: window          a screen at up: window (qemu's or tart's), vnc (qemu:
                       VNC on 127.0.0.1; tart: the guest's Screen Sharing,
                       vnc://<address>), or none, the default. `up --gui` /
                       `--vnc` for one run
  down:                how long `pmm down` waits, in seconds. timeout: the
    timeout: 300       guest's own shutdown (qemu: its poweroff over ssh,
    acpi_timeout: 120  60 unless set; tart: from inside, 120); acpi_timeout:
                       qemu's ACPI powerdown after it (30). Then it is
                       ended. A nested node or a NAS may need longer
  nested: true         virtualization of its own (qemu): it runs a hypervisor
                       (Proxmox, KVM). The host's CPU is passed through and up
                       refuses a host that cannot, saying why. Linux amd64:
                       kvm_intel's or kvm_amd's nested on
                       (/sys/module/kvm_*/parameters/nested). Linux arm64:
                       kvm-arm.mode=nested on the kernel's command line.
                       macOS: an M3 or later, macOS 15 and QEMU 11.1 (an M1
                       or M2 has none). Never an emulated (tcg) guest
  provision:           steps run in the machine after its first up
    - sh: setup.sh     (state.yml's provisioned:), and again by `pmm
                       apply` or `up --provision`: <provisioner>: <path>,
                       the path from the resource's directory (a
                       project's: its file's). A provisioner as an image's
                       step has it (pmm help provisioners), told
                       ANFS_PMM_MACHINE_NAME and ANFS_PMM_MACHINE_SOURCE (the
                       organisation that defines it, empty for a local or
                       a project's machine) too, ANFS_PMM_IMAGE_DIR being that
                       directory. An anfs step installs the machine's
                       organisation's sources in the guest, with the
                       tool's own (anfs/kernel, anfs/extensions)

Sizes: machines/sizes.yml in a source, a map of name to {cpus, memory, disk};
a higher-priority source wins by name. A setting is the first of: the
machine's own, its size's, the size its image names (image.yml machine.size),
then 2 cpus and 2048 MB. (profile: and profiles.yml were their names before
pmm 0.7: validate says so. Compose's profiles: is not a machine key.)
EOF
}

topic_networks() {
  cat <<'EOF'
Networks are not in sources: no network is portable. A host's are pmm's
config, ~/.config/anfs/tools/pmm/networks.yml ($_PMM_NETWORKS_FILE), a name each with
these settings, or made with `pmm network create` (`pmm network show`
prints its settings):

  kind: nat            nat (out through the host; nothing in but answers),
                       open (routed by the host both ways, with no firewall
                       rules of libvirt's: the host's routing and firewall
                       decide what passes, its DHCP and DNS too), isolated
                       (machines and the host only), bridged (onto a bridge
                       the host already has)
  subnet: 10.20.0.0/24 nat, open and isolated: required. The host is .1,
                       DHCP hands out the upper half, machines get the
                       lowest free address unless they name one
  interface: br0       bridged: the host's bridge. Addresses and names are the
                       LAN's
  domain: lab          optional: web1.lab as well as web1
  dns: false           nat, open and isolated, optional: libvirt's dnsmasq
                       stops answering DNS (it listens on the host address, .1,
                       port 53, by default) and keeps DHCP, so the host's
                       own DNS server can listen there, as a real site's.
                       DHCP then names dns_servers: as the DNS server
  dns_servers: [10.20.0.1]
                       with dns: false: an address or a list; default the
                       host address (where the host's DNS server listens;
                       without one there, machines on it resolve nothing)

A network's dns: can change after it is made: the next `pmm up` of a machine
on it (or `pmm network install`) defines it again in libvirt, keeping its
reservations and MACs, and restarts it, which deletes and remakes its bridge
and so drops the links of machines on it: it is done only when none of them
runs (else up warns, naming them: pmm down them, then pmm up), and only when
the setting changed. `pmm network validate` warns until then.

A network's kind can change between nat, open and isolated, only by `pmm
network install <network> -y` (a project's own too, by its name here,
<project>_<name>): it stops the machines on it that run, defines it again
(reservations and MACs kept), restarts it, and starts them again. `-n` plans
it; without -y it is refused, naming what would stop; up refuses, naming the
command, and validate warns. To or from bridged, or another subnet or domain:
pmm network remove, then install it again.

Networks are Linux's (libvirt) only: on macOS dns: is checked by validate
and nothing else.

A pmm.yml's top-level networks: are the project's own (the same settings),
made with its machines and named <project>_<name>; `external: true` (and
name:) names a host network instead (pmm help projects).

A machine's networks: can change after it is made: its next `pmm up` (or
`pmm install` with ANFS_PMM_INSTALL=create) adds and removes interfaces, moves an
address's reservation, and takes the resource's order, keeping each MAC it
had; it says what it changed, a line per interface. `pmm validate`
warns until then. Nothing is configured in the guest: it runs DHCP on every
interface, and gets the reserved address from it.

A machine with no networks has qemu's user-mode network: ssh and any ports:
are forwarded on 127.0.0.1 only. The host setup networks need is one package:
ppm install anfs/pmm-network.
EOF
}

topic_images() {
  cat <<'EOF'
An <image> is `name` or `source/name`, resolved like a machine: local
($_PMM_IMAGES_DIR), then the anfs sources in order.

images/<name>/ in a source, or in $_PMM_IMAGES_DIR (~/.config/anfs/tools/pmm/images).
A source's machines/images/ (where images were before pmm 0.15) is still read
for one release, with a warning: move it (git mv machines/images images). The directory
holds everything a build reads except pmm's finalize step (qemu); `pmm image
show` lists it, `pmm image create` starts one.

image.yml
  backend: qemu (default) | tart
  distro: debian | fedora | proxmox | macos (any name with installer:)
  arch: [arm64, amd64]
  iso: {<arch>: <id>}  (qemu, from an ISO) an id in the ISO catalog (`iso
                       catalog ls`), whose entry pins a sha256
  cloud_image: {<arch>: <id>}
                       (qemu, a distro's cloud image instead of an ISO) an id
                       in the same catalog, pinned the same way. No answer
                       file: the build is a copy of it, booted with a
                       NoCloud seed (pmm help user-data), and so is every
                       boot of a machine on it. debian-13 and fedora-44 are;
                       debian-13-netinst and fedora-44-netinst install from
                       the ISO (for exports and hardware)
  installer: <kind>    (qemu, with iso:) installed by an installer kind, not
                       an answer file (below)
  from: <image>        a qcow2 overlay on another image's build; resolves to
                       the same or a lower-priority source, like a dependency.
                       Its own name is the next layer down: an image built on
                       the one it overrides
  base: <oci image>    (tart)
  build: {cpus: 2, memory: 2048, disk: 20G}
                       what a build boots with, and the size of the image's
                       disk
  machine: {size: medium, min: {cpus: 2, memory: 4G, disk: 20G}}
                       the size its machines get, and their minimums
  user: {name: pmm, password_hash: <crypt>, authorized_keys: [...]}
  vars: {HOSTNAME: x, ...}
                       the answer file's ${VAR}s, all of them but what pmm
                       sets: USER FULLNAME PASSWORD_HASH KS_PASSWORD
                       SSH_PUBKEY IMAGE ARCH, and HOSTNAME (the image's name)
                       unless vars: sets it
  timeouts: {install: 3600, ssh: 600}

preseed.cfg | kickstart.ks | answer.toml
  the answer file a root image installs with (required from an ISO; a from:
  image, a cloud image and an installer: image have none). ${VAR} is substituted, $${VAR} is a literal ${VAR}, a name neither
  vars: nor pmm sets is an error

distro: proxmox (amd64 only)
  Proxmox VE from Proxmox's ISO: answer.toml (its automated installation)
  and pmm's first-boot script (the user, its key, sudo, qemu-guest-agent,
  vmbr0 to dhcp, the no-subscription repositories) are embedded in a derived
  ISO by proxmox-auto-install-assistant prepare-iso --fetch-from iso (natively
  when installed, else in a throwaway podman or docker container), cached in
  $ANFS_PMM_CACHE_HOME/proxmox/ by their hash, and booted as a CD (-no-reboot).
  answer.toml must have [first-boot] source = "from-iso". anfs/proxmox is one

installer: <kind>
  For an installer that reads no answer file (TrueNAS's, through its own
  API). The kind is an executable, the first of
  $ANFS_PMM_CONFIG_HOME/installers/<kind> (where a package stows one: it
  says so in meta.pmm.installers, ppm ls --all --meta pmm.installers; under
  a package root, ANFS_PACKAGE_ROOT, the root's .config/anfs/tools/pmm/installers
  after it) and ~/.local/lib/anfs/tools/pmm/installers/<kind>
  (pmm ships none), called in the image's directory like a provisioner:
    check        prints what the host lacks and fails; run by validate
    fingerprint  prints the files the install depends on (the kind's own
                 file to rebuild when it changes); in the build key with the
                 kind's name
    run          installs: pmm has booted the ISO as a CD on the empty disk
                 (-no-reboot, qemu's user-mode network); the kind ends the
                 VM (the guest's reboot or poweroff). Its output is
                 installer.log; the console's is install.log
  It is told ANFS_PMM_IMAGE_NAME _ARCH _BACKEND _DISTRO _DIR, and
    ANFS_INSTALL_KIND _DIR _ARCH   what is being installed
    ANFS_INSTALL_WORK              an empty directory for the call
    ANFS_INSTALL_VARS              image.yml's vars:, as a JSON file
    ANFS_INSTALL_STATE             $ANFS_PMM_STATE_HOME/installs/<image>/ (0700):
                                   what the install keeps (an admin
                                   password, 0600, never printed)
  and run also
    ANFS_INSTALL_QMP               the VM's QMP socket
    ANFS_INSTALL_SERIAL            the serial console's socket (its output
                                   is in ANFS_INSTALL_SERIAL_LOG too)
    ANFS_INSTALL_FORWARD           `$ANFS_INSTALL_FORWARD 8080` forwards a
                                   free 127.0.0.1 port to the guest's 8080
                                   and prints it
    ANFS_INSTALL_FIRMWARE          bios (amd64) or uefi (arm64)
    ANFS_INSTALL_TIMEOUT           timeouts.install
  pmm has no login in such an image: its build is the install (no ssh, no
  provision steps, which validate refuses, no finalize, user: ignored),
  nothing can be from: it, a machine run from it is not waited for and
  `pmm shell` has nothing to log in with, and its test.sh runs on the host
  with _ANFS_TEST_FORWARD, _QMP, _SERIAL, _SERIAL_LOG, _TIMEOUT
  (timeouts.ssh) and ANFS_INSTALL_STATE, against a throwaway boot

provision/*
  the steps, run in name order after the install, each by the provisioner its
  extension names (pmm help provisioners). A from: image runs its own only:
  its parent's are in the build it starts from
  10-base.sh           a script, run as root in the guest. It sees
                       ANFS_PMM_IMAGE_NAME, _ARCH, _BACKEND, _DISTRO, _USER,
                       _FILES and _SSH_PUBKEY
  50-toolkit.anfs      installs the anfs toolkit as the image's user. YAML:
                       sources: pushed (the guest clones them; the default) |
                       host (this machine's checkouts are copied in, at
                       <org>/<dir> as on the host, and anfs setup
                       --sources links them) | [lgat] (host, with these
                       organisations' sources) | {pushed: [lgat]},
                       repo: <url> (host: or a host source's id),
                       packages: [...], installer: <url>. The guest gets
                       anfs/kernel and anfs/extensions, and a machine's step the
                       organisation that defines it (ANFS_PMM_MACHINE_SOURCE)
                       unless sources: lists others; never the person's
                       own organisation

files/      copied to the guest for the steps ($ANFS_PMM_IMAGE_FILES)
test.sh     what `pmm image test` runs: the image's, else the nearest up its
            from: chain. As root in the guest; an installer image's on the
            host (installer: above)
README.md   what the image is for; never read by a build

Access: each root image gets its own ssh key (beside its builds, .key/), and a
machine made from it a copy of it in its own directory (ssh/);
the user's password is locked unless user.password_hash is set. An image from
an ISO has the key in it; a cloud image's is given by the seed at every boot
and taken out at the end of its build, so the image is generic.

Files: ISOs in $ANFS_CACHE_ISOS_HOME (~/.cache/anfs/isos, shared with other tools: `pmm
iso`), builds by their definition in the cache,
~/.cache/anfs/images/<org>/<name>/<arch>/ (anfs path show image), exports in
$ANFS_PMM_DATA_HOME/exports/.

Between hosts: `image export` writes the qcow2 (its from: chain in it), its
UEFI vars and a manifest (the build key, the resource key, checksums, the
root image's ssh key). `image import <file>` makes that this host's build,
refused unless this host's resource is the same (-f: imported stale).
`image push <image> <host>` and `image pull <image> <host>` do both over ssh
(rsync: resumable, compressed; host: the tailnet name), importing on the
receiving side; an imported build needs no parent built.
EOF
}

topic_provisioners() {
  cat <<'EOF'
A provisioner is an executable named for the extension of the steps it runs,
the first of $ANFS_PMM_CONFIG_HOME/provisioners/<ext> (yours, or what another
package stows there; under a package root, the root's after it) and
~/.local/lib/anfs/tools/pmm/provisioners/<ext> (pmm's own sh and anfs). A step nothing provides fails `image validate`. It is called with
a verb, in the image's directory:

  check               prints what is missing on the host and fails; nothing
                      printed is ready
  fingerprint <step>  prints, one per line, the files the step's result
                      depends on, the step first (a directory: the tree under
                      it). They are hashed into the build key; one that is
                      not there fails `image validate`
  run <step>          runs the step against the guest; its output is the
                      step's log, a non-zero exit fails the build

Every verb gets what is being built; run also gets the guest, as a way to run
something in it rather than an ssh session:

  ANFS_PMM_IMAGE_NAME _ARCH _BACKEND _DISTRO   what is being built
  ANFS_PMM_IMAGE_USER             the image's user
  ANFS_PMM_IMAGE_DIR              the resource directory
  ANFS_PMM_IMAGE_WORK_DIR             an empty directory for the call, deleted after
  ANFS_PMM_IMAGE_GUEST_EXEC       a command line that runs its arguments as root
                              in the guest, stdin passed through
  ANFS_PMM_IMAGE_GUEST_PUSH       a command line that copies a local path to an
                              absolute guest path, as root (a directory: its
                              contents)
  ANFS_PMM_IMAGE_GUEST_TRANSPORT  ssh, and with it ANFS_PMM_IMAGE_GUEST_HOST, _PORT,
                              _USER and _KEY, for one that brings its own
                              connection
  ANFS_PMM_IMAGE_FILES            where files/ is in the guest; empty with none
  ANFS_PMM_IMAGE_SSH_PUBKEY       the image's public key

pmm keeps the order, files/, the log and finalize.
EOF
}

topic_builds() {
  cat <<'EOF'
Every qemu build ends with pmm's finalize step (package caches, logs, ssh
host keys regenerated on first boot, machine-id); a tart build ends with a
reboot, and an installer image's with its install (pmm has no login in it).

Builds are cached by a hash of image.yml (but description:, machine:,
timeouts: and the arch, iso and cloud_image lists), the answer file (or the
installer kind and what its fingerprint names), what each step's
fingerprint names, files/, this arch's ISO's or cloud image's
sha256 and the parent's build;
`image build` is a no-op while that hash is unchanged.

A build a machine, a snapshot or another image's build is on is kept: `image
prune` leaves it, `image remove` refuses, and so does `image build -f`, which
would replace its disk.

A build writes the installer's output and each step's to its log; it prints
one line per step with its time. `pmm image build -v` shows the steps'
output.
EOF
}

topic_user_data() {
  cat <<'EOF'
user_data: is a machine's first boot, in cloud-init's terms (#cloud-config).
A machine on an image built from a distro's cloud image (debian-13,
fedora-44: image.yml cloud_image:) boots with a NoCloud seed pmm writes at
create (a CIDATA volume: meta-data, user-data, network-config), and
cloud-init runs it:

  machines:
    t1:
      image: debian-13
      user_data: |
        #cloud-config
        users:
          - name: tester
            sudo: ALL=(ALL) NOPASSWD:ALL     # a test machine's user only
            shell: /bin/bash
            ssh_authorized_keys: [ssh-ed25519 AAAA... me]
        packages: [git, jq]
        write_files:
          - path: /etc/motd
            content: a throwaway machine
        runcmd:
          - [touch, /var/tmp/first-boot]
        mounts:
          - [tmpfs, /scratch, tmpfs, "size=256m", "0", "0"]

The value is a string whose first line is #cloud-config, a YAML map (the same
keys), or a path to a file from the resource's directory (user_data:
user-data.yaml). A source's machine.yml with no user_data: reads a
user-data.yaml beside it. `pmm validate` checks it: YAML, the header, the
shape of users, packages, write_files, runcmd, bootcmd, mounts and
ssh_authorized_keys; a key pmm does not know cloud-init by is warned about
and passed on.

pmm's own login is added to it: its user (the machine's user:, else the
image's) is cloud-init's default user, with passwordless sudo and a locked
password, and the image's key is in ssh_authorized_keys (top-level keys of
yours go to that user too). meta-data's instance-id is the machine and its
build, and network-config is DHCP on every ethernet interface.

A machine with volumes: gives that user the host user's uid (users: uid,
and a bootcmd once per instance that usermods the user the build made), and
its gid when the guest has no group of that id: a 9p volume's files are the
host user's, so the user writes them. A uid another guest account has is
left, said in the boot's log; a uid: of your own for the user wins.

When it runs: at first boot only, as cloud-init does. `pmm reset <machine>`
onto the build makes a fresh disk and runs it again; `pmm reset <machine>
<snapshot>` does not (the snapshot's disk remembers the instance). `pmm
provision` reruns pmm's own provision: steps, never user_data. Changing
user_data changes nothing on a made machine until its reset.

A tart (macOS) machine has no cloud-init: at its first up pmm applies a
subset over ssh, as root through the stock image's account, in this order:
users (a name, or name, gecos, shell, groups (admin makes an admin; others
it joins when the guest has them), sudo, plain_text_passwd (else a random,
locked one), ssh_authorized_keys; each let in by ssh), write_files (path,
content, encoding b64, permissions, owner (root:wheel), append), packages
(with the guest's Homebrew, as its owner; none: skipped) and runcmd (lines
or argv, as root). pmm's login is the first of users:, given the image's key
and the document's top-level ssh_authorized_keys (its password and admin
are yours); with no users:, the image's user. Every other key is skipped,
and validate and up say which. The run's output: the machine's log
directory's user-data.log. When it runs is cloud-init's rule, as above.

Not here: images installed from an ISO (debian-13-netinst,
fedora-44-netinst): validate refuses user_data on them. The seed is in the
machine's directory (its seed/ and seed.iso).
What cloud-init did: pmm exec <machine> -- cloud-init status --long, or
pmm exec <machine> -- sudo cat /var/log/cloud-init-output.log.

`pmm exec <machine> -- <cmd>...` passes its argv as given (each word quoted
for the guest's shell), so an agent need not quote twice; `pmm shell
<machine> -- '<line>'` is a line the guest's shell parses.
EOF
}
