# A new machine, from nothing to yours

So you have a new Mac, or a fresh Debian or Fedora install, and you want it set up the way you
work: your shell, your editor, your keys, your settings, the same as on your other machines. And
you want the machine after this one to take a single command.

**At the end** you have anfs on the machine (the `anfs` command, its package manager ppm and
the rest of the toolkit), your own repo registered as your organisation's source, so your
packages and settings win over the shared ones, and the packages you use installed. Every
machine after this one starts from your repo in one line.

**What you need first:** a Mac (Apple silicon), or Debian 13 or Fedora (or a distribution that
says it is like one of them); your normal user account, not root; and, if your repo is private,
a way for the machine to reach GitHub (below).

```mermaid
flowchart LR
  I["install.sh"] --> B["Homebrew<br/>(if missing)"]
  B --> F["anfs's formula<br/>(a door)"]
  F --> S["anfs setup"]
  S --> SRC["the sources<br/>(anfs's, yours)"]
  SRC --> P["packages<br/>(the toolkit, what you name)"]
  P --> ST["your steps<br/>(name, key, GitHub, repo)"]
```

## The first machine

Run the installer as your normal user. On macOS and Fedora:

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

On Debian, where curl may not be installed yet:

```bash
wget -qO- https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

It asks for your sudo password at most once, and only when something is missing. It installs
what Homebrew needs (the Xcode Command Line Tools on macOS, a compiler and git on Linux), then
Homebrew, then anfs's formula, then runs `anfs setup`, which clones the sources and installs the
toolkit. Last, it puts the one line that gives a shell Homebrew, anfs's commands, completion
and helpers at the end of your login shell's rc (`~/.zshrc`, or `~/.bashrc` for bash), in a
marked block that `anfs implode --all` takes out again; open a new shell to use it.
`--no-modify-rc` writes nothing and prints the line for you to add instead:

```sh
eval "$(/opt/homebrew/bin/anfs shell init zsh)"   # or bash; --dev: ~/.local/bin/anfs
```

The installer has three **doors**, depending on what the machine is for. The default brings the
toolkit and what AI agents need; `--core` brings only the package manager
([Just the package manager](core-alone.md)); `--fleet` makes the machine one of a fleet's. A
machine can take another door later as a package (`ppm install anfs/agents`), so the choice is
never final.

Open a new shell when it finishes, then look around:

```bash
anfs source list      # where packages come from
ppm list              # every package you can install
ppm show anfs/zsh     # what one does, and what it brings with it
```

## Make it yours

```bash
anfs setup
```

Run again at a terminal, `anfs setup` walks through **your steps**, one at a time: your name and
email for git, an ssh key to be you with, signing in to GitHub, a password manager for your
secrets, and **your repo**, the git repository that holds your own packages and settings. Each
step looks at the machine first, so running it again does only what is still missing.
`anfs setup --check` lists every step and whether it is done:

| Step | What it settles |
| --- | --- |
| `identity` | your name and email for git commits |
| `key` | the ssh key you are on this machine: a new one, an existing one, or your password manager's agent |
| `github` | signing in to GitHub, and your key on your account |
| `backend` | where your secrets live (1Password, Bitwarden) |
| `repo` | your repo: a new one started here, or one you already have |
| `publish` | your git config kept in your repo, and a new repo put on GitHub |

Your repo is what makes the next machine easy. It becomes the default source of your
organisation, the first place anfs looks: a package in it with the same name as one of anfs's is
a **layer** over it, your files winning file by file and the rest coming from anfs's. You never
fork anything. [Sources and the catalog](../concepts/sources-and-the-catalog.md) explains how
the lookup works.

To set up a machine without answering at the keyboard, ask the questions once and keep the
answers: `anfs setup --collect` writes them to `~/.config/anfs/answers.yml`, and `anfs setup
--answers FILE -y` applies them on another machine. `-n` says what applying them would do, and
does nothing.

## Install what you use

```bash
ppm install anfs/zsh anfs/tmux anfs/nvim anfs/git
```

A package brings its own software with it: you never install a tool and its configuration
separately. `ppm category list` shows the groups packages come in, and `ppm install @<category>`
installs one whole.

## The next machine

Give the installer your repo. It is registered first, as your organisation's default source,
and its `core` package, when it has one, is installed: your layer of anfs's own, with your
settings (`anfs.env`):

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- \
  --repo git@github.com:you/.anfs anfs/zsh anfs/nvim
```

The organisation is named for the repo's GitHub owner (`you` here); `--as <name>` names it
yourself. The same can be said with environment variables, easier to paste into a fresh shell:

```bash
export _ANFS_INSTALL_REPO=git@github.com:you/.anfs
export _ANFS_INSTALL_PACKAGES="anfs/zsh anfs/nvim"
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash
```

**A private repo** can only be cloned once the machine can sign in to GitHub. When your ssh key
lives in 1Password, install without `--repo`, then its packages (`ppm install 1password ssh`),
unlock the 1Password app, and register your repo by hand:

```bash
anfs organization create you --resolve auto --priority 1   # clones github.com/you/.anfs
ppm install -f you/core
```

## A developer's or tester's machine, on main

To try what is on main before any release, `--dev` installs none of anfs's formulas: Homebrew only
for what the door's formulas depend on (read from the tap: yq, jq, git, and bash on macOS), the
kernel cloned at main into its source path, and its tools run from the clone. The door's flags,
`--repo` and packages work as above:

```bash
curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --dev
```

After a push, `anfs source pull` brings it (a package that changed: `ppm install` it again).
`anfs --version` and `anfs validate` say `dev, on main at <sha>`. `anfs implode --all`, then the
same line, starts clean.

## Several people on one machine

Homebrew has one owner, the first person to run the installer, and only they install or upgrade
its software. Anyone else runs the installer too and gets their own anfs, packages and dotfiles,
using the owner's Homebrew without writing to it and with no sudo. When a package needs software
that is not installed, ppm says which command to ask the owner to run.

## Keep it current

```bash
brew upgrade
ppm upgrade
```

anfs is released as one version: the formula is the release, and `ppm upgrade` moves anfs's
source to the release you upgraded to, then upgrades what your packages installed. `ppm upgrade
-n` shows what would change first. To be told when there is something to upgrade, see
[Keep your host up to date](upgrades.md).

## Take it away

`anfs implode` removes everything anfs put in your home, and asks first; `anfs implode --all`
also removes the formula and what the installer added. Your repo is yours: implode never touches
it.

## Further reading

- [The installer's options](../../README.md#advanced-installation): local checkouts, a local
  tap, a machine that develops anfs.
- [The `ppm` package](../../packages/ppm/README.md#your-own-repo): your repo, and what goes in it.
