# anfs — Agent Native Full Stack

anfs makes a machine reproducible from git repositories you control — not just its dotfiles and
tools, but its services, its agents' skills and its working spaces. It is a small toolkit of bash
tools that share one idea of where things come from:

| Tool | Reads | Does |
| --- | --- | --- |
| `ppm` | `packages/` | software and dotfiles: a manifest of what a package needs, files symlinked into place, one relative link per file |
| [`pcm`](packages/pcm/README.md) | `containers/` | podman compose services, with their configuration schema and dependencies |
| [`pmm`](packages/pmm/README.md) | `machines/`, `images/` | virtual machines, and the images they run from (qemu, tart) |
| [`psm`](packages/psm/README.md) | `skills/` | agent skills, synced to every AI agent installed |
| [`wsm`](packages/wsm/README.md) | `spaces/` | spaces (any directory with a `space.yml`): linked into the spaces' home (`~/.local/share/anfs/spaces`; `wsm cd <space>`), what they depend on, the repos inside them |
| `anfs` | — | the organisations and sources every tool reads, and the commands that span them |

A **source** is one repo that may hold any of those directories, and an **organisation** is the
namespace its resources are named in (`lgat/rails`). An organisation's default source is its
`.anfs` repo, so it can ship its whole stack — the toolchain, the database, the skills, the
spaces — as a single repo:

```bash
anfs organization create lgat lgat-io   # github.com/lgat-io/.anfs, cloned at sources/lgat/anfs
anfs source install lgat      # its packages, containers, skills and spaces, in that order
stm install lgat/rails    # a stack: the resources its stacks/rails/stack.yml declares
```

Each tool still picks single resources on its own: `ppm install lgat/rails`,
`pcm install lgat/postgres`, `wsm install lgat/tech`.

Two ideas shape everything else:

- **Your repo wins.** Sources are layered in priority order, and the layering is per resource
  (per file, for packages), so you can override one thing from a shared repo without forking it.
- **A machine is disposable.** Everything that makes a machine yours is committed somewhere, so a
  new one is a single install command away — and `anfs implode` takes one back to vanilla, which
  is how the toolkit proves it only writes where it says it does.

anfs manages itself as a package, so it updates like anything else it installs.

## Documentation

[docs/](docs/README.md) explains how anfs works and how to get it working:

| | |
| --- | --- |
| What's new | [What's new in 0.50](docs/releases/0-50.md) |
| Architecture | [Overview](docs/architecture/overview.md) · [Signals, events and work](docs/architecture/signals-events-work.md) |
| Concepts | [Sources and the catalog](docs/concepts/sources-and-the-catalog.md) · [Spaces](docs/concepts/spaces.md) · [Events](docs/concepts/events.md) |
| Guides | [A new machine, from nothing to yours](docs/guides/new-machine.md) · [Run services on your machine](docs/guides/services.md) · [An image of your own](docs/guides/images-and-machines.md) · [Ship your organisation's setup as one repo](docs/guides/source-for-an-organization.md) · [A home lab, or a cluster you have](https://github.com/rws-io/anfs-extensions/blob/main/docs/home-lab.md) (rws's) · [Keep your work in a document store](docs/guides/dsm.md) · [Set up your agents to follow your work](docs/guides/agents.md) · [Grafana on your tailnet](docs/guides/grafana-on-the-tailnet.md) |
| Reference | [Every tool's README](docs/reference/README.md) |

## Quick Start

**macOS**
```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

**Debian 13**
```bash
wget -qO- https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

**Fedora**
```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

Run it as your normal user, not root. It installs Homebrew (on Linux, with its prerequisites from
apt or dnf), then anfs itself through its agents door, the `anfs-agents` formula (`brew install
anfs-io/tap/anfs-agents`), which brings `anfs-core` (the anfs command, ppm, stm and their library)
and what they run on (yq, jq, git, and bash on macOS) as its dependencies, then runs `anfs setup`,
which clones the sources and installs the base and the agents layer: the stack `anfs/system` (the
tools and what they run on, and nothing that keeps running in the background), herdr-core,
`anfs/agents` and the dashboard (`anfs/ui`, a user service on http://127.0.0.1:9292), which the
installer then opens in your browser, where you start (headless, it only says its URL:
[Developers](#developers)). Two other doors: `install.sh --fleet` (`anfs-io/tap/anfs-fleet`, a fleet's
machines) and `install.sh --core` (`anfs-io/tap/anfs-core` alone: [just the package manager, for
your own machines](docs/guides/core-alone.md)); from any door, another is a package later (`ppm
install anfs/agents`, `ppm install anfs/fleet`). Open a new shell when it
finishes, then `anfs source list` to see the sources, `ppm list` to see what packages are available,
and `anfs` on its own for the commands.

**Developers and testers: main, not a release**: [Developers](#developers), below.

anfs is released as one version (core, anfsd and the event spec together): the formula is the
release, and `anfs setup` makes the source `anfs/kernel` follow its tag (`ref: v<version>`), so
the packages match the installed anfs. `brew upgrade` (anfs-core and the door's formula you have)
then `ppm upgrade` moves to the next release: `ppm upgrade` moves the source `anfs/kernel` to the
installed release's tag when it followed an older one (or by hand: `anfs source update anfs/kernel
ref=v<version>` then `anfs source pull`)
([Sources and the catalog](docs/concepts/sources-and-the-catalog.md#following-a-release)). A
package that needs a newer anfs says so (`meta.anfs.min`): `ppm install` offers the upgrade
(`-y`: without asking) and carries on with the install on the new anfs.

**Scaling up** (several machines, agents working for you): `stm install bus` adds the bus (NATS
and anfsd, as services of yours) and agm, which runs your agents and the hooks each space declares
(its context at a session's start, the guard on its main branches). `stm remove bus` takes them
away again. Nothing in the base needs it: your events stay in the log files, and the bus picks up their history when it starts.

## Developers

A developer's or tester's machine runs anfs from main, not a release. On a new Mac (or Debian,
Fedora), this is the line to copy-paste into a terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --dev
```

It does three things, in one run:

1. **Installs**: Homebrew when missing, and only what the door's formulas depend on (none of anfs's
   formulas, no tap); the kernel cloned at main into its source path, its tools run from the clone
   (`anfs source pull` brings what is pushed; `anfs --version` says `dev, on main at <sha>`).
2. **Sets up**: the clone's `anfs setup --dev`: the sources, the stack `anfs/system`, herdr-core,
   `anfs/agents` and the dashboard (`anfs/ui`), anfs's line in your shell's rc, and anfs's PATH
   for a non-interactive shell (`~/.zshenv`; bash's `~/.bashrc` and login file). A step that
   fails stops it: it says "Installation not complete", the step, and the command that finishes
   it, never "complete".
3. **Opens the dashboard** in your browser at its first page, where a new person is onboarded,
   once it answers (at most a minute; if it never does, it says so and how to start it: `anfs ui
   up`). Its URL, http://127.0.0.1:9292, is printed either way.

`--fleet` and `--core` pick another door, as above.

**Headless** (a server, a VM, CI): the same line with `--no-ui` (or `_ANFS_INSTALL_NO_UI=1`) never
opens a browser and prints the URL only:

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --dev --no-ui
```

It is skipped by itself over SSH (`SSH_CONNECTION`, `SSH_TTY`), in CI (`CI`), and on Linux with no
display (neither `DISPLAY` nor `WAYLAND_DISPLAY`), so `--no-ui` is only needed to be explicit.

## Getting Started

`ppm list` shows every package available to you, `ppm category list` the categories they are grouped in
(`ppm install @ai` installs one), and `ppm show <package>` explains one. A package
brings its own software with it — you never install the tool and its configuration separately —
and several can be named at once. Some places to start:

**A terminal you'd want to live in**

```bash
ppm install zsh tmux nvim git
```

zsh, plain and complete (completion, history, keys, a prompt with the git branch), and the rc file
that sources everything else ppm installs (`ppm install oh-my-zsh` adds oh-my-zsh and
powerlevel10k on top, and removing it leaves the plain shell);
tmux; neovim with a working plugin set and
configuration rather than an empty `init.lua`; git configuration, a system-wide `.gitignore` and
GitHub's `gh`.

**Secrets and ssh, without private keys on disk**

```bash
ppm install 1password fnox ssh ghostty
```

1Password's CLI and desktop app, with ssh pointed at the 1Password agent so your keys never touch
the filesystem, and a service account token that follows you onto remote hosts so `op` works there
too. `fnox` is where a project declares which secrets it needs; `ssh` adds the hook registry those
integrations plug into, plus mounting remote directories over sshfs. `ghostty` is a macOS-only
terminal, and ppm will simply skip it elsewhere.

**Languages, managed by mise**

```bash
ppm install ruby node python
```

Each installs a current runtime through mise and puts the shell activation in place, so versions
are per project rather than per machine.

**Then make it yours**

```bash
anfs setup
```

This offers the packages that take part in onboarding (git and GitHub, ssh, 1Password), walks
through the steps they bring one at a time, and creates a git repo for your own machine configuration and puts it at the top of your source
list, so from then on your packages and your edits override the shared ones — file by file, without
forking anything. It is the step that turns ppm from someone else's setup into yours, and it is
what lets the next machine be one command. See
[the `ppm` package](packages/ppm/README.md#your-own-repo).

## What the Installer Does

The installer is the only part of ppm that has to work on a machine with nothing on it, so it
installs the irreducible prerequisites and then hands over to ppm itself:

- Homebrew's prerequisites (Debian: `build-essential procps curl file git`; Fedora:
  `gcc gcc-c++ make procps-ng curl file git`; macOS: the Xcode Command Line Tools)
- Homebrew, if the machine has none — then `yq` and `mise` from it, plus a current `bash`
  on macOS, where the system copy is still 3.2
- GitHub's published SSH host keys, added to `~/.ssh/known_hosts`
- anfs itself, by linking its base packages, [`anfs`](packages/core/README.md) and
  [`ppm`](packages/ppm/README.md), which is what puts `anfs` and `ppm` on your PATH and seeds
  `~/.config/anfs/` (your source list; each tool's settings are `~/.config/anfs/tools/<tool>/<tool>.env`,
  with this machine's values in `<tool>.local.env` beside it), then what keeps every install up
  to date, whichever door: [`anfs/updater`](packages/updater/README.md) (the program that runs an
  upgrade), [`anfs/updates`](packages/updates/README.md) (the daily timer) and
  [`anfs/linger`](packages/linger/README.md) (systemd's linger on Linux, so they run without a
  login; nothing on macOS)
- `anfs source pull`, then `stm install
  system`: the stack that is the rest of the toolkit — `psm`, `wsm`, `dsm` — and the software
  they run on (node), then any packages you named. Containers and VMs are not in it: `ppm
  install anfs/pcm` ([Run services with pcm](docs/guides/services.md)) and `ppm install anfs/pmm`
  ([An image of your own](docs/guides/images-and-machines.md)). On macOS the podman machine is
  created the first time `pcm up` needs it, not at install.
- anfs's line in your login shell's rc, so a new shell has Homebrew, `~/.local/bin`, the XDG base
  directories and the tools' completion and helpers. The packages are linked into anfs's package
  root (`~/.local/share/anfs/extensions`), not your home, so no package's rc reaches it: this one
  line does. It goes at the end of `~/.zshrc` (zsh) or `~/.bashrc` (bash, and the file a login
  bash reads, `~/.bash_profile` or `~/.profile`, sources `~/.bashrc` if it did not), created
  when missing, in a marked block, after whatever your rc sets up (a framework's prompt, Oh My
  Bash's or Oh My Zsh's, stays yours). It names anfs by its path: a new shell has no Homebrew on
  PATH before this line gives it one. Your rc having it already, a rerun writes nothing;
  `anfs implode --all` takes out exactly the block; `--no-modify-rc` writes nothing and prints
  the line instead:

```sh
# >>> anfs >>>
# Homebrew, ~/.local/bin and the tools' snippets in every new shell (anfs's installer wrote
# this block; anfs implode --all takes it out)
if [ -x /opt/homebrew/bin/anfs ]; then eval "$(/opt/homebrew/bin/anfs shell init zsh)"; fi
# <<< anfs <<<
```

- anfs's PATH where a non-interactive shell reads it (`ssh <host> <command>`, `zsh -c`, `zsh -lc`,
  `bash -lc`: the rc's line runs in an interactive shell only), in a block of its own at the top of
  `~/.zshenv` (zsh) or of `~/.bashrc` (bash: above a distro's interactive-only guard, Debian's
  `case $- in *i*)`, which returns early for a command over ssh) and of the file a login bash
  reads. PATH only: the directories `anfs shell path` gives (`~/.local/bin`, the package root's
  bin, Homebrew's), written as they are, no shell start, no eval; one already on PATH stays where
  it is. As the rc's block: a rerun writes nothing twice, never through a link, `--no-modify-rc`
  prints it instead, and `anfs implode --all` takes it out, leaving the file as it was:

```sh
# >>> anfs path >>>
# anfs's tools on PATH in every shell, a non-interactive one too (ssh <host> <command>, zsh -c):
# anfs's installer wrote this block; anfs implode --all takes it out
for _anfs_d in '/opt/homebrew/sbin' '/opt/homebrew/bin' "$HOME/.local/share/anfs/extensions/.local/bin" "$HOME/.local/bin"; do
  case ":${PATH:-}:" in *":$_anfs_d:"*) ;; *) if [ -d "$_anfs_d" ]; then PATH="$_anfs_d${PATH:+:$PATH}"; fi ;; esac
done
unset _anfs_d
export PATH
# <<< anfs path <<<
```

Nothing else of your shell is touched. anfs's whole shell is an opt-in: `install.sh --shell` (or
`anfs setup`'s packages step, where it is offered unchecked, or `ppm install anfs/zsh` any time
after) installs your login shell's package, `anfs/zsh` or `anfs/bash`, which takes over the shell:
its prompt, aliases, completion and command-line tools, and, where packages are linked into your
home, its rc files (zsh's `ZDOTDIR` and `.zshrc`). Your `~/.zshenv`, `~/.zprofile` and `~/.zshrc`
(bash's `~/.bashrc`, `~/.bash_profile`, `~/.bash_login`) are kept aside as `<file>.pre-anfs`,
never lost, and `ppm remove` puts them back.

Open a new shell when it finishes (`anfs setup --check`'s `shell` row says whether your rc has
the line).

It asks for your sudo password at most once, and only when something above is actually missing.
Passwordless sudo is not required, and re-running it on a machine that is already set up prompts
for nothing.

## A New Machine From Your Own Repo

Once you have your own repo (`anfs setup` starts one), the next machine is one line:
`install.sh --repo <your repo's URL>`, and several people can share one machine's Homebrew.
[A new machine, from nothing to yours](docs/guides/new-machine.md) walks through both, a private
repo too.

## Advanced Installation

- `anfs setup --base` (after a formula: `brew install anfs-io/tap/anfs-agents`) clones anfs/kernel and installs
  the base packages (anfs, ppm, the updater, the updates timer, linger) and stops, without the
  rest of the toolkit.
- `--skip-deps` skips the prerequisites, for a machine where you manage them yourself; Homebrew is
  still needed for the formula.
- `--tap DIR` (or `_ANFS_INSTALL_TAP`) taps `anfs-io/tap` from a local copy of the tap's repo
  first, for a formula not yet published.
- `--sources DIR` (or `_ANFS_INSTALL_SOURCES`) installs from local checkouts, laid out as
  `~/.local/share/anfs/sources` is (`DIR/anfs/kernel`, `DIR/anfs/extensions`, `DIR/<org>/anfs`,
  ...): each source setup would clone that DIR has is linked from there instead, and `anfs source
  update` never pulls it. For unpushed work, such as a test machine with your working trees
  mounted: `bash /src/anfs/kernel/install.sh --tap /tap --sources /src`, with `--repo /src/<your
  repo>` too if you have one. Checkouts no list names are not sources: `anfs source create
  <org>/<label> DIR/<org>/<label>`.
- A machine that develops anfs runs anfs/kernel's checkout instead of the formula: `install.sh
  --dev` on a new machine (none of anfs's formulas, no tap: Homebrew only for what the door's
  formulas depend on, read from the tap; the kernel cloned at main into
  `~/.local/share/anfs/sources/anfs/kernel`, then its `anfs setup --dev --door <door>`), or `anfs
  setup --dev` on one with anfs (anfs/kernel on its default branch, `~/.local/bin/{anfs,ppm,stm}`
  linked to its `distro/bin`, `ANFS_LIB` set to its `distro/lib/anfs`). `anfs --version` and `anfs
  validate` then say `dev, on main at <sha>`; `anfs implode --all` takes back what the installer
  added, the prerequisites it brewed too.
- To read the script before running it, download it, `chmod +x` it and run it — the one-liners
  above are a convenience, not a requirement.

## Interactions

`agm interaction create --kind relay --layers anfs,cnfs --what "..."` creates a candidate for a case where a
structured exchange between agents or layers would have paid (a relay through the person, a
workaround, a guess at another layer's intent); `agm interaction ls` lists them. Agents use the
`anfs-interactions` skill.

## Events

The tools write what happened to an event log per space (`~/.local/state/anfs/events/`, one
CloudEvent per line): `anfs organization` and
`anfs source` (pull, create, remove, a change to the settings) `organization.created`, `.removed`,
`.updated` and `source.pulled`, `source.created`, `source.removed`, `source.updated`, `ppm install` and `remove` `package.installed`, `package.removed` and
`package.failed`. `wsm event ls` reads the active space, `anfs event ls` every space; `-f
--once` waits for one (`wsm event ls -f --once --type run.completed --subject <run id>`). Every event has
a severity (`debug`, `info`, `warn`, `error`; a failed verb is an error): `anfs event ls
--severity=warn+ --since 1d` is what went wrong today, `--domain=package` narrows it. A space's id
is `id:` in its `space.yml` (`wsm show <space>`).

## The bus

The `bus` stack (`stm install bus`, or `ppm install anfs/nats anfs/anfsd` alone) puts every event on NATS JetStream as well (the stream `ANFS`,
subjects `anfs.<space id|host>.<type without io.>`, e.g. `anfs.<id>.anfs.package.installed`, 90 days or
1 GiB; the files keep everything; the event spec is https://github.com/anfs-io/events), for programs
to subscribe to: NATS on `127.0.0.1:47222` and anfsd, which ships the files, each a service of
yours. `anfs bus status` says how each part is; `anfs bus up|stop|restart|logs`; `anfs bus nats
-- stream info ANFS` runs the nats CLI as the admin user.

anfsd also runs **dispatch routes**: a space's `space.yml` says which events wake its coordinator
(`agm.routes`, each `on:` and `wake: coordinator`, which agm publishes on the bus for anfsd: `agm
route apply`), what its headless sessions get
(`agm.coordinator`: model, budget, tools) and what they may reach beyond their job
(`anfsd.access`), and anfsd starts a headless session of the coordinator's harness with the
route's brief in an `agm job` job, supervised, with nobody watching; its life is `run.*` events.
`agm session ls --headless` lists them (`show`, `logs` and `rm` take one's id), `agm session
create --event <id>` asks for one, `agm route list|check` and `agm dispatch pause|resume|show`
(the dry check). What one commits lands (merge, install, push) as the space's `anfsd.approvals`
say, the person answering with `agm message answer`. A route `{on: <type>, notify: person}` tells
you of an event through `anfs notification send`; none does until a space writes one (`ANFS_NOTIFY=off`
turns them off on a host; `anfs bus test` checks the path).

And it follows `podman events`: containers and pods starting, dying, removed and their health are
`container.*` and `pod.*` events in the machine scope (`anfs event ls --type 'container.*' -f`); a
stopped podman machine is retried with a backoff, never polled (`ANFS_ANFSD_PODMAN=off` turns it off).

## Removing It All

```bash
anfs implode            # your other stacks, every tool's implode, the system stack, then the sources; asks first (-y to skip)
anfs implode --all      # also what install.sh added: anfs's formulas and the dependencies they brought (yq, jq, mise, bash on macOS), Homebrew if it installed it
```

wsm unlinks its spaces (their contents are kept), psm removes every skill, pcm deletes its
containers, networks and data, and ppm removes every package it installed — the toolkit included —
and the Homebrew formulas it installed for them. Homebrew itself is kept. Each tool's `implode`
also works on its own.

## Packages in This Repo

| Package | What it is |
| --- | --- |
| [`anfs`](packages/core/README.md) | the anfs command, the libraries every tool shares, the source list and `anfs.env`; depends on everything below |
| [`ppm`](packages/ppm/README.md) | the package manager: its command, libraries and shell integration |
| [`pcm`](packages/pcm/README.md) | Personal Container Manager |
| [`pmm`](packages/pmm/README.md) | the machine manager: VMs and their images (`pmm help`); `qemu` and, on Linux, `pmm-network` are what it runs on |
| `psm` | Personal Skills Manager |
| [`wsm`](packages/wsm/README.md) | work space manager |
| [`dsm`](packages/dsm/README.md) | document store manager: a space's document stores, their items, documents, questions and register (and their pages in the dashboard); sqlite3 is what it runs on |
| `podman`, `varlock`, `node` | what pcm and psm run on |
| [`nats`](packages/nats/README.md), [`anfsd`](packages/anfsd/README.md) | the bus and its daemon; not in the base: the `bus` stack installs them |

The repo's `skills/` holds the tools' own skills (`pcm-containers`, `pmm-images`, `anfs-interactions`, `anfs-tool`, `anfs-ui-page`, `dsm`, `orient`). The tooling for
working on anfs (the git hooks, the test boxes and the end-to-end round trips; jobs are agm's `agm
job`) is the `dev` package of the `anfs/anfs` source ([anfs-io/.anfs](https://github.com/anfs-io/.anfs)).

## Sources

anfs ships its own list, the organisation `anfs` (last, so everything may layer over it), and
reads this machine's `~/.config/anfs/machine.yml` first. anfs's sources:

| Repo | Source | Contents |
| --- | --- | --- |
| [.anfs](https://github.com/anfs-io/.anfs) | `anfs/anfs` | anfs-io's `organization.yml` |
| [system](https://github.com/anfs-io/system) | `anfs/kernel` | this repository |
| [anfs-extensions](https://github.com/anfs-io/anfs-extensions) | `anfs/extensions` | the packages (grouped by category: `ppm category list` to see them, `ppm install @ai` for one), `containers/` and `skills/` |

`anfs source list` shows what each source provides. See each repo's README for what it holds, and
[the `ppm` package](packages/ppm/README.md#sources-and-precedence) for how the lists are
merged and how one source overrides another.
