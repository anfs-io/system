# agm

agm, the agent manager: the harnesses agents run in, what each harness gets, agents' sessions and
each space's coordinator, and the headless sessions dispatch starts (anfs-io/docs anfs-1msga; core's AGENTS.md,
"agm: harnesses, sessions, the coordinator").

```bash
agm harness ls|show          # the harness packages (meta.harness) and their adapters
agm harness check [harness]  # whether a session of each can start now (ready, signed-out, missing, no-host), in plain words, with the fix; --space: its Remote Control there
agm harness login <harness>  # its sign-in (meta.harness.login) in a terminal window on this desktop
agm apply [-n]                # every harness gets the instructions, skills, MCP servers, hooks
agm installation validate       # the drift, a row a harness, scope and part, the session host's, agm's projection; exit 1 on a fail
agm mcp ls [spec] [--all]    # the spaces' MCP servers (agm.mcp): SERVER SPACE KIND; wsm mcp apply hands them out
agm section [--questions]    # agm's block of a new space.yml (agm: coordinator, hooks, mcp), for wsm create
agm session ls|create        # SESSION SPACE HARNESS HOST COORDINATOR STATUS AGE (--headless, --coordinator=yes); start one here (--[no-]remote-control)
agm session ls --host=terminal  # the live ones agm did not start (a harness run in a terminal: its start hook's record, or the coordinator's lease)
agm session show <session>   # a session: its space, harness, host, status, whether it holds the coordinator, its Remote Control
agm coordinator show [space] # a space's coordinator (default the space here): who holds its lease, since when
agm coordinator claim|release # the coordinator of the space here, for this session; release never ends it
agm session attach <session>        # join one: anfs/marketing/2, or anfs/marketing (its coordinator's)
agm session open <session>   # attach in a new terminal window on this desktop (the ui's Open in Terminal)
agm session send <to> <text> # a message to a session (a space: its coordinator): on the bus, in at its idle; --typed: the person's own words (the ui's box)
agm session logs|wait|watch  # a session's screen; until it stops working; the lifecycle hooks from the host's events
agm session remove <session>  # the host stops it, then every process still carrying its ANFS_AGM_SESSION_NAME (a harness's own daemons, as opencode serve) is ended; so does watch at a session's exit
agm hook ls|show|run         # lifecycle hooks: a space's agm.hooks, run by one runner
agm guard ls|show|check      # the guard: a space's policy on its repos' default branches
agm skip <reason>|ls|rm      # the person's way past it, at a terminal (never an agent's)
agm session ls --headless    # dispatch's headless sessions (were agm run: show, logs, rm take their id)
agm session create --event <id>   # one for an event of the log (was agm redispatch)
agm dispatch pause|resume|show    # the bus's pause
agm route apply [-n]         # each space's coordinator and agm.routes onto the bus, where anfsd reads them
agm route ls                 # space.yml's agm.routes, as anfsd reads them (missing: not on the bus)
agm route check <event...>   # what each route would do with an event, starting nothing (anfsd match)
agm job create|ls|show|update|path|cd|env|run|rm  # jobs: worktrees on one branch, for an item
agm worktree create|ls|rm <repo...> [--job <job>] # a job's repos (default: the job here)
agm sandbox show|rm [--job <job>]              # the person's sandbox in a job (agm help sandboxes)
agm interaction create|ls       # interaction candidates (was anfs interaction)
agm message ls|show|answer|send|count  # messages (kind unhandled: what no route ran) for a space's coordinator and the person
agm help coordinators|harnesses|hosts|guard|hooks|jobs
```

- The coordinator (`agm help coordinators`, lib/anfs/tools/agm/coordinator.sh): a space's one standing
  position, held by one session at a time through the space's lease (core's lib/anfs/lease.sh,
  `$ANFS_STATE_HOME/leases/<space id>/coordinator.json`). Every other session is the person's or
  headless work a coordinator started with a brief; a second standing duty is a child space with its
  own coordinator. `agm coordinator claim` is refused (75) while another live session holds it, naming
  the holder. A harness's adapter takes it for a session at the space's root and waits with `agm
  __listen --claim ID [--type G]... [--window D] [--max D] [--hook]` (plumbing). agm ships its
  instructions, `~/.local/share/anfs/tools/agm/coordinator.md`; a space adds its own. Agent definitions
  (`agents/<name>/agent.yml`, `agm ls|show|validate agent`), long-running agents (`agm
  up|down|status`) and `agm host` are retired (anfs-5biq8).
- space.yml's `agm:` block is agm's (its schema `section.schema.yml`, package.yml `meta.section`;
  core's lib/anfs/sections.sh): `coordinator` (`{harness: claude|none, wake, window, arm}`, and
  for its headless sessions `model, concurrency, queue, budget_usd, tools, disallowed_tools`), `hooks`
  (the lifecycle hooks) and `mcp` (the MCP servers). agm reads it from `wsm ls --json`'s
  `sections.agm`, never the file.
- A harness or session host is a package with an adapter in `~/.local/lib/agm.d/<package>/`
  (`adapter`, `session-host`), or the package root's (`<root>/.local/lib/agm.d/<package>/`, a
  machine set up with anfs's own root) when the home has none; agm names none of them. `agm
  installation validate` has a row for the session host in use (`ANFS_AGM_SESSION_HOST`, else the
  installed one of the highest `meta.session_host.priority`): its adapter's `check` (herdr on
  Linux: linger).
- Sessions (`agm help hosts`, lib/anfs/tools/agm/sessions.sh): a session's name is for machines, the space's
  id and a random suffix (`hw276xomqt-k3f9`); its labels (org, space, harness,
  model) carry the meaning, and agm finds sessions through the host's own label filter. People use
  friendly names, `<space>/<n>` (its number in the space by start order); a space's path names
  the session holding its coordinator (the lease's, never a label). agm starts none outside an organisation's spaces. On herdr-core, everything in one core,
  `HC_SESSION=anfs`; anfs/herdr's `claude` template makes `hc run claude` an `agm session create`.
- Remote Control (anfs-0pksx: using a session from a phone or the harness's web app): a harness
  declares its words in `meta.harness.start.remote_control` (anfs/claude: `[--remote-control,
  "{name}", -n, "{name}"]`) and what a person reads of it in `meta.harness.remote_control`
  (`title`, `help`: the ui's checkbox). `agm session create` puts them after its command, on by
  default for the session that takes its space's coordinator (started at the space's root, the
  space's coordinator harness, no live session holding it), `--no-remote-control` off,
  `--remote-control` for any session (69 for a harness that declares none); the session carries
  the label `remote_control=<name>`, and `agm session show` says it (`remote_control`,
  `remote_control_name`). `agm harness check --space S` gives each harness's `remote_control`,
  `remote_control_default` (on by default there now) and the name, for the ui's Launch agent.
- The Remote Control name is one rule, agm's (`_agm_remote_name`, sessions.sh): the space's path
  lowered, each run of characters not a-z 0-9 (its slashes) one `-`, none at either end:
  `anfs/technical` is `anfs-technical`, `anfs/technical/ui` `anfs-technical-ui`. Claude Code's
  docs say nothing of a name's characters, and a name with a slash was taken one time and refused
  the next, so a name holds none. `{name}` is filled with it; every other caller reads it from
  `agm coordinator show <space> --json` (`remote_control_name`): anfs/mx does.
- Lifecycle hooks (`agm help hooks`, lib/anfs/tools/agm/hooks.sh): space.yml's `agm.hooks` (start, idle,
  waiting, before-edit, stop; actions read, run, deliver, notify, guard), cascading from the
  machine's defaults (`~/.config/anfs/tools/agm/hooks.yml`, shipped) through the organisation and the space
  to the machine's overrides; one runner, `agm hook run <event>`. A child space inherits what it
  does not state.
- The guard (`agm help guard`): the before-edit hook's `guard: {level, except}`; the harnesses'
  adapters enforce it (`adapter guard check`). `except` names the space's own repositories only
  (a child space states its own; `wsm validate` names one that is not); the level is a policy
  (`lib/anfs/policies`): a child space tightens it, never loosens it, and `agm guard show` says a
  layer that tried. The machine's overrides (`ANFS_AGM_GUARD_LEVEL`, `ANFS_AGM_HOOKS=off`) are the person's
  escape.
- The pause (anfs-1e99h) is the bus's: `agm dispatch pause|resume` write `dispatch.pause` in agm's KV
  bucket (`{"paused":…,"since":…,"by":…,"reason":…}`, through anfs/nats's `kv.sh`, as NATS's user
  agm), anfsd's breaker its own bucket's; the newest by `since` holds. anfsd fails closed (the
  bus unread, or no pause key at all: no run starts), and `agm dispatch show` says it as anfsd reads
  it. Without anfs/nats here they are 69 (no bus, no anfsd to pause).
- An upgrade (core's `anfs upgrade`, lib/anfs/tools/agm/upgrade.sh; anfs-c1d9b): install.sh registers `agm
  __upgrade` for its callbacks. Before the upgrade's steps, dispatch is paused (unless it is
  already) and agm waits for the runs working to end, at most `ANFS_AGM_DRAIN_TIMEOUT` seconds (still
  working: the upgrade stops before it changed anything); after, anfsd is restarted when its
  binary changed, and dispatch resumed only when that pause was the upgrade's: one you made stays.
- The session watch is agm's own user service (anfs-1e99h Q8): install.sh writes and loads
  `io.anfs.agm-watch` (launchd) or `anfs-agm-watch.service` (systemd), running `agm __watch`:
  `agm session watch`, again at once after a run of a minute or more, else after
  `_AGM_WATCH_BACKOFF`'s delays (5 10 30 60 s), and `agm __mirror` the same way beside it; without
  the bus installed here (anfs/nats's `kv.sh`, the home's or the package root's) `__mirror` is not
  started: the watch says so once and asks again after the longest delay (by hand it is 69); its
  output `~/.local/state/anfs/tools/agm/watch.log` (macOS) or the journal. `agm installation validate` has its row; `ppm remove anfs/agm` takes it
  away.
- Settings: `~/.config/anfs/tools/agm/agm.env` (`ANFS_AGM_INSTRUCTIONS`, `ANFS_AGM_SESSION_HOST`, `ANFS_AGM_HOOKS`, `ANFS_AGM_HOOKS_OFF`, `ANFS_AGM_HOOK_LIMIT`, `ANFS_AGM_HOOK_TIMEOUT`, `ANFS_AGM_GUARD_LEVEL`,
  `ANFS_AGM_DRAIN_TIMEOUT`); this machine's values in `agm.local.env`.
- Interaction candidates (lib/anfs/tools/agm/interaction.sh; core's `anfs interaction` until anfs-x11ls):
  `agm interaction create --kind relay --layers anfs,cnfs --what "..." [--why --cost --rot --link]`
  appends one line to `~/.local/state/anfs/tools/agm/interactions/<YYYY-MM>.jsonl`; `agm interaction ls`
  lists them. The core skill `anfs-interactions` tells an agent when.
- Messages (lib/anfs/tools/agm/message.sh, anfs-iwpr3): one entry is a
  message, an approval to give, work nobody handled, a report or a note; the space is its address,
  its coordinator or the person its reader. `agm message ls` lists the space at `.` (or `agm
  message ls SPACE`): its coordinator's notes and reports and what of it waits on the person;
  `--to person` the person's, every space's (ID KIND SPACE FOR WHAT AGE STATUS, the list flags,
  `--all` the last 30 days). `agm message show <id>`; `agm message answer <id> approve|refuse`
  (an approval: anfsd performs the step, as its record lists), `redispatch|dismiss` (unhandled
  work), `done` (a note or a report); `agm message send --to SPACE [--kind report] <text>|-` (a
  note to its coordinator: `~/.local/state/anfs/tools/agm/messages/<id>.json`, and `message.sent` in the
  space's log, in the coordinator's default wake set), `agm message send --to person --ask
  merge|install|push --job J` (an approval for a job worked in by hand); `agm message count
  [--json]` (anfsd's count per space, a prompt hook's read). Approvals and unhandled work are
  anfsd's records, read from its KV bucket as agm's watch keeps them (`agm __mirror`:
  `~/.local/state/anfs/tools/agm/anfsd/<key>`, anfs-1e99h Q7); an answer and an ask are
  events on the bus (anfs-1e99h): `message.answered` (kind approval or unhandled) and
  `message.sent` (kind approval), which anfsd acts on. A policy, a push under `push: person` and
  `--through push` are typed back at the terminal here (never with `-y`, never through the API).
- Tests: `bats tests/agm.bats tests/coordinator.bats tests/listen.bats tests/listen-idle.bats
  tests/headless.bats tests/guard.bats tests/hooks.bats tests/job.bats tests/interaction.bats
  tests/upgrade.bats tests/message.bats </dev/null` (a temp HOME, stub ppm, psm, wsm, harness adapter and session
  host; job.bats: sources cloned from local bare repos, the real wsm).
- `anfs tool validate agm`.

## Jobs: agm job

`agm job` (lib/anfs/tools/agm/job.sh; `agm job cd <job> [repo|scratch|vms]` is core's cd, to where
`agm job path` says, from agm's own function, `~/.config/sh/20-tools/agm.sh`). It was `anfs work` (anfs/anfs's `anfs-work`) until anfs-x11ls: jobs are
agents' work. anfsd's dispatch runs a rule's `job:` in a job (`agm job new`, `path`, `env`), on
any host: anfs/anfsd depends on anfs/agm.

Work on the toolkit is done in jobs, never in the checkouts under `~/.local/share/anfs/sources/`:
those are the live install (the tools on PATH are linked from them) and stay on main. A job is a
directory holding a git worktree of every repo the work touches, all on one branch named for the
job:

```
~/.local/share/anfs/organizations/<org>/jobs/   the job's organisation's (the paths register's job)
  <job>/                      the job's name is the branch's name, host-wide
    kernel/  extensions/  anfs/  worktrees of the clones under sources/, named by label
    docs/                     a worktree of a repository a space clones
    machines/<name>/          a test VM's pmm project (pmm.yml): agm job show lists them
    .job.yml                  what the job is: branch, number, org, created, its item (create
                              --item), and each repo's origin, base commit and main branch
~/.cache/anfs/organizations/<org>/jobs/<job>/scratch/   what the job throws away; remove takes it
```

A job is in its space's organisation (anfs-384f5: `create` in a space, else its first repo's
organisation: a source's or a space's clone, else your own), so an organisation's jobs are in its
own directory beside its spaces; its name and its number are host-wide (no two organisations have a
job of one name, a number is one host's ports). Where each is comes from core's paths register
(`anfs path list`, anfs-61j5z): a machine that moved the organisations' root (`anfs path update
data.organizations=<dir>`) has its jobs there. `agm __migrate` (anfs migrate's step) moved the jobs
from the old `~/.local/share/anfs/jobs/<job>` (and their scratch from `~/.cache/anfs/jobs/<job>`),
`vms/` renamed `machines/`. An agent never chooses a
directory: `agm job path <job> scratch|vms`. The ui's Jobs (`/admin/jobs`, agm's ui plugin) lists
them through `agm.job.list`, one through `agm.job.show`.

```
agm job create <job> [repo...] [--from REF] worktrees on a new branch <job> (default: anfs/kernel;
                                            typed agm job new)
agm job create --item <id> [--name word] [repo...]
                                            the job named for its item: <alias>-<word>
agm worktree create <repo...> [--job <job>] another repo joins the job (default: the one here),
                                            on the same branch
agm worktree list [--job <job>]             REPO PATH BRANCH AHEAD STATUS (keys: + origin, main, base)
agm worktree remove <repo...> [--job <job>] [-f]
                                            a repo leaves the job: its worktree, its branch when
                                            merged (-f: its work lost, asked first)
agm job list                                JOB BRANCH REPOS STATUS NUMBER ITEM (keys: job, branch,
                                            repos[], status, number, item)
agm job overlap                             REPO PATH JOBS ITEMS: a file two or more jobs change
                                            (committed or not), the work that may conflict
agm job show <job>                          its item; each repo: path, branch, ahead of main,
                                            dirty; the env
agm job update [-n] <job> name=<new> item=<id>
                                            rename it (branches, worktrees, directory, scratch);
                                            set or take off (item=) its item
agm job path <job> [repo|scratch|vms] [-p]  the job's directory, a repo's worktree, its scratch
                                            or its VMs' directory (-p makes it)
agm job cd <job> [repo]                     the same, through agm's shell function
agm job env <job>                           the isolation variables, as export lines
agm job run <job> [repo] -- <cmd...>        a command with them set, in the job's directory or
                                            a repo's worktree (run a kernel -- bats packages/...)
agm job merge <job>                         fast-forward each repo's main to the branch, checked
                                            first (REPO STATUS AHEAD FROM TO SOURCE; keys: repo,
                                            status, ahead, from, to, source, main, base, head:
                                            from and to short, base and head whole)
agm job remove [-f] [-y] <job>              worktrees, merged branches, the directory
agm sandbox show [--job <job>]              the job's sandbox: on in this shell?, where, the
                                            agents working in the job, what it changed
agm sandbox remove [-n] [--job <job>]       delete the sandbox's homes
```

- **A job is for an item** (anfs-6koq4, chipmunk): `new --item <id>` (dsm item show's: an id or an
  alias) takes every argument as a repo and names the job `<alias>-<word>`, the item's first alias
  and `--name`'s word (`-i` asks for it): `agm job create --item anfs-pfjaa --name workflow kernel
  docs` is `venture-workflow`. With no word it is the alias alone, then `<alias>-2` and on when a
  job or a branch has the name; a word that clashes is 73. An item with no alias: its id. The item
  is in `.job.yml` (`item:`), `list` and `show`, and agm's commit-msg check (`agm git check
  commit-msg`, which core's hook runner calls: `meta.git.checks`) puts `Dsm-Item: <id>` in the
  trailer block of every commit made in the job's worktrees whose message names no item (one that
  names any keeps its own); it never refuses a commit.
- `update <job> name=<new>` renames a job: each repo's branch (`git branch -m`) and worktree (`git
  worktree move`), the rest of the job's directory (`.job.yml`, what is in no worktree) and its
  scratch (with its sandbox) move to the new name; `.job.yml`'s branch says it; the job's number,
  and so its variables, stay. Refused, nothing moved, while an agent works in the job (its notes:
  `agm sandbox show`), a headless session of its is not ended, a process has its directory or
  scratch as its working directory (the person's shell, its sandbox on there, among them: `lsof`
  on macOS, `/proc` on Linux) or this shell's sandbox is on in it, or it has test VMs. A name a job
  or a branch has is 73. A repo that fails part way takes back the ones done. `item=<id>` sets its
  item, `item=` takes it off. `-n` prints the plan.
- A repo is a source's alias (`core`, `stack`, `anfs-dev`, `rjayroach`) or the name of a repository an
  installed space's `space.yml` clones (`docs`, found through `wsm repo ls --json`: its `path`
  ends in the name and its `dir` is a clone). A source that is a local path, or has no git, is refused, and so is a job name that
  is not a branch name, has a `/` or is `main` or `master` (64). A job that exists is 73.
- `new` cuts each branch from REF, default the repo's main (a branch of that name that exists
  already is checked out as it is), and moves a source on core's runner where core no longer is
  to the installed one (as `anfs source pull` does); it wires no other hooks. It never
  pushes and never commits.
- A job's state is the worst of its repos': `missing` (the worktree is gone), `dirty`, `ahead N`
  (commits not in main, summed), `clean` (nothing done yet), `merged` (its commits are in main).
  Commits are counted on the branch `<job>` in the origin as well as at the worktree's HEAD, so a
  worktree that is gone or was switched to another branch does not hide them.
- `merge` lands a job (anfsd's `land/perform.go` checks, moved here: anfs-591ku). Every repo is
  checked before any is merged, and one that fails a check merges none: its worktree has no
  uncommitted changes and is at the branch's tip; the clone it came from is on its main with a
  clean tracked tree; the branch is a fast-forward of main (else it says to rebase: `agm job run
  <job> <repo> -- git rebase main`). Then `git merge --ff-only` of the commit checked, in each
  repo with commits (one with none is `nothing to merge`); a merge that still fails names the
  repos merged before it (nothing is rolled back). Each source whose main moved is a
  `source.pulled` event in the machine scope (subject the source's id, `from` and `to` the
  commits), as `anfs source pull` writes it; a space's repository is no source and has none. It
  never pushes (the person's: `anfs source push`) and reads no approvals policy yet: who may run
  it is the caller's to know (the policy's move into agm is anfs-iwpr3's later part).
- `remove` refuses a dirty worktree, a branch with commits not in main, and files in the job's
  directory that are in no worktree (notes, logs; not an empty directory, nor Claude Code's `.claude/.cc-writes`). `-f` lists what would be lost and asks
  (`anfs_confirm`; `-y` does not ask). It deletes each branch that is merged into main (with
  `-f`, the others too), the directory and the job's `TMPDIR` and `_PMM_SOCK_DIR`, so the next job
  of that number starts empty.
- The number is chosen under a lock (`organizations/.numbers.lock`), so jobs made at the same
  moment get different ones.

### Isolation: what a job's tests may share

Each job gets a number at `new`, the lowest free one from 1, kept in `.job.yml`. `agm job env`
and `run` derive from it, and core's test helpers and e2e scripts use these when they are set:

| Variable | Value | Why |
| --- | --- | --- |
| `ANFS_JOB_NAME` | the job's name | so a helper can tell it runs inside a job |
| `ANFS_JOB_NUMBER` | the job's number | names that must differ per job (the harness's containers) |
| `ROUNDTRIP_SRC_ROOT` | `<work>/<job>` | the round trips test this job's trees |
| `_PMM_SOCK_DIR` | `/tmp/pmm-job-<uid>-<n>` | never the live `/tmp/pmm-<uid>` |
| `ANFS_PMM_SSH_PORT_BASE` | `2222 + 100 × n` | two jobs' machines never want the same port |
| `TMPDIR` | `/tmp/anfs-job-<uid>-<n>` | temp homes are found and cleaned per job |

- The round trips take a source the job does not hold (of `kernel`, `extensions` and `anfs`) from the installed
  sources, by label.
- The ISO store (`~/.cache/anfs/isos`) is shared and read-only to every test: an ISO downloads
  once. The bats helpers use a temp one; only an e2e reads the real store.
- tart allows two macOS guests in all, and the live install may be using one: `roundtrip-macos`
  takes a host-wide lock (`$ANFS_STATE_HOME/work/tart.lock`) and says who holds it.
- podman is shared: the harness adds `ANFS_JOB_NUMBER` to its containers' names.
- No test in any of core's suites may name `/tmp/pmm-$(id -u)`, a real `*_HOME` or use a broad
  `pkill`; a bats test in core's anfs suite (`isolation.bats`) greps for them.

### Trying a job's commands in its sandbox: `cd` into it (anfs-1v8a2)

The person's interactive shell (zsh's `chpwd`, bash's `PROMPT_COMMAND`; agm's
`~/.config/sh/20-tools/agm.sh`) turns a job's sandbox on when it goes into the job's directory, or
below it, or into the job's scratch: the XDG homes, the `ANFS_*` homes and every exported
`ANFS_<TOOL>_<CLASS>_HOME` under the real XDG homes point into `<the job's scratch>/sandbox/` (made on
the first entry), mise's homes stay the real ones (`MISE_*_DIR`), the job's worktrees' tools
(`distro/bin`, each `packages/*/home/.local/bin` that holds one) come first on `PATH`, `ANFS_LIB`
is the job's library when a worktree has it, the job's variables (`agm job env`) are set, and
`ANFS_AGM_SANDBOX=<job>` marks it for a prompt. `HOME` stays. Leaving the job restores every variable
exactly as it was (one that was unset is unset again); going into another job switches. Tools
that read XDG for their own config (git's, gh's, nvim's) see the sandbox's empty one.

It stays off, saying so in one line and which session, when an agent works in the job: an edit
there within `ANFS_AGM_JOB_AGENT_IDLE` seconds (agm's lifecycle hooks note each agent's edits and its
start in a job: `$ANFS_AGM_STATE_HOME/presence/<job>/`), or a headless session of the job's not ended.
A session's presence ends with it: its stop (the lifecycle event a harness's adapter runs when the
session ends: Claude Code's SessionEnd, and SubagentStop for a subagent's own) takes its notes in
every job away, wherever its directory is, and `agm session remove` those of the session it stops
(a headless one's, `<harness>:<last 8>`; a host's, `agm:<name>`). The `ANFS_AGM_JOB_AGENT_IDLE` window
is only for a session that died without its stop; `agm job remove` takes the job's notes. It never runs in a shell
that is not interactive (an agent's Bash tool, a script) nor where `ANFS_ACTOR` is set. Nothing is
written in the job's directory: what it changed is in the shell's own environment
(`ANFS_AGM_SANDBOX_CHANGED`, `ANFS_SANDBOX_WAS_<NAME>`, `ANFS_AGM_SANDBOX_DIR`), which `agm sandbox
show` reads to list each change as NAME BEFORE AFTER (`--json`: `changes[]`). `agm help sandboxes`
has the whole of it.

The host is not the sandbox's (anfs-xdfw1): HOME, launchd and systemd, podman, tart's store and the
tailnet are still the live ones. So in a sandbox the commands that change them refuse, saying so in
one line (core's `anfs_host_ok`). A command says so in its declaration, `cli_cmd ... --host`, and
cli.sh refuses it before it runs (anfs-dvzsb; `anfs tool validate`'s host row lists a tool's): ppm's,
pcm's and tsm's changes, `anfs ui up|down|restart`, `anfs bus up|down|restart|reload`, `anfs service
up|down|restart`, `anfs migrate` and `anfs implode`, pmm's networks and implode, `agm apply`, psm's
skill install|remove|apply|upgrade|prune, `agent remove` and implode, and the extensions' writes to
HOME and outside services (the claude adapter's settings, claude-import, git-account, ssh-key create,
opm, cim's apply and destroy). What is called by path rather than through a table asks itself: what
writes, loads, stops or removes a service (`lib/anfs/service.sh`, `rpc.sh`, a package's hooks), tart
(tart.sh), firstmate up and anfs-updater's service and submit. Their reads and `-n` go on; pmm's qemu
machines are the job's already (its socket directory and ports: `agm job env`). A job's own instances
are tailor's (anfs-f0rz0); anfs/ui's README has the way to try a job's ui in the foreground meanwhile.

Nor are the event log and the bus (anfs-1e99h Q11): the sandbox's event log is the job's, which
anfsd never ships, and its NATS is none. So the acts anfsd must see refuse there too, in one line
(core's `anfs_bus_ok`), instead of being lost in the sandbox's spool: the commands declared `--bus`
(`agm message send` and `answer`, `agm dispatch pause|resume`, `agm route apply`, `wsm projection
apply`), and, where only the arguments say so, `agm session create --event` and `agm session
remove` of a headless session (cli.sh's `cli_guard bus`). Their reads and `-n` go on.

The sandbox isolates anfs's tools, not the commands a person types (anfs-dvzsb Q4 a): `brew`,
`launchctl`, `git push`, `podman`, `tart` and the session host reach the host from it as from
anywhere; no shims shadow them.

### Trying a job's code on live data: `ANFS_JOB`

`ANFS_JOB=<job> <tool> ...` runs the job's copy of an installed tool (`pcm`, `ppm`, `agm job`,
stack's tools, ...), with the job's libraries, against this machine's real sources, settings and
data: `ANFS_JOB=config-03 pcm list`. It says `anfs: running job <job>` once on stderr. A tool the
job has no copy of runs as installed (with the job's `lib/anfs` when the job has core); a job that
does not exist is exit 64. It is read from the environment only, never a settings file. Anything
the command changes is changed for real, so it is for trying a branch by hand, not for tests:
`agm job run` unsets it and `agm job env` starts with `unset ANFS_JOB _ANFS_JOB_SAID
ANFS_EVENT_SPOOL_DIR`, and every test helper unsets it too. `ANFS_EVENT_SPOOL_DIR` (a run anfsd
dispatched: its own spool) goes with it, so the tests a run starts never log into the run's spool
as the run. The rules are core's (`lib/anfs/job.sh`; core AGENTS.md, "Running
a job's code: ANFS_JOB").
