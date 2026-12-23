# anfs — the toolkit's own package

What of anfs goes in your home. The `anfs` command, `ppm` and the library every tool sources are
the installed anfs's (core's `distro/`, which the `anfs` formula installs: `<prefix>/bin/{anfs,ppm}`,
`<prefix>/lib/{anfs,ppm}`; `ANFS_LIB` names another library, for every tool and, from
`anfs.local.env`, the services):

| Where | What |
| --- | --- |
| `anfs` (the installed anfs's) | `anfs setup` (clones the sources and installs the base: install.sh's last step), `anfs organization`, `anfs source` (and `anfs source install <source>`; `anfs source push [source...\|--all] [-n]` pushes the current branch of each source ahead of its upstream, plain `git push`, one row each, pushed once more when the pre-push hook bumped versions and said `bumped: push again`), the stacks (`stm list|show|install|remove|path`), `anfs implode`, `anfs iso` (the `iso` tool below) |
| `~/.local/bin/iso` | the ISO catalog and the store every tool shares (`lib/anfs/iso.sh`): `iso ls\|pull\|rm\|path\|prune\|add\|update\|show`, and `iso catalog ls\|rm\|sources`; `ISO_ARCH` (amd64) is what an id means, in `~/.config/iso/iso.env`. pmm and ventoy call the library, not the command |
| `lib/anfs/` (the installed anfs's) | the libraries every tool sources: `platform.sh` (`platform`, `os`), `link.sh`, `manifest.sh` and `files.sh` (how packages and spaces are placed: links, `links:`/`files:`/`platforms:`, copies), `paths.sh` (where everything lives, and every tool's settings: `anfs_load_conf`), `sources.sh` (the organisations and their sources), `rename.sh` (`anfs organization migrate`'s moves: a checkout's new place through every record and link), `repo.sh` (one clone at one path: clone, state, pull, ssh, push; and the `push` command `anfs source` and `wsm repo` share), `resolve.sh` (the one lookup library: finding resources in a tool's local origin and the sources, ordering them by dependency), `stacks.sh` (stacks: the manifest, install and remove, the record), `iso.sh` (the ISO store, its catalog and the `iso` commands) |
| `~/.config/anfs/machine.yml` | this machine's organisations, written by `anfs organization` and `anfs source` only (below, "Organisations and sources"); `~/.config/anfs/organizations/<org>.yml`, their organization.yml files, links `anfs source update` makes; the tool's own list is `lib/anfs/machine.yml` (the installed anfs's, read-only) |
| `~/.config/anfs/anfs.env` | anfs's own settings (`ANFS_*`, shared by the tools) and Homebrew's, each documented with its default; each tool ships its own `~/.config/<tool>/<tool>.env` |
| `~/.local/bin/anfs-hook` | `anfs hook status\|install\|uninstall [repo...]`: wires a repo (a source's alias or a path; none: `ANFS_HOOKS_REPOS`) to core's git hook runner through its own `core.hooksPath`, never the global one; a repo with a hooksPath of its own is left alone, one on anfs-dev/dev's old `~/.config/git/ppm-hooks` is moved |
| `lib/anfs/git-hooks/` | the git hook runner: the repo's own `.git/hooks/<hook>`, then each package's piece, `~/.local/lib/anfs.d/<package>/hooks/<hook>` (`git config anfs.hook.<package> off` skips one); anfs/anfs's are pre-commit (manifests, bands, the layering check where a repo has `.layering-allow`) and pre-push (patch bumps where `git config anfs.bump patch`) |
| `~/.local/bin/anfs-work` | `anfs work`: jobs, one piece of work in its own git worktrees under `~/work` (below, "Jobs: anfs work") |
| `~/.config/sh/10-lib/anfs.sh` | the shell wrapper that reloads the shell after `anfs source install` and `update` (stm's is anfs/stm's) |
| `lib/anfs/shell.sh` | the shell loader, `anfs_shell_load <root> <shell> [band...]`: a root's `{sh,<shell>}/<band>/` snippets band by band (the one place the band order is written); `anfs shell init <zsh\|bash>` prints the line an rc evals to run it over `~/.config`, with Homebrew's environment and `~/.local/bin`. anfs writes into no rc |

**Reporting a bug** in any anfs tool: `anfs report` (`lib/anfs/report.sh`). It builds the issue
(title, what was expected, what happened, steps, and `anfs report diag`'s block: versions, each
source's commit and state, installed packages, the log's recent failures) and files it where
`ANFS_REPORT_TO` says: `github` (the default; the repo of the source owning `--package`, after a
duplicate search and a yes) or a markdown file (appended as `## r-<date>-<n> <title>` with
`Status: open`). A file in a docs store (anfs/dsm's format 2: its `.anfs/store.yml`, or `items/`
and `units/`) is not appended to: each report is an item of the store (`items/<id>-<slug>.md`,
kind bug, `report:` and `aka:` its id; the id from `dsm new item` when dsm is installed), its
close, reopen and note the item's `state:` and a `## Log` line; a report already migrated is
updated, not created again, and `anfs report ls` lists the store's items with a `report:` (dsm list)
beside this host's records. Only the hub of a bus (anfs/nats's link.env), or a host alone, writes
into the store: a leaf's reports reach it as `report.created` events and the hub's anfsd writes
them. It prints the report's id. Then:

```bash
anfs report check                       # can this machine file one (ok/fail per item; exit 1 on a fail)
anfs report status <id>                 # open, closed, fixed, or available (the fix is in this machine's checkout)
anfs report ls [--status=open]          # BUG STATUS PACKAGE TITLE AGE of the reports where they are created
anfs report wait <id> --timeout 3600    # until available (0) or the timeout (1)
anfs report close <id> --commit <sha>   # whoever merges the fix: recorded, and the issue closed
anfs report close <id> --reason TEXT    # closed with no fix (not a bug); status says closed
anfs report reopen <id> [--reason TEXT] # a close that was wrong
anfs report note <id> --body-file F|-   # a note added (anfsd: the same tests failed again on main)
```

The core skill `anfs-bug-report` is how an agent uses it: it reproduces the bug minimally, runs
`anfs report` with the fields (never choosing where it goes, never calling `gh`), keeps the id,
runs `wait` in the background; invoked with no bug in hand (`/anfs-bug-report check`) it runs
`anfs report check`. Install it like the other core skills: `psm install anfs/anfs-bug-report`.

`anfs interaction new --kind relay --layers anfs,cnfs --what "..." [--why --cost --rot --link]`
notes a candidate for a structured exchange between agents or layers, one line in
`~/.local/state/anfs/interactions/<YYYY-MM>.jsonl`; `anfs interaction ls` lists them. The core
skill `anfs-interactions` tells an agent when (`psm install anfs/anfs-interactions`).

`anfs notify "<title>" "<message>"` is the toolkit's one notifier: an OS notification to you at
this machine, through `ANFS_NOTIFY_CMD` when it is set (run by `sh`, the text in `ANFS_NOTIFY_TITLE`
and `ANFS_NOTIFY_MESSAGE`, never on its command line), else terminal-notifier when it is on PATH
(preferred: osascript exits 0 even when macOS hides its notification) or osascript on macOS, and
notify-send with your session bus on Linux. `ANFS_NOTIFY=off` drops them on this machine. Each one
sent, dropped or failed is a line of the log with the reason (`anfs log anfs`); `-n` says which
notifier it would use. anfsd runs it for the bus's events a space turns on in its `rules:`
(`- {on: report.created, notify: person}`): none is on until a space does (anfs/anfsd's README).

`anfs rpc [--grant read|write]` is the toolkit as an API, for a program (the dashboard) rather
than a person: JSON-RPC 2.0, a request per line on stdin, a response per line on stdout
(`{"jsonrpc":"2.0","id":1,"method":"ppm.list"}`; `"streaming":true` makes a streaming call, each line as it comes,
`"yes":true` answers yes). Each tool's commands are its methods, with params by name; `rpc.discover`
lists them all (an OpenRPC document, each with its grant, its tool, package and source, its
result, and whether it is `stable` or `experimental`, `cli_cmd --stable` saying so; each tool's
summary). Every method is experimental for now: it may change in any release. A stable one
breaks only with a release note before 1.0, and only in a major release from 1.0. It runs only the toolkit's tools, and
the tools of a package that opens them (`meta: {rpc: true}`), never a shell; a write needs `--grant
write`, and which commands are reads each tool declares (`cli_cmd --grant read`); one that needs a person
at a terminal (`cli_cmd --grant terminal`: signing in) is never run, and is error 77 with the command to
run. `anfs.detach` responds at
once and runs its calls after the connection is gone, in order, each only when the one before
succeeded (the dashboard's Restart stops the very container that asked); `anfs.detached` says how
they went (`running`, `ok`, `failed` with the error); `anfs.version` the installed versions, and
`version`, the API's, which an SDK checks. Its socket, socket-activated
(launchd, systemd), puts it in reach of a container whose `container.yml` asks for it (`toolkit:
read` or `toolkit: write`). `anfs help rpc`; core AGENTS.md, "The toolkit API", has every rule.

It depends on `ppm` (what `anfs source install` and the stacks run) and nothing else. The rest of
the toolkit — `pcm`, `psm`, `wsm` and the `podman`, `varlock` and `node` they run on — is the stack
`anfs/system`: `stm install system` installs it (install.sh does), `anfs implode` removes it.

**Customizing it.** Your own repo's `anfs` package (`<you>/anfs`, which `anfs onboard` creates; `<you>` is its
name, never `user`) is
a layer of this one: an `anfs.env` there would replace this one whole. Your sources are never in a
package: they are `~/.config/anfs/machine.yml`, written by `anfs organization` and `anfs source`. This machine's values go in `~/.config/anfs/anfs.local.env` (each tool's in
`~/.config/<tool>/<tool>.local.env`). The environment wins over both files. `anfs config list`
shows anfs's settings and where each is from, `anfs config list --all` every installed tool's, and
`<tool> config set NAME=value` writes that tool's local file. `ANFS_COMMIT=auto` there makes every command that
writes into a source commit what it wrote, as `--commit` does (`--no-commit` for one run);
`ANFS_COMMIT_TRAILERS` the trailers those commits carry (docs/reference, "What every tool takes").

**Organisations and sources.** Three layers, merged lowest first (`lib/anfs/sources.sh`): the
tool's own list (`lib/anfs/machine.yml`: anfs-io's organisation `anfs`, read-only, a release
changes it), each organisation's `organization.yml` (at the top of its `.anfs` repo, linked as
`~/.config/anfs/organizations/<name>.yml` by `anfs source update`), and this machine's
`~/.config/anfs/machine.yml`, written only by `anfs organization` and `anfs source`:

```yaml
organizations:
  rjayroach: {resolve: auto, priority: 1}
  lgat: {origin: lgat-io, priority: 2}
  anfs:
    sources:
      kernel: {ref: v0.50.0}        # an override of the tool's own source
```

An organisation's `organization.yml` names it and lists its sources, complete:

```yaml
name: anfs
sources:
  anfs: {origin: .anfs}
  kernel: {origin: system}
  extensions: {origin: stack}
```

Keys of an organisation: `origin` (its GitHub owner; default its name), `resolve` (`auto`: a bare
name may reach it; `explicit`, the default: only a full name, `lgat/solana`), `priority` (lower
wins; none: after every numbered one, the tool's own last), `ui` (`true`: the ui shows it). Keys of
a source: `origin` (its repository at the owner, default its label; with a `:` or `/`, a URL or a
directory), `ref` (a tag or a branch `anfs source update` checks out), `clone` (`false`: declared,
not cloned here). Every organisation has its default source `<org>/anfs` (its `.anfs`, at
`sources/<org>/anfs`); the others are `<org>/<label>` at `sources/<org>/<label>`. An organisation
is known by its own name everywhere (`name:` in its `organization.yml`, else its GitHub owner):
`anfs source update` refuses one this machine lists under another. `anfs organization show` is the
merged view, each value's layer in a comment (`--json` without); `anfs organization list` and
`anfs source list` (`--json`: layer, organization, origin, clone, ui, resolve, priority) the rest.

Commands: `anfs organization add <name> [<origin>] [--resolve auto] [--priority n]` (clones its
`.anfs` and what it declares; a checkout already at `sources/<name>/anfs` is used as it is),
`remove`, `list`, `show`, `set <name> origin|resolve|priority|ui <value>`, `migrate`; `anfs source
add <org>/<label> [<origin>]`, `remove` (a declared one: `clone: false`), `list`, `show`, `set
<org>/<label> origin|ref|clone <value>`, `update`, `push`, `ssh`, `install`. An empty value takes a
key off. Each change is an event: `organization.added|removed|changed`,
`source.added|removed|changed|updated`.

**Following a tag or a branch.** `anfs source set anfs/kernel ref v0.50.0`: `anfs source update`
then fetches the tags (those the remote deleted pruned) and checks the tag out detached, or a
branch tracking origin's. With no ref a source is on its default branch (one left detached goes
back). A detached source with commits no branch or tag has is not moved: they are named, with how
to keep them. This is how a host follows anfs's stable release while another stays on main.

**Migrating a host.** The lists before the organisations (`user.yml`, `system.yml`) are not read;
every tool warns while they are there. `anfs organization migrate` writes `machine.yml` from
`user.yml` (its order as priorities 1..n, `resolve: auto` for each entry that was active; anfs-io's
`.anfs`, system and stack are the tool's own `anfs/anfs`, `anfs/kernel`, `anfs/extensions`), takes
both files away (a link removed, a plain file moved to `~/.local/state/anfs/migrated/`), moves each
flat checkout to its place (`sources/core` to `sources/anfs/kernel`, `sources/<x>` to
`sources/<x>/anfs`) with every link and record naming it following (`lib/anfs/rename.sh`), and
links each `organization.yml`. A second run moves what is left.

## Jobs: anfs work

`~/.local/bin/anfs-work`, run as `anfs work` (core AGENTS.md, "Commands from packages"; `anfs
work cd` is `~/.config/sh/10-lib/anfs.sh`'s function). It is anfs/anfs's because anfsd's dispatch
runs a rule's `job:` in a job, on any host (anfs-7834: it was anfs-dev/dev's; this package's
`replaces: [dev]` takes the link over from an old install of that package).

Work on the toolkit is done in jobs, never in the checkouts under `~/.local/share/anfs/sources/`:
those are the live install (the tools on PATH are linked from them) and stay on main. A job is a
directory holding a git worktree of every repo the work touches, all on one branch named for the
job:

```
~/work/                       $ANFS_WORK_HOME (the environment only, never a settings file), default ~/work
  <job>/                      the job's name is the branch's name
    kernel/  extensions/  anfs/  worktrees of the clones under sources/, named by label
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
  (`~/.config/git/ppm-hooks`) to core's runner (`anfs hook`); it wires no other hooks. It never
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

- The round trips take a source the job does not hold (of `kernel`, `extensions` and `anfs`) from the installed
  sources, by label.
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
ANFS_EVENT_SPOOL`, and every test helper unsets it too. `ANFS_EVENT_SPOOL` (a run anfsd
dispatched: its own spool) goes with it, so the tests a run starts never log into the run's spool
as the run. The rules are core's (`lib/anfs/work.sh`; core AGENTS.md, "Running
a job's code: ANFS_WORK").

Its tests: `timeout 300 bats packages/anfs/tests/anfs-work.bats </dev/null`.

`tests/` holds the bats suites for `lib/anfs` (see AGENTS.md, Testing); the end-to-end round
trips are in the anfs-dev source.

**Events** (`lib/anfs/events.sh`): `anfs_event_log` appends one CloudEvent per line to
`~/.local/state/anfs/events/<space id>/<YYYY-MM>.jsonl` (`host/` outside any space); `anfs report`
logs `report.created` and `report.closed`, `anfs organization` and `anfs source` `organization.added|removed|changed` and `source.added|removed|changed|updated` (the merged view, last seen in `$XDG_STATE_HOME/anfs/sources.view`), ppm `package.*`. `anfs event ls [SPEC...] [--all]` reads every space and
the machine scope (SPECs resolved by wsm), with `--type`, `--subject`, `--since`, `--by`, `--after`,
`--json`, and `-f [--once]` to follow or wait. `ANFS_EVENT_LOG=off` turns it off. AGENTS.md "Events".
