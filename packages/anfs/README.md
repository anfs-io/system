# anfs — the toolkit's own package

What of anfs goes in your home. The `anfs` command, `ppm` and the library every tool sources are
the installed anfs's (core's `distro/`, which the `anfs` formula installs: `<prefix>/bin/{anfs,ppm}`,
`<prefix>/lib/{anfs,ppm}`; `ANFS_LIB` names another library, for every tool and, from
`anfs.local.env`, the services):

| Where | What |
| --- | --- |
| `anfs` (the installed anfs's) | `anfs setup` (clones the sources and installs the base: install.sh's last step), `anfs src` (and `anfs src install <source>`; `anfs src rename [-n] <old> <new>`, below; `anfs src push [source...\|--all] [-n]` pushes the current branch of each source ahead of its upstream, plain `git push`, one row each, pushed once more when the pre-push hook bumped versions and said `bumped: push again`), the stacks (`anfs list|show|install|remove|path`), `anfs implode`, `anfs iso` (the `iso` tool below) |
| `~/.local/bin/iso` | the ISO catalog and the store every tool shares (`lib/anfs/iso.sh`): `iso ls\|pull\|rm\|path\|prune\|add\|update\|show`, and `iso catalog ls\|rm\|sources`; `ISO_ARCH` (amd64) is what an id means, in `~/.config/iso/iso.env`. pmm and ventoy call the library, not the command |
| `lib/anfs/` (the installed anfs's) | the libraries every tool sources: `platform.sh` (`platform`, `os`), `link.sh`, `manifest.sh` and `files.sh` (how packages and spaces are placed: links, `links:`/`files:`/`platforms:`, copies), `paths.sh` (where everything lives, and every tool's settings: `anfs_load_conf`), `sources.sh` (the source lists), `rename.sh` (`anfs src rename`: a source's new alias through every record and link), `repo.sh` (one clone at one path: clone, state, pull, ssh, push; and the `push` command `anfs src` and `wsm repo` share), `resolve.sh` (the one lookup library: finding resources in a tool's local origin and the sources, ordering them by dependency), `stacks.sh` (stacks: the manifest, install and remove, the record), `iso.sh` (the ISO store, its catalog and the `iso` commands) |
| `~/.config/anfs/sources.yml` | this machine's sources, written by `anfs src` only (below, "Source lists"); `~/.config/anfs/sources/<org>.yml`, the organisations' declarations, links `anfs src` makes; the tool's own list is `lib/anfs/default-sources.yml` (the installed anfs's, read-only) |
| `~/.config/anfs/anfs.env` | anfs's own settings (`ANFS_*`, shared by the tools) and Homebrew's, each documented with its default; each tool ships its own `~/.config/<tool>/<tool>.env` |
| `~/.local/bin/anfs-hooks` | `anfs hooks status\|install\|uninstall [repo...]`: wires a repo (a source's alias or a path; none: `ANFS_HOOKS_REPOS`) to core's git hook runner through its own `core.hooksPath`, never the global one; a repo with a hooksPath of its own is left alone, one on anfs-dev/dev's old `~/.config/git/ppm-hooks` is moved |
| `lib/anfs/git-hooks/` | the git hook runner: the repo's own `.git/hooks/<hook>`, then each package's piece, `~/.local/lib/anfs.d/<package>/hooks/<hook>` (`git config anfs.hook.<package> off` skips one); core/anfs's are pre-commit (manifests, bands, the layering check where a repo has `.layering-allow`) and pre-push (patch bumps where `git config anfs.bump patch`) |
| `~/.local/bin/anfs-work` | `anfs work`: jobs, one piece of work in its own git worktrees under `~/work` (below, "Jobs: anfs work") |
| `~/.config/sh/10-lib/anfs.sh` | the shell wrapper that reloads the shell after `anfs install`, `remove` and `src install` |
| `lib/anfs/shell.sh` | the shell loader, `anfs_shell_load <root> <shell> [band...]`: a root's `{sh,<shell>}/<band>/` snippets band by band (the one place the band order is written); `anfs shell init <zsh\|bash>` prints the line an rc evals to run it over `~/.config`, with Homebrew's environment and `~/.local/bin`. anfs writes into no rc |

**Reporting a bug** in any anfs tool: `anfs report` (`lib/anfs/report.sh`). It builds the issue
(title, what was expected, what happened, steps, and `anfs report diag`'s block: versions, each
source's commit and state, installed packages, the log's recent failures) and files it where
`ANFS_REPORT_TO` says: `github` (the default; the repo of the source owning `--package`, after a
duplicate search and a yes) or a markdown file (appended as `## r-<date>-<n> <title>` with
`Status: open`). A file in a docs store (core/dsm's format 2: its `.anfs/store.yml`, or `items/`
and `units/`) is not appended to: each report is an item of the store (`items/<id>-<slug>.md`,
kind bug, `report:` and `aka:` its id; the id from `dsm new item` when dsm is installed), its
close, reopen and note the item's `state:` and a `## Log` line; a report already migrated is
updated, not filed again, and `anfs report ls` lists the store's items with a `report:` (dsm list)
beside this host's records. Only the hub of a bus (core/nats's link.env), or a host alone, writes
into the store: a leaf's reports reach it as `report.filed` events and the hub's anfsd writes
them. It prints the report's id. Then:

```bash
anfs report check                       # can this machine file one (ok/fail per item; exit 1 on a fail)
anfs report status <id>                 # open, closed, fixed, or available (the fix is in this host's checkout)
anfs report ls [--status=open]          # BUG STATUS PACKAGE TITLE AGE of the reports where they are filed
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

`anfs notify "<title>" "<message>"` is the toolkit's one notifier: an OS notification to you at
this host, through `ANFS_NOTIFY_CMD` when it is set (run by `sh`, the text in `ANFS_NOTIFY_TITLE`
and `ANFS_NOTIFY_MESSAGE`, never on its command line), else terminal-notifier when it is on PATH
(preferred: osascript exits 0 even when macOS hides its notification) or osascript on macOS, and
notify-send with your session bus on Linux. `ANFS_NOTIFY=off` drops them on this host. Each one
sent, dropped or failed is a line of the log with the reason (`anfs log anfs`); `-n` says which
notifier it would use. anfsd runs it for the bus's events a space turns on in its `rules:`
(`- {on: report.filed, notify: person}`): none is on until a space does (core/anfsd's README).

`anfs rpc [--grant read|write]` is the toolkit as an API, for a program (the dashboard) rather
than a person: JSON-RPC 2.0, a request per line on stdin, an answer per line on stdout
(`{"jsonrpc":"2.0","id":1,"method":"ppm.list"}`; `"stream":true` sends each line as it comes,
`"yes":true` answers yes). Each tool's commands are its methods, with params by name; `rpc.discover`
lists them all (an OpenRPC document, each with its grant, its tool, package and source, its
result, and whether it is `stable` or `experimental`, `cli_cmd --stable` saying so; each tool's
summary). Every method is experimental for now: it may change in any release. A stable one
breaks only with a release note before 1.0, and only in a major release from 1.0. It runs only the toolkit's tools, and
the tools of a package that opens them (`meta: {rpc: true}`), never a shell; a write needs `--grant
write`, and which commands are reads each tool declares (`cli_cmd --read`); one that needs a person
at a terminal (`cli_cmd --terminal`: signing in) is never run, and answers 77 with the command to
run. `anfs.detach` answers at
once and runs its commands after the connection is gone, in order, each only when the one before
succeeded (the dashboard's Restart stops the very container that asked); `anfs.detached` says how
they went (`running`, `ok`, `failed` with the error); `anfs.version` the installed versions, and
`version`, the API's, which an SDK checks. A socket-activated listener
(launchd, systemd) puts it in reach of a container whose `container.yml` asks for it (`toolkit:
read` or `toolkit: write`). `anfs help rpc`; core AGENTS.md, "The toolkit API", has every rule.

It depends on `ppm` (what `anfs src install` and the stacks run) and nothing else. The rest of
the toolkit — `pcm`, `psm`, `wsm` and the `podman`, `varlock` and `node` they run on — is the stack
`core/system`: `anfs install system` installs it (install.sh does), `anfs implode` removes it.

**Customizing it.** Your own repo's `anfs` package (`<you>/anfs`, which `anfs onboard` creates; `<you>` is its
name, never `user`) is
a layer of this one: an `anfs.env` there would replace this one whole. Your sources are never in a
package: they are `~/.config/anfs/sources.yml`, written by `anfs src`. This machine's values go in `~/.config/anfs/anfs.local.env` (each tool's in
`~/.config/<tool>/<tool>.local.env`). The environment wins over both files. `anfs config list`
shows anfs's settings and where each is from, `anfs config list --all` every installed tool's, and
`<tool> config set NAME=value` writes that tool's local file.

**Source lists.** Three layers in the shape of a space.yml's repos, merged lowest first
(`lib/anfs/sources.sh`): the tool's own (`lib/anfs/default-sources.yml`: stack, then core; a
release changes it, nobody edits it), each organisation's declaration
(`~/.config/anfs/sources/<org>.yml`, a link `anfs src update` makes to the `sources.yml` at the top
of that org's `.anfs` checkout, read when this machine's list names the `.anfs`; the repos it names
are cloned in the same run), and this machine's `~/.config/anfs/sources.yml`, which starts empty,
is written by `anfs src` only (`add`, `remove`, `rename`, `set-url`, `set-ref`, `set-priority`,
`set-resolve`, `set-ui`, `ssh`) and overrides the rest:

```yaml
sources:
  rjayroach: {url: git@github.com:rjayroach/.anfs, priority: 1}
  lgat:      {url: git@github.com:lgat-io/anfs, resolve: explicit, priority: 2}
  mine:      {url: ~/dev/mine}          # a local path: linked, never pulled
  core:      {ref: v0.50.0}             # an override of the tool's core: no url, its place kept
```

An entry of a higher layer is the same source as a lower one's when it has its alias or its url
(any form of a git URL): it overrides what it states, its alias too (a label override). `priority:`
is a plain number, only in this machine's list, lower wins (1 over 2); the sources with one come
first, then the rest by layer (this machine's, the organisations', the tool's) and listed order.
`anfs src list` has RESOLVE and PRIO columns; `--json` has `layer`, `org`, `priority`, `resolve`
and `ui` (the `ui:` map, an object), and `anfs src show` says each.

An **explicit** source (`resolve: explicit`; `anfs src add --explicit`, `anfs src set-resolve
<alias> explicit`; `auto`, the default, is the other) is cloned and updated like the rest (`anfs src
update`), but a bare name never reaches what it defines: `lgat/solana`, `lgat/rails` do, `solana`
does not, so none of its package layers is installed on the host by a bare name (an `anfs` install
takes no `lgat/anfs`). A bare dependency of one of its own resources is still found in it.

**Migrating a host.** The lists before these layers (`user.yml`, `system.yml` in `~/.config/anfs`)
are not read: every tool warns while they are there. `anfs src migrate` writes `sources.yml` from
`user.yml` once (its order becomes priorities 1..n; aliases, URLs and refs kept; `active: false` is
`resolve: explicit`; a ref-only entry stays an override), links each organisation's declaration,
and takes both files away (a link removed, a plain file moved to `~/.local/state/anfs/migrated/`).
It refuses when `sources.yml` lists sources already.

**Changing a source's URL.** `anfs src set-url <alias> <url>` rewrites this machine's entry in one
write, its place, priority and `resolve:` kept (a source of a lower layer gets an entry with the url
there; its list is not edited). A clone of the old URL has its origin follow a
git URL (another origin is its own: left, and said); a source whose directory is a link to a
checkout elsewhere keeps its origin; a directory is linked.

**Following a tag or a branch.** A source can follow a ref: `ref: v0.50.0` (a tag) or `ref:
release` (a branch) in its entry, in any layer. `anfs src update` then fetches the tags (the ones
the remote deleted go: `--tags --prune-tags`) and checks a tag out detached at it, or a branch
tracking origin's, pulled as any branch is. With no ref a source is on its default branch, as
always (one left detached by a ref taken off goes back to it). `anfs src add --ref <ref> <url>`
writes one; `anfs src set-ref <alias> <ref>` sets it on a source you have, in one write, and
`anfs src set-ref --unset <alias>` takes it off. A source of a lower layer (core, stack) gets a
ref-only entry in this machine's list, `core: {ref: v0.50.0}`, which keeps its place in priority. A
detached source with commits no branch or tag has is not moved: they are named, with how to keep
them. `anfs src list`'s BRANCH is the tag a source is at, `--json` has `ref`, and `anfs src show`
says the ref and whether it is checked out. This is how a host follows anfs's stable release
(`v0.50.0`) while another stays on main.

**Renaming a source.** `anfs src rename [-n] <old> <new>` gives a source another alias and takes
everything the host keeps about it along (`lib/anfs/rename.sh`): the clone (`sources/<old>` to
`sources/<new>`; one already moved by hand, `sources/<old>` left a link to `sources/<new>`, is
finished), this machine's list's key (a source of a lower layer gets an entry with its url under the
new alias: a label override), every
record and claim naming `<old>/<name>` (ppm's trackers moved to `installed/<new>/` and merged with
one an `install -f` under the new name made, every tracker's `by:` labels: `dep:`, `stack:`,
`container:`, any `--by`; `claims.yml`, the backup manifest; anfs's callbacks and stack records;
psm's `skills.yml`; pmm's machine `state.yml` image), the spaces root's `<old>` directory, and every
link into the clone, made again relative into `sources/<new>`. Nothing is installed or removed and
no hook runs. `-n` prints the plan; `--json` one line per change. Refused when `<new>` is another
source (another clone at `sources/<new>`, or listed with another URL), or when both names have an
installed stack of one name; 69 when nothing
names `<old>`. A run that stops half way leaves `sources/<old>` a link to the clone, and running it
again finishes it.

## Jobs: anfs work

`~/.local/bin/anfs-work`, run as `anfs work` (core AGENTS.md, "Commands from packages"; `anfs
work cd` is `~/.config/sh/10-lib/anfs.sh`'s function). It is core/anfs's because anfsd's dispatch
runs a rule's `job:` in a job, on any host (anfs-7834: it was anfs-dev/dev's; this package's
`replaces: [dev]` takes the link over from an old install of that package).

Work on the toolkit is done in jobs, never in the checkouts under `~/.local/share/anfs/sources/`:
those are the live install (the tools on PATH are linked from them) and stay on main. A job is a
directory holding a git worktree of every repo the work touches, all on one branch named for the
job:

```
~/work/                       $ANFS_WORK_HOME (the environment only, never a settings file), default ~/work
  <job>/                      the job's name is the branch's name
    core/  stack/  anfs-dev/  worktrees of the clones under sources/, named by alias
    docs/                     a worktree of a repository a space clones
    .job.yml                  what the job is: branch, number, created, and each repo's origin,
                              base commit and main branch
```

```
anfs work new <job> [repo...] [--from REF]   worktrees on a new branch <job> (default repo: core)
anfs work add <job> <repo...>                another repo joins the job, on the same branch
anfs work list                               JOB BRANCH REPOS STATUS NUMBER (keys: job, branch,
                                             repos[], status, number)
anfs work show <job>                         each repo: path, branch, ahead of main, dirty; the env
anfs work path <job> [repo]                  the job's directory, or one repo's worktree
anfs work cd <job> [repo]                    the same, through the shell function in sh/10-lib/anfs.sh
anfs work env <job>                          the isolation variables, as export lines
anfs work run <job> [repo] -- <cmd...>       a command with them set, in the job's directory or
                                             a repo's worktree (run a core -- bats packages/...)
anfs work remove [-f] [-y] <job>             worktrees, merged branches, the directory
```

- A repo is a source's alias (`core`, `stack`, `anfs-dev`, `rjayroach`) or the name of a repository an
  installed space's `space.yml` clones (`docs`, found through `wsm repo ls --json`: its `path`
  ends in the name and its `dir` is a clone). A source that is a local path, or has no git, is refused, and so is a job name that
  is not a branch name, has a `/` or is `main` or `master` (64). A job that exists is 73.
- `new` cuts each branch from REF, default the repo's main (a branch of that name that exists
  already is checked out as it is), and moves a source still on anfs-dev/dev's old hooks
  (`~/.config/git/ppm-hooks`) to core's runner (`anfs hooks`); it wires no other hooks. It never
  pushes and never commits.
- A job's state is the worst of its repos': `missing` (the worktree is gone), `dirty`, `ahead N`
  (commits not in main, summed), `clean` (nothing done yet), `merged` (its commits are in main).
  Commits are counted on the branch `<job>` in the origin as well as at the worktree's HEAD, so a
  worktree that is gone or was switched to another branch does not hide them.
- `remove` refuses a dirty worktree, a branch with commits not in main, and files in the job's
  directory that are in no worktree (notes, logs; not an empty directory, nor Claude Code's `.claude/.cc-writes`). `-f` lists what would be lost and asks
  (`anfs_confirm`; `-y` does not ask). It deletes each branch that is merged into main (with
  `-f`, the others too), the directory and the job's `TMPDIR` and `PMM_SOCK_DIR`, so the next job
  of that number starts empty.
- The number is chosen under a lock (`$ANFS_WORK_HOME/.numbers.lock`), so jobs made at the same
  moment get different ones.

### Isolation: what a job's tests may share

Each job gets a number at `new`, the lowest free one from 1, kept in `.job.yml`. `anfs work env`
and `run` derive from it, and core's test helpers and e2e scripts use these when they are set:

| Variable | Value | Why |
| --- | --- | --- |
| `ANFS_WORK_JOB` | the job's name | so a helper can tell it runs inside a job |
| `ANFS_WORK_NUMBER` | the job's number | names that must differ per job (the harness's containers) |
| `ROUNDTRIP_SRC_ROOT` | `~/work/<job>` | the round trips test this job's trees |
| `PMM_SOCK_DIR` | `/tmp/pmm-work-<uid>-<n>` | never the live `/tmp/pmm-<uid>` |
| `PMM_SSH_PORT_BASE` | `2222 + 100 × n` | two jobs' machines never want the same port |
| `TMPDIR` | `/tmp/anfs-work-<uid>-<n>` | temp homes are found and cleaned per job |

- The round trips take a source the job does not hold (of `core`, `stack` and `anfs-dev`) from the installed
  sources, by alias.
- The ISO store (`~/.cache/anfs/isos`) is shared and read-only to every test: an ISO downloads
  once. The bats helpers use a temp one; only an e2e reads the real store.
- tart allows two macOS guests in all, and the live install may be using one: `roundtrip-macos`
  takes a host-wide lock (`$ANFS_STATE_HOME/work/tart.lock`) and says who holds it.
- podman is shared: the harness adds `ANFS_WORK_NUMBER` to its containers' names.
- No test in any of core's suites may name `/tmp/pmm-$(id -u)`, a real `*_HOME` or use a broad
  `pkill`; a bats test in core's anfs suite (`isolation.bats`) greps for them.

### Trying a job's code on live data: `ANFS_WORK`

`ANFS_WORK=<job> <tool> ...` runs the job's copy of an installed tool (`pcm`, `ppm`, `anfs work`,
stack's tools, ...), with the job's libraries, against this machine's real sources, settings and
data: `ANFS_WORK=config-03 pcm list`. It says `anfs: running job <job>` once on stderr. A tool the
job has no copy of runs as installed (with the job's `lib/anfs` when the job has core); a job that
does not exist is exit 64. It is read from the environment only, never a settings file. Anything
the command changes is changed for real, so it is for trying a branch by hand, not for tests:
`anfs work run` unsets it and `anfs work env` starts with `unset ANFS_WORK ANFS_WORK_SAID
ANFS_EVENTS_SPOOL`, and every test helper unsets it too. `ANFS_EVENTS_SPOOL` (a run anfsd
dispatched: its own spool) goes with it, so the tests a run starts never emit into the run's spool
as the run. The rules are core's (`lib/anfs/work.sh`; core AGENTS.md, "Running
a job's code: ANFS_WORK").

Its tests: `timeout 300 bats packages/anfs/tests/anfs-work.bats </dev/null`.

`tests/` holds the bats suites for `lib/anfs` (see AGENTS.md, Testing); the end-to-end round
trips are in the anfs-dev source.

**Events** (`lib/anfs/events.sh`): `anfs_publish` appends one CloudEvent per line to
`~/.local/state/anfs/events/<space id>/<YYYY-MM>.jsonl` (`host/` outside any space); `anfs report`
emits `report.filed` and `report.closed`, `anfs src` `source.updated`, `source.added`, `source.removed` and `source.changed` (the merged view, last seen in `$XDG_STATE_HOME/anfs/sources.view`), ppm `package.*`. `anfs events ls [SPEC...] [--all]` reads every space and
the host scope (SPECs resolved by wsm), with `--type`, `--subject`, `--since`, `--by`, `--after`,
`--json`, and `-f [--once]` to follow or wait. `ANFS_EVENTS=off` turns it off. AGENTS.md "Events".
