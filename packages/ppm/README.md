# ppm — the package manager

ppm, the `ppm` command and its libraries, is the installed anfs's (core's `distro/bin/ppm` and
`distro/lib/ppm`, which the `anfs` formula installs). This package is what of it goes in your
home: its settings and shell integration, under `home/`, linked like any other package's files;
other packages extend ppm in `~/.local/lib/ppm.d/<package>/`, one link each. It is one of the anfs toolkit's two base packages, with
[`anfs`](../anfs/README.md), which holds the source list and the libraries ppm reads. ppm's settings are
`~/.config/anfs/tools/ppm/ppm.env` (shipped, every setting with its default) and `ppm.local.env` beside it
(this machine's): `ANFS_PPM_BREW_UPDATE_CACHE_DURATION` (seconds between `brew update` runs) and
`ANFS_PPM_DEFAULT_REPO` (where `ppm file claim` copies to) and `ANFS_PPM_LOGIN_SHELL` (which shell package,
zsh or bash, makes its shell the login shell; `none`: neither). `ppm config list|get|set|unset`
reads and writes them.

That is deliberate. ppm has no separate update mechanism, no self-updater and no special case in
the installer beyond the first bootstrap: `ppm install anfs/ppm` (or `stm install system`, the whole toolkit) is how ppm updates itself, and a
higher-priority repo can override any single file it ships — its default configuration, its shell
snippets — the same way it would override a file from any other package.

Run `ppm` for the command list and `ppm <command>` for its usage. What follows is what those
commands are for, not how to type them.

With `ANFS_SCOPE=directory` (anfs's setting; default `all`), `ppm list` run inside an
organisation's folder (`<spaces>/rws` or below it) lists only that organisation's packages
(`rws/<name>`), installed ones by default, `--json` too, with one line on stderr; `--all` lists
every organisation's, installed or not. A ppm another tool runs lists everything.

## Sources and Precedence

Packages — like containers, skills and spaces — come from the sources of the organisations, read
from three layers merged into one list (core's [Sources and the
catalog](../../docs/concepts/sources-and-the-catalog.md)):

- the tool's own list (the organisation `anfs`: `anfs/kernel`, `anfs/extensions`), inside the
  installed tool, read-only
- each organisation's `organization.yml`, linked as `~/.config/anfs/organizations/<org>.yml` from
  its `.anfs`
- this machine's `~/.config/anfs/machine.yml`, written by `anfs organization` and `anfs
  source` only: it overrides the others and holds the priorities

A bare name (`ppm install git`) is every layer of it in the organisations it may resolve to
(`resolve: auto`); an organisation with `resolve: explicit`, the default, is reached only by a full
name (`ppm install lgat/solana`), so its layers are never installed by a bare one.

Within the merged result the order is the priority order. A source's `origin` set in this
machine's list (`anfs source update anfs/kernel origin=<url>`) wins over the lower layers', which is
how you replace a default repo with your own fork without editing a file ppm manages.

Priority matters because **a package can exist in several repos at once, and each copy is a
layer**. Installing `git` installs every `git` package in source order, sharing one ignore list, so
a file already placed by a higher-priority layer is skipped by the ones below it. The result is
per-file override: your repo can ship one line of git configuration and inherit everything else
from the shared repo. Installing a single layer by name (`ppm install anfs/git`) deliberately
does not do this — it will conflict on files a higher layer owns, because that is the honest answer
when you ask for exactly one layer.

## Your Own Repo

`anfs setup` creates a git repository for this machine's customizations, registers it at the
top of your list as your own organisation (your user name unless `--repo-name` says otherwise;
never `user` or `local`), with an `organization.yml` naming it (`anfs setup repo` does only
that). From then on your
configuration has somewhere to live that is yours, versioned, and portable to the next machine by
URL.

The repo is ordinary — packages in it look like packages anywhere else. What makes it special is
only that it is always highest priority and that `ppm file claim` defaults to it.

## Owning Individual Files

There are three levels of ownership for any file ppm manages, because "ppm owns everything" and
"ppm owns nothing" are both wrong answers for a file you want to tweak:

- **ppm owns it** (the default) — a symlink into a package. Updates to the package change the file.
- **You own it in your repo** — `ppm file claim` copies the file into your repo and stows it from
  there, so it is still managed, still versioned, but now by you. This is the right answer when the
  change should follow you to other machines.
- **You own it locally** — `ppm file protect` turns the symlink into a plain file and detaches ppm
  from it entirely. ppm will never relink or force-remove it, including under `-f`. This is the
  right answer for something that is true of this machine only.

A file no package owns yet goes into a package with `ppm file adopt <repo/package> <file...>`: it
moves the files to the same path under the package's `home/`, creating the package if needed, and
stows them back. It takes files, not directories — `ppm file adopt spaces/frank .wsm/*` — so exactly
what the shell expanded is moved. `reset` undoes it, leaving plain files behind.

`ppm file release` and `ppm file unprotect` walk each of those back. None of them touch git; the
commits in your repo are yours to make. A file inside a directory a package links whole
(`~/.local/lib/anfs/tools/pcm/`, below) is the package's own file in its checkout: claim, add and protect
refuse it.

## Moving a Package to Another Source

`ppm move anfs/rails user` moves a whole package with its history: its commits are replayed into
`user` (or, when they would not replay exactly, copied in one commit naming where the history
stays), and one commit in `stack` removes it. Nothing is pushed. If it is installed, its links are
made again from the new place, its tracker, claims, callback and backups follow, and no hook runs.
`-n` shows the checks, the commits and the steps first; a move that would hide the package from
something depending on it, or with uncommitted work in either repository, is refused (`-f` goes
past those; never past uncommitted changes inside the package itself).

## How a Package Is Placed

Everything under a package's `home/` is linked into `$HOME`, one relative link per file, unless its
`package.yml` says otherwise. `home/` is the only directory linked; what differs per platform is
said with `platforms:`, not with a `macos/` or `linux/` directory:

```yaml
links:
  - .local/lib/anfs/tools/pcm/                                # the directory as one link
  - {path: .ssh/config.d/99-op.conf, platforms: [macos]}   # only on macOS
  - {src: ~/Library/Mobile Documents/x/apex, dest: vaults/apex}   # a link out of the tree
files:
  - .config/foo/defaults.conf                      # copied when missing, then yours
```

A directory link means a file added to the package upstream is there after a pull, with no
reinstall. A copy is made once; `ppm install -n` says `differs` when yours has changed, and it is
never overwritten. `ppm install -n` also lists what this platform leaves out (`off`), and `ppm show`
each entry with its platforms and state. A `package.yml` that says something it cannot mean (a
file inside a directory link given its own platforms, a path that is not in `home/`, an unknown
platform) is refused, with every error, and the package is not installed. The full table is core's
AGENTS.md, "package.yml".

A file that moves from one package to another is declared by the package it moves to:
`replaces: [dev]` (a package's name, any source's, or `<source>/<name>`). An install of it takes over
that package's live link at the same path with no `-f`, and takes the path off that package's
tracker, so the other package's next version (without the file) has nothing to clear (anfs-7834
was the first: `anfs-work`, from anfs-dev/dev). A dangling link into the sources is replaced anyway.

A link out of the tree (`{src, dest}`) names its `src` as given when a link is on the way to it
(Homebrew's `<prefix>/lib/anfs`, a link into the versioned keg), so an upgrade does not leave it
pointing at the old keg; anfs/core's `~/.local/lib/anfs-git-hooks` is one. A link at its `dest`
that resolves elsewhere is taken over with no `-f` when it is ppm's (the package's tracker holds it:
an earlier install's, to another install of anfs) or dangles; `-n` says `relink`. A live link no
tracker holds stays, and stops the run as anything in the way does: the run says what it did not
install and exits 1, and `-r` has not unlinked a package it had not reached yet (report 7c7e22a7).

`ppm installation validate [pkg...]` (the validate group's, core's `lib/anfs/validate.sh`) verifies
what is placed, host-wide and read-only: every path an installed package's tracker holds, a row
(THING the package, RULE `link`): `ok`, a `fail` when it is missing, wrong (a link elsewhere), in
the way or its src missing (the package no longer has it), a `warn` when it is gone (no source has
the package), each with its fix (`ppm install -r`, `-f`, `ppm remove`). A higher installed layer's
link is ok for a lower one. A terminal lists what is not ok (`--all`: everything), the counts and
the first fix as `next:`; `--json` is every row; exit 1 on a fail (`--strict`: a warn too).

ppm's part of the git group every tool has (`ppm git`, core's `lib/anfs/git.sh`), on the
packages a repository holds (`packages/<name>/`); `--repo` is a source (`anfs/kernel`; `anfs`, its
default source) or a directory in its clone or a worktree of it (a job's), default the current
directory:

- `ppm git diff [--repo <repo>] <base>..<head>` says what to install after a merge (it was `ppm
  changed`): the installed packages whose `packages/<name>/` the range changes (what `<head>`
  changes since its merge base with `<base>`), read-only. Each is `install` (`ppm install
  <org>/<name> -y` brings it), `by hand` (its `package.yml` at `<head>` says `meta: {install:
  {by_hand: <why>}}`: anfs/anfsd and anfs/nats, whose install restarts the bus the caller runs
  under) or `gone` (`<head>` no longer has it). `--json` adds the source and the number of paths
  changed.
- `ppm git history list [PKG]`: the commits that touched the packages, with each one's version at
  the commit (`VERSION`, its `package.yml` there) and, in `--json`, the one before (`was`; `-` for
  none). A report's facts (`dsm fact list`) read their version bumps from it.
- `ppm git history show <commit>`: each package the commit changed, its version's change.
- `ppm git check pre-commit` (the hook runner calls it when the index changes a package): core's,
  `ppm validate --staged` in the validate group's rows, so a staged `package.yml` that is
  no YAML map, a `categories` that is no list or a `description` not one line, or
  a package's `package.yml` deleted alone, is refused.

`ppm validate [pkg...]` (`ppm validate [pkg...]`: the group's default) checks each
package's manifest (`package.yml`: there, it parses as a YAML map; no version yet is ok, vrm freeze sets it; `categories`: a list; `description`: one quoted line under
80, a MUST for a package that ships a command, optional otherwise; `anfs.min`: at or below the anfs
it is developed against) and its layer (`meta: {layer: ...}`: core, agents, common,
agents-extensions, fleet, fleet-extensions, person) against what it depends on: a layer depends on
its own and those below it only (core's AGENTS.md, "Layering"). A mark by a layer's name before
anfs-mku3m (`anfs`, `anfs-extensions`) is read as the new one and warns. Its `depends:`, across
every source's packages, have no cycle: a `depends` row, fail naming the loop (`a -> b -> a`), since
ppm install cannot order one (a bare dependency on its own name is its other layers: no edge).
Exit 1 when any fails.
Given a directory (a path: `/`, `.`, `~`), a package in a checkout, not installed, it gives that
package.yml's own rows alone. `ppm show <dir>` is that package too (several packages: each in
turn), with what a checker needs: `scripts` (meta.scripts), `kinds` (meta.kinds, the defaults
filled in) and, in --json only, `questions` (onboard's, as written). `anfs tool validate` reads a
package through these two, never its package.yml (anfs-y7xwg). `ppm config validate` is core's
rules for ppm's settings.

## Who Asked: Removing and Pruning

Each installed package's tracker (`~/.local/state/anfs/tools/ppm/installed/<source>/<package>.yml`) says who
asked for it, in `by:`: `manual` (you ran `ppm install`), the label a caller passed with
`--by <claim>` (`stm install` of a stack passes `stack:<org>/<stack>`; ppm stores it and
matches it on remove, and never reads anything into it), `dep:<source>/<package>` (an installed
package depends on it). A tracker written
before `by:` existed reads as `manual`, so nothing installed already is ever pruned unasked. A
`hand` (manual's name before 2026-12-14) reads as `manual` and is written back as `manual`.

- `ppm remove` lets go of your claim, and the package goes only when nobody else asks for it.
  Otherwise it stays and ppm says who still asks (`keep   anfs/node: still asked for by
  stack:anfs/system`). Removing what an installed package depends on is refused, naming it;
  `-f` removes it anyway, saying what it breaks.
- `ppm remove -n` prints the plan and changes nothing: each package, the links it takes away, the
  software that goes or stays (and why), and what brew's autoremove would take after it. Without
  `-y` the plan comes before the question. ppm's brew never autoremoves: what it would take is
  named and left (`brew autoremove` takes it; `ANFS_PPM_BREW_AUTOREMOVE=true` lets brew do it). The run
  ends with the `ppm install` that puts it back.
- `ppm remove --by <claim>` lets go of that claim the same way (`stm remove <stack>` does): what
  you also installed by hand stays.
- `ppm install --if-missing` leaves a package already installed as it is (any version) and only
  adds the claim; what is missing is installed. `stm install` passes it for a stack.
- `ppm prune` removes what nobody asks for any more, such as the dependencies of a package you
  removed (`-n` prints the plan, as `ppm remove -n` does).
- A package whose source no longer has it (`gone` in `ppm list`) is removed from its tracker.
- One ppm run at a time changes what is installed; another waits up to 10 seconds, then stops
  with 75.

## Updates

`anfs source pull` pulls every source repo, and **skips any repo with uncommitted changes**. That is
the point rather than a limitation: a source repo is usually one you are editing, and silently
merging into a dirty working tree is a good way to lose work. A skipped repo stays stale and is
retried next time.

`ppm install` updates repos on its own, but only those older than `ANFS_UPDATE_CACHE_DURATION`
(24 hours by default), so an install is not a network round trip for every repo every time.

## A Package That Needs a Newer anfs

A package can say which anfs it needs, `meta: {anfs: {min: X.Y.Z}}`. On an older anfs, `ppm
install` stops before anything changes, naming each such package, and offers the upgrade when the
version wanted is there, the way this anfs was installed:

- Homebrew (the anfs on PATH is a keg under `brew --prefix`): when the tap's formula is new enough,
  `brew upgrade anfs-io/tap/anfs-core`, with the doors' formulas installed (`anfs-io/tap/anfs-agents`,
  `anfs-io/tap/anfs-fleet`; Homebrew's owner only). A formula that looks too old is looked
  at again after a `brew update` (asked; `-y` runs it). After the upgrade the source `anfs/kernel`,
  when it follows a release's tag, moves to the new one (`anfs source update anfs/kernel
  ref=v<new>`, `anfs source pull anfs/kernel`), so the packages are the installed anfs's.
- A source checkout (core's `distro/` in a source anfs lists, `anfs/kernel`): when the source's
  upstream, after a fetch, carries it, `anfs source pull anfs/kernel` then `ppm install
  anfs/core`, and only it: `next: ppm upgrade` brings the rest. A source that follows a ref (`ref:
  v<version>`) is not moved by it, so nothing is offered.

It asks at a terminal; `-y` upgrades without asking; with neither it exits 77 with the question.
The new ppm then runs the same command line, once: if that anfs is still too old it stops. Where
the upgrade cannot happen (`-n`, a version not there yet, an anfs installed some other way) it
stops as before, saying why and, for Homebrew or a checkout, what to run. A version compare that
gives no answer stops the install too (it fails closed), rather than letting the package through.

## Events

Each package layer ppm installs or removes is one event in anfs's event log, in the machine scope
(`anfs event ls --type 'package.*'`; anfs-ui's events page): `package.installed` (subject
`<source>/<package>`; data `package`, `source`, `version`, and `from`, the version before, empty
when it is new; a reinstall is one too), `package.removed` (`version`, the one removed; `implode`
logs one per package) and `package.failed` (`step`: `manifest`, an invalid `package.yml`; `link`,
something in the way; `pre_remove`, a hook refused; and `error`). Not per file, and nothing for
`-n`, `list`, `show` or a layer that was not installed. Logging an event never fails ppm, and
`ANFS_EVENT_LOG=off` turns it off. core's AGENTS.md, "Events".

## Declared Software, Not Installed Software

A package declares what it needs — Homebrew formulas, casks, distro packages, mise tools — in
`package.yml`, and ppm installs the missing ones in one batch per manager before any of the
package's hooks run. Hooks exist for the things that genuinely require code (starting a service,
generating a config file, running a vendor installer), not for installing software.

The reason for the split is that declarations can be reasoned about and hooks cannot: ppm can batch
them into a single sudo prompt, skip a package whose platform doesn't match, tell a non-owner which
formulas to ask the Homebrew owner for, and remove exactly what it installed when the package goes
away. A hook that shells out to `brew install` gives up all of that.

## Upgrading

`ppm install` installs what is missing and never upgrades. `ppm upgrade` brings what the installed
packages brought in up to date, and only that: ppm knows which package brought what, which is the
one thing it adds over `brew upgrade`. Software no package declares stays brew's (`brew upgrade`).

- A package whose source has a newer version (`outdated` in `ppm list`) is installed again first,
  as `ppm install` would; who asked for it does not change. Versions compare as semver, so a
  pre-release is below its release: `0.50.0` < `0.51.0-dev.1` < `0.51.0-dev.10` < `0.51.0`.
- The brew formulas and casks the packages declare: `brew outdated`, then one `brew upgrade`
  (Homebrew's owner only; a non-owner is told what to ask the owner for). A formula pinned in brew
  stays pinned. A cask that updates itself is left to itself unless `--greedy`, as in brew.
- The mise tools the packages' tomls name, within what the toml asks for (`node = "22"` moves
  within 22; an exact version never moves): `mise outdated`, then one `mise upgrade`.
- What only a package's own code can bring (a vendor installer: anfs/herdr's herdr-core) is its
  `upgrade` hook. A package without one is left as it is.
- The system's packages (apt, dnf) only with `--system`: that is the whole host, with sudo.

`ppm upgrade pcm` is pcm's and its installed dependencies' (podman, varlock). `ppm upgrade -n`
asks only read-only questions and prints what waits as two lists, exactly as the lists print them:
the packages are `ppm list --status=outdated` (VERSION, the installed one; LATEST, the source's),
the software is `ppm software list --status=outdated` (and what a brew pin holds). `--json` is one
object, `{"packages": [...], "software": [...]}`, each array that list's `--json`. A run prints a line per thing upgraded, a
summary and, when something failed, `next: ppm upgrade -v <package>`; brew's, mise's and the
hooks' output is in the run's log (`-v` shows it). It exits 1 when anything waiting was not
upgraded. Each upgrade is recorded in the tracker of the package that brought it
(`upgraded.<kind>.<name>`: the version and when), and `ppm show` says it.

First (not with `-n`), a run clears what an old host left, asking nothing, a line each (`ppm
__tidy` is the same step, for install.sh's rerun):
- A package its source renamed (anfs-mku3m: anfs/anfs is anfs/core, anfs/anfs-temp anfs/agents):
  the old name is a stub (`meta: {renamed: <new>}`, `depends: [<new>]`), and the installed old
  name is folded into the new one, no hook run: its tracker (merged into the new one's when an
  older ppm already installed it through the stub), who asked for it, the records that name it
  (claims, callbacks, backups, stacks') and its links, made again into the new package (`renamed`).
  A layer of the old name in your own source waits (said, with the `git mv` that renames it)
  until your source renames it too. A formula its tap renamed (`formula_renames.json`, which `brew
  update` follows) is renamed in what the trackers say ppm installed.
- A package installed whose source has it no more (`ppm list`'s `gone`: stack/op, renamed
  anfs/1password): its links that still point into where it was, dangling or not, and its tracker
  go; no hook runs, its software stays. A path another installed package records now is left, and
  anything else at one of its paths (a file of yours, a link elsewhere) is left and named. `ppm
  remove` of a gone package unlinks the same way.
- A plain directory in a skills folder from before psm, named as a source's skill (`psm
  __adopt`): a copy of the skill (its files as the source has them now or had them, old psm's
  copies), it is moved into psm's backup and linked (`psm install`); anything else (your own change)
  is left and named on every run until you move it.

## The Software Packages Bring In

`ppm software list` (`ls`) is everything the installed packages bring in, one row per thing: the
brew formulas and casks they declare, the mise tools their linked tomls name, what their upgrade
hooks bring (`upgrade_check`'s lines; a package whose hook has no check is one `unknown` row), and
their system packages. Its columns are SOFTWARE, STATUS (`current`, `outdated`: `ppm upgrade`
brings it; `missing`: declared, not installed; `pinned`: brew pin holds a newer one; `unknown`:
its manager could not say), KIND (`brew`, `cask`, `mise`, `hook`, `system`), VERSION (installed),
LATEST and PACKAGES (every installed package that declares it); `--json` adds `by_ppm` (`true`
when ppm installed it: the tracker's `installed_deps`, every mise tool and hook thing). It is a
list like any other, so `ppm software ls --kind=cask`, `--status=outdated`,
`--packages=anfs/pcm`, `--json` and completion all work. It asks only what `ppm upgrade -n` asks
(`brew list`, `brew outdated` without auto-update, `mise ls`, `mise outdated`, `upgrade_check`,
`dpkg-query` and `apt list --upgradable`), and `ppm upgrade` is built on the same rows, so the two
never disagree.

## Homebrew Ownership

Homebrew allows one owner per prefix. ppm treats that as a fact about the machine: the owner
installs and upgrades formulas, everyone else uses them. Second users need no sudo and get a clear
message naming the command the owner has to run, instead of a permission error from deep inside
`brew`.

## Shell Integration

Packages contribute shell snippets in three tiers, and ship only the ones they need:

| Where | Sourced by | For |
| --- | --- | --- |
| `~/.config/sh/` | bash and zsh | everything that parses in both: aliases, exports, PATH, functions, completions (`anfs_complete`), activation (`mise activate $ANFS_CLI_SHELL`) |
| `~/.config/zsh/` | zsh | only what won't parse in bash: glob qualifiers, `${(f)...}`, `vared`, `add-zsh-hook` |
| `~/.config/bash/` | bash | only what won't parse in zsh |
| `~/.config/fish/conf.d/` | fish itself | fish, which autoloads the directory |

Portable code goes in the first tier, which is what stops every package from triplicating the same
aliases into per-shell files. Each rc sets `ANFS_CLI_SHELL` (`zsh` or `bash`) for the one-word
differences.

Every file is in a band directory, named for when it loads: `00-env/` (exports, PATH, mise's
activation), `10-lib/` (functions other snippets call as they load), `20-tools/` (a tool's setup,
most files), `30-ui/` (keys, prompt), `80-user/` and `90-local/` (yours, last). core's shell
loader (`lib/anfs/shell.sh`, `anfs_shell_load`, which `eval "$(anfs shell init <shell>)"` runs)
loads them band by band, and in each band `sh/` and then the shell's own tier, and nothing outside
a band (core's AGENTS.md, "Shell Integration").

This package's own snippet defines `ppm` as a shell function wrapping the script, for the two
things a subprocess cannot do to the shell that started it: `ppm cd` changes your directory, and a
successful `install`, `remove` or `source pull` reloads your shell configuration, so a newly
installed package's aliases and completions work immediately instead of after the next login.

The shell *rc* files themselves belong to a shell package (`anfs/zsh`, `anfs/bash`), never to this
one. ppm must work on a machine with no shell package installed, so it ships snippets and lets
whoever owns `.zshrc` decide to source them. The dependency only runs one way: this package's
snippets use helpers from `anfs/zsh` when they are present and degrade silently when they are not.

This package also ships mise's activation, because mise is part of ppm's bootstrap rather than a
package: `install.sh` installs it alongside `yq`. Packages therefore declare the mise
*tools* they want and never depend on mise itself.
