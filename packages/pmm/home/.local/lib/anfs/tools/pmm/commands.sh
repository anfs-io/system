#!/usr/bin/env bash
# pmm library: the commands, declared (lib/anfs/cli.sh). Usage lines, help, the check of what was
# typed and tab completion all come from here. Sourced by ~/.local/bin/pmm, and by the tests.

# its first kind's noun (machines): `cli_cmd "machine list"` is typed `pmm list`, the method
# pmm.machine.list (set before the declarations: lib/anfs/cli.sh)
CLI_NOUN=machine
cli_cmd "machine run" "Start a machine from an image

A machine from an image, started. No resource is written: its settings
are kept with its disk. The name is the image's, then <image>-2, <image>-3.
With --media and no image: a blank machine" \
  --opt "--name NAME: Its name" \
  --opt "--rm: Remove it when it is shut down" \
  --opt "--no-start: Make it and leave it stopped" \
  --opt "--size SIZE: A named size: small, medium, large, xlarge" \
  --opt "--cpus N: Virtual CPUs" --opt "--memory SIZE: 8G, 512M, or MB" \
  --opt "--disk SIZE: Grow its disk to this (a blank machine: its size)" --opt "--volume VOLUME...: Mount a directory: HOST:GUEST[:ro]" \
  --opt "-p --publish PORT...: Forward a port: host:guest" \
  --opt "--media MEDIA...: An ISO or disk image to boot from when its disk does not: a file, or an ISO's id. With no image: a blank machine" \
  --opt "--user USER: Who shell logs in as" \
  --opt "--gui: Give it a screen: a window, or VNC on 127.0.0.1 where the host has none" \
  --opt "--vnc: Give it a screen over VNC" \
  --opt "--arch ARCH: Of that architecture" \
  --opt "-n --dry-run: Print the plan: the machine, its build, the start" \
  --arg "[image]" --changes
cli_cmd "machine up" "Start machines: a defined one is made first if it is not yet

Start machines: a defined one is made first if it is not yet. In a
project (a pmm.yml here or above, or -f), none named is all of its
machines, each after its depends_on:. A machine's provision: steps run
after its first up; --provision
runs them again. Its gui: (window, vnc) is the screen unless --gui or --vnc
says otherwise" \
  --opt "--console: Attach to its console" \
  --opt "--gui: Give it a screen: a window, or VNC on 127.0.0.1 where the host has none" \
  --opt "--vnc: Give it a screen over VNC (tart: the guest's Screen Sharing)" \
  --opt "--provision: Run its provision: steps again" \
  --opt "--media MEDIA...: For this run, boot from an ISO or disk image first: a file, or an ISO's id" \
  --opt "--volume VOLUME...: For this run, mount a directory: HOST:GUEST[:ro]" \
  --opt "-p --publish PORT...: For this run, forward a port: host:guest" \
  --opt "-n --dry-run: Print the plan: each machine made and started" \
  --arg "[machine...]" --changes
cli_cmd "machine down" "Shut machines down (guest poweroff, then QMP, then kill)" \
  --opt "-n --dry-run: Print the plan: each machine stopped; change nothing" --arg "[machine...]" --changes
cli_cmd "machine apply" "Run a running machine's provision: steps again" \
  --opt "-n --dry-run: Print the plan: each machine's steps; change nothing" --arg "[machine...]" --changes
cli_cmd "machine shell" "Log in to a running machine

Log in to a running machine; with -- <cmd>... it runs a command line,
which the guest's shell parses (as ssh does). Other options go on to
ssh" \
  --passthrough --opt "-u --user USER: As that user" --arg "machine" --arg "[cmd...]"
cli_cmd "machine exec" "Run a command in a running machine: <machine> -- <cmd>...

Run a command in a running machine: <machine> -- <cmd>... Its argv
is passed as given: no word is parsed again by the guest's shell (a
shell line: exec <machine> -- sh -c '...')" \
  --passthrough --opt "-u --user USER: As that user" --arg "machine" --arg "cmd..."
cli_cmd "machine logs" "What a machine's last up logged

What the machine's last up logged, kept after it stops. qemu: the guest's
serial console (boot, kernel, what the guest writes there). tart has no
serial console: on tart it is pmm's own log of the run (what tart run
printed). Not the guest's journal: pmm exec <machine> -- journalctl" \
  --opt "-f --follow: Keep following" --opt "-n --lines N: The last N lines" \
  --opt "--provision: The provision steps' log instead" --arg "machine" \
  --example "pmm logs web1 -f" --example "pmm logs --provision web1" --result text --grant-write-if follow
cli_cmd "machine ps" "Running machines: MACHINE ARCH BACKEND PID SSH FROM

Running machines: MACHINE ARCH BACKEND PID SSH FROM. In a project, its
own; -a, every one" --opt "-a --all: Every machine, in a project too" \
  --table "MACHINE:name ARCH:arch BACKEND:backend PID:pid SSH:ssh FROM:from"
cli_cmd "machine list" "Every machine, defined, made or running

Every machine, defined, made or running: MACHINE NAME STATUS IMAGE
ADDRESS FROM. MACHINE is the resource (source/name), NAME the machine
it makes: a source's is <source>-<name> (lgat/solana is lgat-solana)
unless its machine.yml sets name:. FROM is source/<org>, local, or a
project's pmm.yml. In a
project, its own machines; -a, every one, the project's first. A
project's machine whose file is gone, moved or no longer has it is
orphan: pmm remove <project>/<name> removes it; renamed is one made
under the project's old name, which its pmm up adopts" \
  --opt "-a --all: Every machine, in a project too" \
  --table "MACHINE:machine NAME:name STATUS:status IMAGE:image ADDRESS:address FROM:from"
cli_cmd "machine show" "Settings, the build it is on, snapshots" --arg "machine"
cli_cmd "machine reset" "Recreate the machine from a snapshot, or onto its image's current build

Recreate the machine from a snapshot, or onto its image's current build.
Onto the build it is a fresh disk, and its user_data runs again at its
first boot; from a snapshot it does not (pmm help user-data). --all
<snapshot>: every machine of the project (pmm.yml) from that snapshot,
which each must have; the running ones are stopped together and started
again in depends_on order" \
  --opt "-y --yes: Do not ask before replacing its disk" \
  --opt "-a --all: Every machine of the project, from the snapshot named" \
  --opt "-n --dry-run: Print the plan: each disk replaced, stops and starts" \
  --arg "[machine]" --arg "[snapshot]" --example "pmm reset --all installed" --changes
cli_cmd "machine remove" "Stop and delete machines and their snapshots; a resource is kept

Stop and delete each machine: its disk, its snapshots, its run and log
directories, its address reservations (tart: its VMs); a project's own
network goes with the last of its machines on it. The resource that
defines it is kept. -n prints the plan and changes nothing; without -y
the plan comes before the question." --changes \
  --opt "-n --dry-run: Print the plan: what each machine loses, the networks that go; change nothing" \
  --opt "-y --yes: Do not ask before deleting" --arg "machine..." \
  --example "pmm rm -n web1  # what would go"
cli_cmd "machine path" "Print a machine's directory; none: the machines' directory" --arg "[machine]" --result text
cli_cmd "machine cd" "Go to a machine's directory; none: the machines' directory" --arg "[machine]" --example "pmm cd web"
# The validate group's (cli_standard; the rules: validate.sh, image-validate.sh, network.sh): its
# kinds machine and image, and network, pmm's config (networks.yml), no kind of the register
CLI_VALIDATE_KINDS="machine image network"
CLI_VALIDATE_HELP[machine]="Machines against their rules: machine.yml or a pmm.yml; up runs it first

Each machine named (a name, <org>/<name>, a project's, or a checkout's
by its directory: /, ., ~), or every one (in a project: its pmm.yml and
its machines): the settings' shapes, names, keys, sizes, the image,
media, disks, volumes, provision steps, user_data, networks. up, run and
install run it first and refuse on a fail."
CLI_VALIDATE_ARG[machine]="[machine...]"
CLI_VALIDATE_EXAMPLES[machine]="pmm validate  # every machine
pmm validate lgat-solana
pmm validate ./machines/web --json  # a checkout's machine"
CLI_VALIDATE_HELP[image]="Images against their rules: image.yml, from:, the ISO (build runs it)

Each image named (a name, <org>/<name>, or a checkout's by its
directory: /, ., ~), or every one: image.yml, its from: chain, its root
(an ISO or cloud image a release of iso's catalog with a pinned sha256,
an answer file that renders, an installer), its provision steps and
build:. image build runs it first and refuses on a fail."
CLI_VALIDATE_ARG[image]="[image...]"
CLI_VALIDATE_EXAMPLES[image]="pmm image validate debian-13
pmm image validate ./images/router --json  # a checkout's image"
CLI_VALIDATE_HELP[network]="Networks against their rules: networks.yml's (pmm's config)

Each network named, or every one networks.yml defines: its kind,
subnet (no other network's), interface, domain and dns. network install
runs it first and refuses on a fail."
CLI_VALIDATE_ARG[network]="[network...]"
CLI_VALIDATE_EXAMPLES[network]="pmm network validate lab"
cli_cmd init "Write a starter pmm.yml here: one machine, the other keys commented" \
  --opt "--name NAME: The machine's name (default: the image's)" --arg "[image]" \
  --opt "-n --dry-run: Print the file it would write; change nothing" --changes
cli_group snapshot "Saved copies of a machine's disk"
cli_cmd "snapshot list" "A machine's snapshots: SNAPSHOT BUILD

A machine's snapshots: SNAPSHOT BUILD. --all, the project's: SNAPSHOT MACHINES
MISSING, which of its machines have each snapshot and which do not" \
  --opt "-a --all: The project's machines (pmm.yml)" --arg "[machine]" \
  --table "SNAPSHOT:name BUILD:build"
cli_cmd "snapshot create" "Save the machine's disk

Save the machine's disk; with no name, named for the time. A running
qemu machine is paused for it, a moment, not restarted: the disk is
saved as a power cut would leave it. --stop shuts it down for it and
starts it again (a clean disk); a tart machine always is. --all [name]:
every machine of the project (pmm.yml) at the same instant; with
--stop, or a machine that cannot be paused, they are stopped together
and started again in depends_on order" \
  --opt "-y --yes: Do not ask before replacing a snapshot of that name" \
  --opt "-a --all: Every machine of the project; the one argument is the snapshot's name" \
  --opt "--stop: Shut the machines down for it, and start them again" \
  --opt "-n --dry-run: Print the plan: each disk saved, paused or stopped" \
  --arg "[machine]" --arg "[snapshot]" --example "pmm snapshot create --all installed" --changes
cli_cmd "snapshot remove" "Delete a snapshot" --opt "-y --yes: Do not ask before deleting" \
  --opt "-n --dry-run: Print the plan: the snapshot, its layer; change nothing" --arg "machine" --arg "snapshot" --changes
cli_group image "What machines run from: resources and their builds"
cli_cmd "image list" "Images, a row per built arch: IMAGE STATUS ARCH BUILT HELD

Images, a row per built arch: IMAGE STATUS ARCH BUILT HELD. KEY, DISK,
BACKEND, USER, SSHKEY and TESTED are --columns or --json only." \
  --example "pmm image ls --status=stale" --example "pmm image ls --columns=image,arch,key,disk" \
  --table "IMAGE:image STATUS:status ARCH:arch BUILT:built HELD:held[] :key :disk :backend :user :sshkey :tested"
cli_cmd "image show" "Resource, its from: chain, the files a build reads, its builds" --arg "image"
cli_cmd "image create" "A new image resource: a child or a copy of one

A new resource, in \$_PMM_IMAGES_DIR: a child of an image (--from), or
a copy of one to change, which is how a root image is started (--copy).
With --source, --commit commits it there" \
  --opt "--from IMAGE: Built on that image" --opt "--copy IMAGE: A copy of that image's directory" \
  --opt "--source SOURCE: In that source's images/ instead" --arg "name" --writes-source
cli_cmd "image build" "Build an image (and its from: parents) unless the build is current" \
  --opt "-f --force: Rebuild" --opt "-v --verbose: Show the steps' output" \
  --opt "--arch ARCH: For that architecture" --opt "--console: Show the installer's console" \
  --opt "--test: Run test.sh on the result" \
  --opt "-n --dry-run: Print the plan: each image and parent built or not, why" \
  --organization "organization: Whose build a local image's is (default: ANFS_SPACE's, else your own)" \
  --arg "image..." --changes
cli_cmd "image test" "Boot a throwaway copy of the build and run the image's test.sh" \
  --opt "--arch ARCH: Of that architecture" --arg "image"
cli_cmd "image export" "Write the build as one standalone qcow2 and its manifest" \
  --opt "-c --compress: Compressed" --opt "-o --output FILE: There (default: \$ANFS_PMM_DATA_HOME/exports/<image>-<arch>-<key>.qcow2)" \
  --opt "--arch ARCH: Of that architecture" \
  --opt "-y --yes: Do not ask before overwriting an -o file that exists" --arg "image"
cli_cmd "image import" "Make an export this machine's build of its image

Make an export (a qcow2 and the manifest export writes beside it) this
host's current build of its image, verified: the checksums, and the
resource key, which must be this host's resource's (the whole from:
chain), else it is refused. machines run from it; its parents need no
build here" \
  --opt "-f --force: Import it though the resource here differs: stale, built again at a machine's up" \
  --opt "-n --dry-run: Check the manifest and say what it would do; change nothing" \
  --opt "--name NAME: As that image (its resource here must be the one the build is of)" \
  --opt "--arch ARCH: Refuse unless the build is of that architecture" \
  --opt "--move: Move the files rather than copy them (push and pull do)" \
  --opt "--from FROM: Where it came from, for its record" \
  --opt "--inbox: Print the directory push copies into, and make it" --arg "[file]" \
  --example "pmm image import ~/Downloads/solana-dev-arm64-0123456789abcdef.qcow2" --changes
cli_cmd "image push" "Copy a build to another host, a build there too

Export the build (compressed; an export of it already there is used), copy
it to the host over ssh (rsync: resumable, compressed) and import it
there. A host is an ssh host: the tailnet name. s3:// and oci:// are
later transports" \
  --opt "-n --dry-run: Say what it would do; change nothing" \
  --opt "--arch ARCH: Of that architecture" --arg "image" --arg "host" \
  --example "pmm image push solana-dev mbp2" --changes
cli_cmd "image pull" "Copy another host's build here, a build here too

Export the image's build on the host, copy it here over ssh (rsync:
resumable, compressed) and import it" \
  --opt "-n --dry-run: Say what it would do; change nothing" \
  --opt "--arch ARCH: Of that architecture" --arg "image" --arg "host" \
  --example "pmm image pull solana-dev sapphire" --changes
cli_cmd "image remove" "Delete every build of the image; the resource is kept" \
  --opt "-y --yes: Do not ask before deleting" --opt "-f --force: Even if other builds or machines are on it" \
  --opt "-n --dry-run: Print the plan: each build that goes; change nothing" --arg "image..." --changes
cli_cmd "image prune" "Delete superseded builds nothing is on" --opt "-y --yes: Do not ask before deleting" \
  --opt "-n --dry-run: Print the plan: each disk, record, workspace that goes" --changes
cli_cmd "image path" "Print an image's directory; none: the images' directory" \
  --opt "--disk: The built disk instead" --opt "--arch ARCH: Of that architecture" --arg "[image]" --result text
cli_cmd "image cd" "Go to an image's directory; none: the images' directory" --arg "[image]" --example "pmm image cd debian-13"
cli_group network "Networks machines are on: names, fixed addresses, bridges (Linux)"
cli_cmd "network list" "Networks: NETWORK STATUS KIND SUBNET MACHINES" \
  --table "NETWORK:network STATUS:status KIND:kind SUBNET:subnet MACHINES:machines"
cli_cmd "network create" "Make a network now; recorded with pmm's data, not in networks.yml" --host \
  --opt "--kind KIND: nat, open, isolated or bridged" --opt "--subnet CIDR: For nat, open and isolated: 10.20.0.0/24" \
  --opt "--interface BRIDGE: For bridged: a bridge the host has" \
  --opt "--domain DOMAIN: Names resolve under it: web1.lab" \
  --opt "-n --dry-run: Print the plan: the libvirt network, bridge, record" --arg "network" --changes
cli_cmd "network show" "Settings, bridge, addresses, the machines on it" --arg "network"
cli_cmd "network path" "Print the file a host's networks are in (networks.yml)" --arg "network" --result text --file
cli_cmd "network install" "Make the host's networks from networks.yml

Make the host's networks from ~/.config/anfs/tools/pmm/networks.yml, and give
an installed one (a project's own too) what its definition says. A machine's
networks are made with it; a project's own with its machines, or here before
any of them, by its name (<project>_<name>) where its pmm.yml is. A change of
kind (nat, open, isolated) stops the machines on the network that run,
defines it again and restarts it, then starts them again: -n plans it, -y
does it; without -y it is refused" --host \
  --opt "-y --yes: Change an installed network's kind, stopping what runs on it" \
  --opt "-n --dry-run: Print the plan: each network made, kept or changed; change nothing" --arg "network..." \
  --example "pmm network install -n pve_mgmt" --changes
cli_cmd "network remove" "Take networks away

Take networks away; refused while machines are on one. networks.yml
is kept" --host --opt "-y --yes: Do not ask before taking them away" \
  --opt "-n --dry-run: Print the plan: each network stopped and forgotten" --arg "network..." --changes
cli_cmd "machine install" "Create and start machines

Create and start machines; source/ is everything that source defines:
its images are built, then its machines (\`anfs
install\` uses this). ANFS_PMM_INSTALL=create starts nothing, ANFS_PMM_INSTALL=validate
only validates" --opt "-y --yes: Do not ask before installing a whole source/" \
  --opt "-n --dry-run: Print the plan: each image built, machine made, started" \
  --organization "organization: Whose machine a local one is (default: ANFS_SPACE's, else your own)" \
  --arg "machine-spec..." --changes
cli_cmd implode "Stop every machine and delete everything pmm created

Stop every machine and delete everything pmm created: machines, builds, networks.
-n prints what goes and changes nothing" --host --opt "-n --dry-run: Print what goes; change nothing" \
  --opt "-y --yes: Do not ask before imploding" --changes
anfs_config_declare
cli_standard
