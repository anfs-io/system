# Just the package manager, for your own machines

So you want your own machines set up the way you like them: your shell, your editor, your
dotfiles and the software you use, installed the same way on every machine and kept current.
You don't need AI agents, spaces or a fleet. anfs's core on its own is exactly that: the `anfs`
command and its package manager, ppm, with nothing else running but what keeps it up to date.

**At the end** you have `anfs`, `ppm` and `stm` on your machine, the sources they install from,
and the packages you chose. Two small things run in the background, the same in every install:
the updates timer, which looks once a day for upgrades and installs nothing you did not ask for,
and the updater, which runs an upgrade when you start one. Nothing is in your shell's config until
you add it.

**What you need first:** a Mac (Apple silicon) or a Linux machine (Debian, Ubuntu or Fedora),
and your normal user account (not root).

## Install it

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --core
```

This is one of anfs's three **doors**, the ways in. Each installs Homebrew if you don't have it,
then a formula from anfs's tap, then runs `anfs setup`:

| Door | install.sh | Formula | What `anfs setup` adds |
| --- | --- | --- | --- |
| core alone | `--core` | `anfs-io/tap/anfs-core` | the base: `anfs/ppm`, `anfs/core`, `anfs/linger`, `anfs/updater`, `anfs/updates` |
| agents (the default) | (none) | `anfs-io/tap/anfs-agents` | the base, the toolkit (`anfs/system`), herdr, `anfs/agents` |
| fleet | `--fleet` | `anfs-io/tap/anfs-fleet` | the base and `anfs/fleet` |

With Homebrew already there, the same is:

```bash
brew install anfs-io/tap/anfs-core
anfs setup
```

`anfs setup` clones the sources (anfs's own, at the release you installed), installs the base
packages (the package manager and anfs, then what keeps the install up to date: the updater, the
updates timer, and on Linux systemd's linger so they run without a login) and stops. The
installer then puts anfs's line, `eval "$(anfs shell init zsh)"` (or `bash`), at the end of your
rc (a marked block; `--no-modify-rc`: it prints the line instead). Open a new shell when it
finishes.

## Install what you use

```bash
ppm list                 # every package available to you
ppm show anfs/zsh        # what one does, and what it depends on
ppm install anfs/zsh anfs/nvim
```

Your own config goes in your own repo: your organisation's default source. Give it to the
installer (`install.sh --core --repo <url>`) or to `anfs setup --repo <url>`, and every package
in it is installable by name. A package in your repo with the same name as one of anfs's is a
**layer** over it: your files win, the rest comes from anfs's. Your repo's `core` package is
where your own `anfs.env` lives. See [Sources and the catalog](../concepts/sources-and-the-catalog.md).

## Keep it current

```bash
brew upgrade anfs-io/tap/anfs-core
ppm upgrade
```

`ppm upgrade` brings the sources to the release you upgraded to, then upgrades what your
packages installed (Homebrew's formulas, mise's tools and their own steps). `ppm upgrade -n`
shows what would change first.

## If you want more later

Another door is a package, so you never reinstall:

- `ppm install anfs/agents`: the agents door, for spaces, document stores and AI agents.
- `ppm install anfs/fleet`: the fleet door, to join this machine to a fleet of machines.

## Take it away

`anfs implode` removes everything anfs installed into your home and asks first; `anfs implode
--all` also removes the formula and what install.sh added. Your repo is yours: implode never
touches it.
