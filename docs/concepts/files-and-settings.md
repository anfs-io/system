# Files and settings

So you want to know what anfs has put on your machine, or you want to change how one of its tools
behaves: a longer timeout, another port, a switch turned off. By the end of this page you will
know where each kind of file goes, what is written outside those places and by which package,
and how a tool's settings are read, changed and checked. Every tool works the same way, so once
you know it for one, you know it for all.

## Each kind of file in its place

anfs follows the XDG layout, on macOS as on Linux (on macOS too it uses `~/.config`, never
`~/Library/Application Support`). What a file is decides where it goes, and each tool keeps to a
directory of its own name in each place:

| Kind | Where | Holds | Examples |
| --- | --- | --- | --- |
| config | `~/.config/anfs/tools/<tool>/` | only what you declare, by hand or with a command you run to set or add something | `anfs.local.env`, `machine.yml` (your organisations), pcm's `containers/` |
| state | `~/.local/state/anfs/tools/<tool>/` | what a tool recorded about what it did | install records, the event log, a machine's run, the run logs (`anfs logs`) |
| data | `~/.local/share/anfs/tools/<tool>/` | content a tool manages, its own | a service's binaries, the ui's bundle |
| cache | `~/.cache/anfs/tools/<tool>/` | what can be rebuilt | ISOs, compose overrides, when each source was last pulled |
| runtime | Linux: `$XDG_RUNTIME_DIR`; macOS: `/tmp` | sockets and temp files, short-lived | pmm's sockets (`/run/user/<uid>/pmm`, `/tmp/pmm-<uid>`) |

Installing something, or running it, never writes into a config directory: what a command
learns as it runs is state. A secret a tool fetches for you (a tunnel's token, a database's
generated password) is state too, readable only by you (0600, in a 0700 directory).

## What your organisations run, and what they publish

What an organisation publishes, its sources, is cloned in `~/.local/share/anfs/sources/<org>/<label>`.
What it runs on this machine is in its own directory, `~/.local/share/anfs/organizations/<org>/`,
a directory per kind it uses, made as it needs them:

```
~/.local/share/anfs/organizations/<org>/
  spaces/                 its root space; its child spaces inside (anfs/technical: spaces/technical)
  jobs/<job>/             its jobs: each a piece of work in its own git worktrees, its test VMs in machines/
  machines/<name>/        a machine's disks, record and key, its snapshots in snapshots/
  containers/<name>/      a container's data, volumes/<volume>, and the definition it runs (anfs/postgres)
```

`cd` into an organisation and everything it runs is in view; nothing of two organisations can
clash, and an organisation is backed up or moved as one directory. A job is in its space's
organisation; its name and its number (its ports) are the machine's. Its scratch (what it throws
away) is in `~/.cache/anfs/organizations/<org>/jobs/<job>/scratch`, so ending the job removes it
with its test VMs. Built images are rebuildable, used by every organisation's machines, so they are
the cache's, by the definition they were built from: `~/.cache/anfs/images/<org>/<name>/<arch>`. A
tool's own directory (`tools/<tool>`) holds the tool's own files only; `anfs validate` says if a
resource was left there, and `anfs migrate` moved what an older layout kept there.

One file says where each of these goes, the **paths register** (`anfs path list`: each activity,
its directory, and where that was set). `anfs path show <activity>` prints one (`anfs path show
space anfs/technical`, `anfs path show scratch --job navy -p` makes it). To keep one on another
disk, move its root: `anfs path update cache.images=/Volumes/fast/images` moves the content, writes
`paths:` in your `machine.yml`, makes the links and git worktrees that named the old place name the
new one, and installs each space again; `anfs path update cache.images=` moves it back. It refuses a
place that is not empty. The environment's `ANFS_CACHE_IMAGES_HOME` (one per root) wins over both.

## Where the packages' files go

ppm, which installs packages, puts their files under one directory laid out like a home
(`.local/bin`, `.local/lib`, `.config`, `.local/state/anfs/tools/ppm` for what is installed). On a new
machine `anfs setup` makes it `~/.local/share/anfs/extensions` and records that in
`anfs.local.env` (`ANFS_PACKAGE_ROOT`); `anfs shell init` puts its `.local/bin` on your path.
The `anfs` and `ppm` commands themselves come from Homebrew (`/opt/homebrew` on a Mac,
`/home/linuxbrew/.linuxbrew` on Linux).

## What is written outside these places

A few programs read files only from their own place, so anfs writes there. Each file comes from
one package, which takes it back when it is removed (under the packages' directory, the file
itself stays there and the program's place gets a link to it); `anfs implode` takes them all.

| Where | What | By |
| --- | --- | --- |
| `~/Library/LaunchAgents/io.anfs.*.plist` (macOS), `~/.config/systemd/user/` (Linux) | the services' units: the toolkit API's socket, the bus, anfsd | anfs/core, anfs/nats, anfs/anfsd |
| `~/.ssh/known_hosts` | GitHub's published host keys, when github.com is not there yet | `anfs setup` |
| `~/.ssh/config` | one line, `Include config.d/*.conf`; nothing else in it is touched | anfs/ssh |
| `~/.ssh/config.d/05-pmm.conf` | a fixed file that includes pmm's state, so `ssh <machine>` works | anfs/pmm |
| `~/.config/containers/containers.conf.d/50-anfs.conf` | podman's settings for anfs (Linux) | anfs/podman |
| `~/.agents/skills/`, a harness's own folder (`~/.claude/skills`) | your agents' skills, linked | psm |

Podman's machine, which `pcm up` starts on macOS, keeps its files where podman puts them. One
rc file is written, by the installer only: anfs's line, `eval "$(anfs shell init <shell>)"`, at
the end of your login shell's rc (`~/.zshrc`, `~/.bashrc`; bash's login file sourcing
`~/.bashrc` when it did not), in a block marked `# >>> anfs >>>`; and anfs's PATH alone (`anfs
shell path`'s directories, no shell start) at the top of the file a non-interactive shell reads
(`~/.zshenv`; bash's `~/.bashrc`, above a distro's interactive-only guard, and its login file), in
a block marked `# >>> anfs path >>>`, so `ssh <host> <command>` finds the tools. Both are recorded
so `anfs implode --all` takes out exactly those, each file left as it was (`install.sh
--no-modify-rc`: nothing written). Nothing else of your shell is written unless you opt into
anfs's own (`install.sh --shell`: your login shell's package, which keeps your files aside as
`<file>.pre-anfs`).

## A tool's settings: two files and the environment

Each tool's settings are `NAME=value` lines in two files in its config directory:

- **`<tool>.env`**, shipped by the tool's package: every setting the tool reads, each with a
  comment saying what it does. A commented line, `#ANFS_PCM_HEALTH_TIMEOUT=120`, is the built-in
  default; an active one is a value the package sets. It is linked from the package, so never
  edit it; with the packages' directory it is at
  `~/.local/share/anfs/extensions/.config/anfs/tools/<tool>/<tool>.env`.
- **`<tool>.local.env`**, beside it in `~/.config/anfs/tools/<tool>/`: this machine's values. It is yours:
  nothing writes it but you and `<tool> config set`.

anfs's own, shared by every tool (`ANFS_*`, and the Homebrew switches every tool runs brew with),
are `~/.config/anfs/anfs.env` and `anfs.local.env`. The first that sets a name wins: the
environment, then `<tool>.local.env`, then `<tool>.env`, then the default. So
`ANFS_PCM_HEALTH_TIMEOUT=300 pcm up grafana` does what it says, for that run only.

The files are read, never run as shell: a value is taken as written, one pair of quotes
stripped. The one expansion is a leading `~`: `~/mnt` becomes your home's `mnt`; `$HOME/mnt`
stays as it is. Each setting is declared: a tool's settings are exactly the names its shipped
file has a line for. A secret is never a setting: it comes from the environment or from the
command `ANFS_SECRETS_CMD` names. If your own repository ships its own `<tool>.env` (a layer of
the package), it replaces the shipped one whole; the names it leaves out are still the tool's,
and `config list` says on stderr which they are. A space's settings, in its `space.yml`, are
another thing: see [Spaces](spaces.md).

## Reading and changing them

Every tool that ships a `<tool>.env` has the same `config` commands, for its own settings only;
`anfs config` is anfs's own.

| Command | Does |
| --- | --- |
| `pcm config list` | every setting, its value, and FROM: `env`, `local`, `shipped` or `default` |
| `anfs config list --all` | anfs's and every installed tool's, with a TOOL column |
| `pcm config show ANFS_PCM_HEALTH_TIMEOUT` | the value alone; exit 1 when it has none |
| `pcm config set ANFS_PCM_HEALTH_TIMEOUT=300` | writes `pcm.local.env`, and warns when the environment sets the name too (it wins) |
| `pcm config remove ANFS_PCM_HEALTH_TIMEOUT` | takes the line out of `pcm.local.env`, never the shipped file |

`set` and `show` refuse a name the tool does not declare. `anfs config validate` (and each
tool's `<tool> config validate`) warns about a name in the local file or the environment that
the tool does not declare, a typo or a setting gone, and about a setting the environment
overrides; it never prints a value. `anfs validate` runs it for every installed tool. What
each setting does is in its line's comment (`config list` shows where the file is); each tool's
commands are in its README ([Reference](../reference/README.md) lists them), anfs's own in
[core's README](../../packages/core/README.md).

## Moving a tool's directories

Every tool on the toolkit's library takes its four directories from the environment:
`ANFS_<TOOL>_CONFIG_HOME`, `_DATA_HOME`, `_STATE_HOME` and `_CACHE_HOME` (with `ANFS_PCM_CONFIG_HOME=/tmp/try`,
pcm's `pcm.local.env` is `/tmp/try/pcm.local.env`). The `XDG_*` variables move every tool at
once. These come from the environment only: a settings file that names one has the line ignored,
with a warning. The services see the `XDG_*` homes as they were when their packages were
installed, and no tool's own `*_HOME`.
