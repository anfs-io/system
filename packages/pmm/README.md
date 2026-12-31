# pmm — the machine manager

Virtual machines built from images, the way instances run from an AMI: an image is built once, and
any number of machines run from its build. Linux guests run on qemu (KVM on Linux, HVF on macOS);
macOS guests run on tart, on Apple silicon. Machines and images are resources in your sources
(`machines/`, `images/`), or a directory's own `pmm.yml`, as Compose's services are.

```bash
pmm image build debian-13        # build an image (and its from: parents) unless it is current
pmm run debian-13                # a machine from it, started: debian-13, then debian-13-2, ...
pmm shell debian-13              # log in; pmm exec <machine> -- <argv> runs one command
pmm snapshot create debian-13 s1 # save its disk (a layer: nothing is copied)
pmm reset -y debian-13 s1        # back to it, in seconds
pmm remove -y debian-13
```

`pmm help` lists the commands; `pmm help <topic>` is the reference for each idea below, and `pmm
<command> -h` for each command.

## Machines

A machine is **defined** (a resource: `machines/<name>/machine.yml` in a source, or an entry of a
project's `pmm.yml`) or was **run** from an image (`pmm run`: its settings are the command line's,
kept with its disk). `pmm up <machine>` makes a defined one the first time and starts it; `pmm
list` shows every machine, defined, made or running, and `pmm show` one's settings, the build it is
on and its snapshots (`pmm help machines`).

A machine stays on the build it was made from until `pmm reset <machine>` moves it onto the
image's current build (a fresh disk). Its settings (`pmm help resource`): `image`, `size` or `cpus`,
`memory`, `disk`, `volumes` (a host directory in the guest), `ports`, `networks`, `depends_on`,
`user`, `gui`, `down` (how long `pmm down` waits), `provision:` (steps run after its first up,
again with `pmm apply`) and `user_data` (its first boot, below).

`pmm down` asks the guest to shut down (qemu: a poweroff over ssh; tart: from inside), then qemu's
ACPI powerdown, then ends it. A machine that needs longer to stop cleanly (a nested Proxmox node,
a NAS) says so in its machine.yml, in seconds: `down: {timeout: 300, acpi_timeout: 120}`
(unset: 60 and 30 on qemu, 120 on tart).

The pid pmm records for a running machine is trusted only while it is the machine's own process:
qemu (`qemu-system-*`, its QMP socket in its arguments) or tart (`tart run` of its VM), recorded
since this host booted (`sysctl kern.boottime` on macOS, `btime` in Linux's `/proc/stat`). Any
other pid (the host rebooted and the number is another process's) is a stale record: removed, the
machine read as stopped, and nothing signalled.

## Projects

A directory with a `pmm.yml` is a project, in Compose's shape: `machines:` as Compose's
`services:`, each with a machine.yml's keys, and the project's own `networks:`. `pmm init` writes a
starter; in the directory, `pmm up` with no machine starts them all, each after its `depends_on:`.
A project's machine is `<project>/<name>` elsewhere (`pmm help projects`).

```yaml
name: lab
machines:
  db:  {image: debian-13, networks: [back]}
  web: {image: debian-13, networks: [back], depends_on: [db], ports: ["8080:80"]}
networks:
  back: {kind: isolated, subnet: 10.30.0.0/24}
```

## Images and builds

An image is a directory (`pmm help images`): `image.yml`, its root (a distro's cloud image, an ISO
and its answer file, or tart's OCI base for macOS), steps and `files/`, and a `test.sh` that `pmm
image test` runs in a throwaway copy. `from: <image>` builds on another image's build. A build is
cached by a key over everything it reads: `pmm image build` is a no-op while the key is unchanged,
and `pmm image list` says `stale` when the resource changed (`pmm help builds`). A build moves
between hosts with `pmm image export`/`import` or `push`/`pull`. The `pmm-images` skill is how an
agent writes one.

## A machine's first boot: user_data

`user_data:` is cloud-init's `#cloud-config`: users, keys, packages, files, commands. A machine on
a cloud image boots with a NoCloud seed pmm writes (cloud-init runs it); a macOS machine has no
cloud-init, and pmm applies a subset over ssh at its first up (users, ssh_authorized_keys,
write_files, packages, runcmd). It runs once: a reset onto the build runs it again, a snapshot's
reset does not (`pmm help user-data`).

## Snapshots

`pmm snapshot create <machine> [name]` saves the disk as a layer (qcow2's copy-on-write, or a
tart clone: nothing is copied), `pmm reset <machine> <snapshot>` goes back to it, `pmm snapshot
list` and `remove` keep them; no chain of layers is ever broken. A running machine is stopped for
it and started again (`ANFS_PMM_SNAPSHOT_LIVE=1` snapshots a qemu one running). `--all` takes every
machine of a project at once.

## Networks

On Linux a machine can be on networks (`networks.yml`), with fixed addresses (`pmm help
networks`; the `pmm-network` package installs what a host needs). On macOS a qemu machine
forwards ports, and a tart one has tart's own address.

| Kind | libvirt | What passes |
| --- | --- | --- |
| `nat` | `<forward mode='nat'/>` | out through the host's address; nothing in but answers |
| `open` | `<forward mode='open'/>` | routed by the host both ways; libvirt adds no firewall rules, so the host's routing and firewall decide (its DHCP and DNS too) |
| `isolated` | no `<forward>` | the machines and the host only |
| `bridged` | none: a bridge the host has | the LAN's: its addresses and names |

A project's own network is made with its first machine on it, or before any, by `pmm network
install <project>_<name>` where its pmm.yml is: the host's firewall rules for it can load first.
An installed network's kind changes between `nat`, `open` and `isolated` with `pmm network
install <network> -y`: the machines on it that run are stopped, the network is defined again
(its reservations kept) and restarted, and they are started again. `-n` prints that plan; without
`-y` it is refused, naming what would stop.

## Where it keeps things

| What | Where |
| --- | --- |
| a local machine or image | `~/.config/anfs/tools/pmm/machines/`, `~/.config/anfs/tools/pmm/images/` (a source's are in its clone) |
| a machine's disk and record | in the organisation that runs it (anfs-384f5): `~/.local/share/anfs/organizations/<org>/machines/<name>/` (`state.yml`, its key in `ssh/`, its snapshots in `snapshots/`); a job's test VM's in the job, `organizations/<org>/jobs/<job>/machines/<project>/<name>/` |
| builds and their keys | by their definition, in the cache: `~/.cache/anfs/images/<org>/<name>/<arch>/`, the root image's key in `~/.cache/anfs/images/<org>/<name>/.key/` |
| a running machine | `~/.local/state/anfs/tools/pmm/run/<name>/`, its logs in `logs/` (`pmm logs`) |
| a macOS guest | tart's own store, as `pmm-<name>` (a build: `pmm-image-<name>-<key>`) |
| settings | `~/.config/anfs/tools/pmm/pmm.env` (`pmm config list`) |

`ssh <machine>` works for running machines (`~/.ssh/config.d/05-pmm.conf`). `pmm implode` stops
every machine and deletes everything pmm made.
