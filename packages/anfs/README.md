# anfs — the toolkit's own package

The `anfs` command and everything the tools share:

| Linked to | What |
| --- | --- |
| `~/.local/bin/anfs` | `anfs src` (and `anfs src install <source>`; `anfs src rename [-n] <old> <new>`, below; `anfs src push [source...\|--all] [-n]` pushes the current branch of each source ahead of its upstream, plain `git push`, one row each, pushed once more when the pre-push hook bumped versions and said `bumped: push again`), the stacks (`anfs list|show|install|remove|path`), `anfs implode`, `anfs iso` (the `iso` tool below) |
| `~/.local/bin/iso` | the ISO catalog and the store every tool shares (`lib/anfs/iso.sh`): `iso ls\|pull\|rm\|path\|prune\|add\|update\|show`, and `iso catalog ls\|rm\|sources`; `ISO_ARCH` (amd64) is what an id means, in `~/.config/iso/iso.env`. pmm and ventoy call the library, not the command |
| `~/.local/lib/anfs/` (one link: a library a pull brings is there at once) | the libraries every tool sources: `platform.sh` (`platform`, `os`), `link.sh`, `manifest.sh` and `files.sh` (how packages and spaces are placed: links, `links:`/`files:`/`platforms:`, copies), `paths.sh` (where everything lives, and every tool's settings: `anfs_load_conf`), `sources.sh` (the source lists), `rename.sh` (`anfs src rename`: a source's new alias through every record and link), `repo.sh` (one clone at one path: clone, state, pull, ssh, push; and the `push` command `anfs src` and `wsm repo` share), `resolve.sh` (the one lookup library: finding definitions in a tool's local origin and the sources, ordering them by dependency), `stacks.sh` (stacks: the manifest, install and remove, the record), `iso.sh` (the ISO store, its catalog and the `iso` commands) |
| `~/.config/anfs/system.yml` | the default sources (`anfs src ssh` switches a clone's `origin`, never this list: its URL is only used for the first clone; `anfs src list` shows the origin) |
| `~/.config/anfs/anfs.env` | anfs's own settings (`ANFS_*`, shared by the tools) and Homebrew's, each documented with its default; each tool ships its own `~/.config/<tool>/<tool>.env` |
| `~/.config/sh/10-lib/anfs.sh` | the shell wrapper that reloads the shell after `anfs install`, `remove` and `src install` |

**Reporting a bug** in any anfs tool: `anfs report` (`lib/anfs/report.sh`). It builds the issue
(title, what was expected, what happened, steps, and `anfs report diag`'s block: versions, each
source's commit and state, installed packages, the log's recent failures) and files it where
`ANFS_REPORT_TO` says: `github` (the default; the repo of the source owning `--package`, after a
duplicate search and a yes) or a markdown file (appended as `## r-<date>-<n> <title>` with
`Status: open`). A file in a chorus format-2 project (its README's `chorus-format: 2`, or `items/`
and `units/`) is not appended to: each report is an item of the project (`items/<id>-<slug>.md`,
kind bug, `report:` and `aka:` its id; the id from `chorus new item` when chorus is installed),
its close, reopen and note the item's `state:` and a `## Log` line; a report already migrated is
updated, not filed again. Only the hub of a bus (core/nats's link.env), or a host alone, writes
into the project: a leaf's reports reach it as `report.filed` events and the hub's anfsd writes
them. It prints the report's id. Then:

```bash
anfs report check                       # can this machine file one (ok/fail per item; exit 1 on a fail)
anfs report status <id>                 # open, closed, fixed, or available (the fix is in this host's checkout)
anfs report ls [--status=open]          # ID STATUS PACKAGE TITLE AGE of the reports where they are filed
anfs report wait <id> --timeout 3600    # until available (0) or the timeout (1)
anfs report close <id> --commit <sha>   # whoever merges the fix: recorded, and the issue closed
anfs report close <id> --reason TEXT    # closed with no fix (not a bug); status says closed
anfs report reopen <id> [--reason TEXT] # a close that was wrong
anfs report note <id> --body-file F|-   # a note added (anfsd: the same tests failed again on main)
```

The core skill `anfs-bug-report` is how an agent uses it: it reproduces the bug minimally, runs
`anfs report` with the fields (never choosing where it goes, never calling `gh`), keeps the id,
runs `wait` in the background; invoked with no bug in hand (`/anfs-bug-report check`) it runs
`anfs report check`. Install it like the other core skills: `psm install core/anfs-bug-report`.

`anfs interaction note --kind relay --layers anfs,cnfs --what "..." [--why --cost --rot --link]`
notes a candidate for a structured exchange between agents or layers, one line in
`~/.local/state/anfs/interactions/<YYYY-MM>.jsonl`; `anfs interaction ls` lists them. The core
skill `anfs-interactions` tells an agent when (`psm install core/anfs-interactions`).

It depends on `ppm` (what `anfs src install` and the stacks run) and nothing else. The rest of
the toolkit — `pcm`, `psm`, `wsm` and the `podman`, `varlock` and `node` they run on — is the stack
`core/system`: `anfs install system` installs it (install.sh does), `anfs implode` removes it.

**Customizing it.** Your own repo's `anfs` package (`<you>/anfs`, which `anfs onboard` creates; `<you>` is its
name, never `user`) is
a layer of this one: its `user.yml` holds your sources (and an `anfs.env` there would replace this
one whole). This machine's values go in `~/.config/anfs/anfs.local.env` (each tool's in
`~/.config/<tool>/<tool>.local.env`). The environment wins over both files. `anfs config list`
shows anfs's settings and where each is from, `anfs config list --all` every installed tool's, and
`<tool> config set NAME=value` writes that tool's local file.

**Source lists.** `~/.config/anfs/user.yml` (yours: `anfs src add`, `remove`, `set-url` and `ssh` edit it, or
a link into your repo) and `system.yml` (shipped), read in that order, in the shape of a
space.yml's repos; the order is priority:

```yaml
sources:
  rjayroach: {url: git@github.com:rjayroach/anfs}
  lgat:      {url: git@github.com:lgat-io/anfs, active: false}
  mine:      {url: ~/dev/mine}          # a local path: linked, never pulled
```

An **inactive** source (`active: false`; `anfs src add --inactive`) is cloned and updated like the
rest (`anfs src update`), but a bare name never reaches what it defines: `lgat/solana`, `lgat/rails`
do, `solana` does not, so none of its package layers is installed on the host by a bare name (an
`anfs` install takes no `lgat/anfs`). A bare dependency of one of its own definitions is still found
in it. `anfs src list` has an ACTIVE column.

The old format (`user.list`, `system.list`: one `<git-url-or-path> [alias]` per line) is still
read when the `.yml` beside it is not there, every source active, so a host keeps working until
it is converted; nothing writes it (`anfs src add` says to convert first) and nothing converts
it. To convert a host: `ppm install -f core/anfs` (links `system.yml`; the old `system.list` link
goes), then write your repo's `packages/anfs/home/.config/anfs/user.yml` from its `user.list`
(each line `<url>  <alias>` becomes `<alias>: {url: <url>}`, in the same order), `git rm` the
`user.list`, and `ppm install -f <your alias>/anfs`. Without a repo of your own, write
`~/.config/anfs/user.yml` itself and remove `user.list`.

**Changing a source's URL.** `anfs src set-url <alias> <url>` rewrites your list's entry in one
write, its place and `active:` kept (an old-format `user.list` is refused with the convert message;
a source only `system.yml` lists is not edited). A clone of the old URL has its origin follow a
git URL (another origin is its own: left, and said); a source whose directory is a link to a
checkout elsewhere keeps its origin; a directory is linked.

**Renaming a source.** `anfs src rename [-n] <old> <new>` gives a source another alias and takes
everything the host keeps about it along (`lib/anfs/rename.sh`): the clone (`sources/<old>` to
`sources/<new>`; one already moved by hand, `sources/<old>` left a link to `sources/<new>`, is
finished), your list's key (an old-format `user.list` is refused with the convert message), every
record and claim naming `<old>/<name>` (ppm's trackers moved to `installed/<new>/` and merged with
one an `install -f` under the new name made, every tracker's `by:` labels: `dep:`, `stack:`,
`container:`, any `--by`; `claims.yml`, the backup manifest; anfs's callbacks and stack records;
psm's `skills.yml`; pmm's machine `state.yml` image), the spaces root's `<old>` directory, and every
link into the clone, made again relative into `sources/<new>`. Nothing is installed or removed and
no hook runs. `-n` prints the plan; `--json` one line per change. Refused when `<new>` is another
source (another clone at `sources/<new>`, or listed with another URL), when only the shipped
`system.yml` lists `<old>`, or when both names have an installed stack of one name; 69 when nothing
names `<old>`. A run that stops half way leaves `sources/<old>` a link to the clone, and running it
again finishes it.

`tests/` holds the bats suites for `lib/anfs` (see AGENTS.md, Testing); the end-to-end round
trips are in the anfs-dev source.

**Events** (`lib/anfs/events.sh`): `anfs_publish` appends one CloudEvent per line to
`~/.local/state/anfs/events/<space id>/<YYYY-MM>.jsonl` (`host/` outside any space); `anfs report`
emits `report.filed` and `report.closed`, `anfs src update` `source.updated`, ppm `package.*`. `anfs events ls [SPEC...] [--all]` reads every space and
the host scope (SPECs resolved by wsm), with `--type`, `--subject`, `--since`, `--by`, `--after`,
`--json`, and `-f [--once]` to follow or wait. `ANFS_EVENTS=off` turns it off. AGENTS.md "Events".
