# wsm — work space manager

Spaces from anfs sources, put in place the way ppm puts packages in place.

A **space** is any directory of a source's `spaces/` that holds a `space.yml`, at any depth. Its
id is `<org>/<path>` in its organisation's tree (anfs-t0r8s): in the organisation's default source
`spaces/space.yml` is the space `lgat`, `spaces/tech/web/space.yml` the space `lgat/tech/web`. Any
other source mounts at its label: lgat's marketing source's `spaces/social/space.yml` is the
space `lgat/marketing/social`, its `spaces/space.yml` the space `lgat/marketing`. A directory
without a `space.yml` is only a directory, so `spaces/` can be organized any way you like.

Two sources never serve one path: a default source's spaces under another source's label
(`lgat`'s `spaces/marketing/...` beside the source `lgat/marketing`) are not served, with a
warning, and `wsm validate` reports each as an error.

```
lgat/spaces/
  space.yml             the space lgat (optional: without it, lgat has no root space)
  mise.toml             lgat's file: a file belongs to the nearest space above it
  tech/
    space.yml           the space lgat/tech
    README.md
    web/
      space.yml         the space lgat/tech/web: its files are its own, not lgat/tech's
  spikes/               a directory, not a space
    rails/
      space.yml         the space lgat/spikes/rails
```

A file under no space (with no `space.yml` above it) is not linked, and wsm warns about it once.

`wsm install lgat/tech` links that space's files into `$WSM_SPACES_HOME/lgat/tech/`, one relative
link per file (so the directories stay real and what you put in them stays yours), then clones the
repositories its `space.yml` declares. It installs only the spaces named, not the spaces above
it.

There is one root, the spaces' home: `WSM_SPACES_HOME`, default `$XDG_DATA_HOME/anfs/spaces`
(`~/.local/share/anfs/spaces`, beside the sources; wsm writes nothing in your home outside XDG).
Set it in `~/.config/wsm/wsm.local.env` (`wsm.env` beside it documents it), with `wsm config set
WSM_SPACES_HOME=<dir>`, or by moving the spaces there (`wsm home move spaces --to <dir>`); `wsm
help` and `wsm home ls` print the value in use. A source's spaces are always under `<root>/<id>/`
(`<root>/lgat/marketing/social`; org anfs's root space is `<root>/anfs`): `wsm cd <space>` goes
there. A shorter path is your own link (`ln -s ~/.local/share/anfs/spaces ~/spaces`).

### The homes: wsm home

Two folders hold your work: the spaces' home and the work home (agm's jobs, `ANFS_WORK_HOME`,
read from the environment only; default `$XDG_DATA_HOME/anfs/work`). They were `~/spaces` and
`~/work`: a machine whose files are still there keeps using them (`old`; read only, nothing is
moved behind your back) until `wsm home move` moves both.

| Command | What |
| --- | --- |
| `wsm home ls` | `HOME STATUS PATH`: `spaces` and `work`, each `default`, `setting`, `environment` or `old` (the files at `~/spaces` or `~/work`); `--json` adds `default` and `previous` |
| `wsm home path [spaces\|work]` | the path the tools use (the shell snippet exports the spaces' from it) |
| `wsm home move [home...] [-n] [-v] [-i]` | each home (default both) from where its files are to where it belongs: its setting, else its default; one rename each (refused across filesystems, or onto a folder that is not empty) |
| `wsm home move spaces --to DIR` | the spaces' home to DIR, `WSM_SPACES_HOME` set to it in `wsm.local.env` (the work home's place is `ANFS_WORK_HOME`'s: export it, then `wsm home move work`) |
| `wsm home move --back` | each home back where the last move found it, the setting as it was |

After the renames a move points everything that named the old place at the new one: the links
in a home that are relative and point out of it (a space's links into the sources) or absolute
into it; the links that point into a home from `~/.config`, `~/.local/state`, `~/.local/bin` and
`~/.local/lib` (mise's trusted configs); every git worktree in a home (`git worktree repair`, in
its repository, with its new path) and every repository in one with worktrees elsewhere; the
records that hold paths (each job's `.job.yml`, wsm's, agm's and anfsd's state files; never a log
or a run's directory); and each harness adapter's own records, through its
`~/.local/lib/wsm.d/<package>/home` (`home plan <old> <new>` prints `<from><TAB><to>` lines and
changes nothing, `home move <old> <new>` moves them and prints the same; wsm knows no harness).
Each move is a line of `$WSM_STATE_HOME/home.moves` (home, from, to, the setting before, when),
which `--back` reads; `wsm implode` says where a moved home came from. The shell snippet exports
`WSM_SPACES_HOME` marked (`WSM_SPACES_HOME_SHELL`, the same value): the tools read a marked
export, or an export of `~/spaces` once that is gone and the default is there, as no setting, so a
shell or a terminal multiplexer opened before a move still finds the spaces. `anfs implode` keeps
both homes when they hold anything. Tests: `tests/home.bats`.

The tree you work in mirrors the source. `wsm new` and `wsm add` carry what you create there back
into the source, and `wsm ls` shows what differs. The source then holds everything but the clones.

wsm comes with anfs (`anfs/wsm`, part of the base install), and `anfs source install <source>` runs
`wsm install <org>/` after the other tools.

## Commands

| Command | What it does |
| --- | --- |
| `wsm ls [SPEC]` | The spaces at and below the current directory, as `ls` lists one (with `ANFS_SCOPE=directory`; `--all` every organisation's), each one's state and what fixes it: `SPACE STATE HARNESS LEASE NEXT` (below). SPEC is a space, a prefix (`lgat/`) or a directory (`.`, `../lgat`, resolved logically from `$PWD` as `cd` does); each space's directory is in `--json` (`dir`) and `wsm show` |
| `wsm show SPACE` | One space (an id, not a prefix): `wsm ls`'s state and its files and links, each skill and repository it declares with its state and its name, its policy (`coordinator:` and `anfs:` merged, each value's layer in a comment: `# space.yml`, `# WSM_ANFS (wsm.local.env)` or `# wsm's default`; `--json`: `merged`, the values and their provenance), its settings (`wsm:`, merged down the spaces, each value's layer: `--json` `settings`), the policy install recorded against it, and its `space.yml` as written (anfs-ui's space page reads `--json`) |
| `wsm repo ls [SPEC]` | The repositories the `space.yml` files under `SPEC` declare, and their state: `REPOSITORY STATUS URL` (`--json`: `name`, how the other tools name it, and the old shape's `role` too) |
| `wsm migrate [-n] [SPEC]` | Rewrites each `space.yml` from the old shape (a repository's `role:`, `policy:`, `dispatch:`, two YAML documents) to the new (below); `-n` prints the diff. `--commit` commits them; without it nothing is committed |
| `wsm repo id [SPEC\|REPOSITORY] [--new]` | Each clone's id, `.anfs/id` on its default branch (lib/anfs/repo.sh's `anfs_repo_id`): `REPOSITORY STATUS ID` (`ok`, `no id`, `uncommitted`, `invalid id`, `duplicate id`, `not cloned`); `--new` writes one into each clone that has none, never changes one, and says to commit it |
| `wsm role ls [SPEC]` | The old shape's roles (`role:`; a space in the new shape names its stores in `stores:`, dsm's: `dsm store spaces`): where each space's `docs` and `register` are: `SPACE ROLE REPOSITORY FROM` (FROM `own`, the ancestor space it comes from, or `default`: register is the top space's docs); `--json` adds `dir` and `parent` (the space's parent, null at the top) |
| `wsm role show ROLE [SPACE]` | One: the repository a space's role resolves to (no SPACE: the space around `.`) |
| `wsm repo install [SPEC\|REPOSITORY] [-n]` | Clones what the installed spaces under `SPEC` declare and is missing, or one repository, and links their `source:` entries; pulls nothing (the clone half of `install`) |
| `wsm repo ssh [SPEC]` | Switches the clones under `SPEC` whose origin is a GitHub https URL to ssh (`<id>: origin -> git@...`), as `anfs source ssh`. `space.yml` is the source's and is not edited: an https URL in it is noted (`<id>: https in space.yml`) |
| `wsm repo push [SPEC\|REPOSITORY...] [--all] [-n]` | Pushes the current branch of each named clone (as `repo ls` names it), of the clones under each SPEC (resolved as `repo ls` resolves it: `cnfs/partitia` that space's, `cnfs/` every space under it; ahead ones pushed, the rest `up to date`; a bare id with none of its own but children with some says `did you mean cnfs/?`), or of every one ahead of its upstream (`--all`), with plain `git push`: never forced, no `--set-upstream`; uncommitted changes stay and the commits still go. One row each, `REPOSITORY STATUS BRANCH UPSTREAM` (`pushed N`, `pushed N (after version bump)`: the pre-push hook bumped versions and refused with `bumped: push again`, so it was pushed once more; `up to date`, `no upstream`, `detached`, `rejected`, `not cloned`); `-n` says what would be pushed. Exit 1 when one was not pushed. Neither names nor `--all` lists the ones ahead. As `anfs source push` |
| `wsm repo move REPOSITORY SPACE [-n] [-v] [-i]` | Moves a repository to another space (any source's): its entry leaves the one `space.yml` for the other with its comments and keys, and its clone moves in one rename, its uncommitted changes, stashes, branches and worktrees with it (the worktrees elsewhere are repaired, a job's record of it as `anfs work`'s origin follows). A `source:` entry's link moves; the source stays where anfs keeps it. REPOSITORY as `repo ls` names it, `<space>/<name>`, a bare name from the directory, or the end of one id; SPACE as `show` takes one. Refused, with nothing changed, when something is at the new place, it is on another filesystem, the space it goes to is not installed (while there is a clone to move), or either `space.yml` cannot be edited as text without changing more than the entry (a list on one line: write one entry a line). What else in the `space.yml` names it (`stores:`, `guard:`) is said (with `-v` or `-n`), not edited. As `mv`: silent when it is done, `-v` says each step as it is done (`moved`, `edited`, `repaired`), `-n` each step it would take; it does not ask, `-i` asks first. Nothing is committed but with `--commit`: it says which sources to commit in |
| `wsm skill ls [SPEC]` | Each skill the spaces under `SPEC` have (their own, and those of the spaces above that they inherit: `--json` `from`, the space that states it), and its state in the space: `SKILL STATUS REPO` (`ok`, `partial`, `missing`, `waiting` for an agent, `*` for a whole remote repo; a linked one `replaced`, `missing src`; `-` while the space is not installed) |
| `wsm skill show SPACE/NAME` | One skill a space declares: its state, how it is installed (`link`, `npx`), its directory, each place in the space it is linked or copied to with that one's state, and its `SKILL.md` |
| `wsm skill install [SPEC] [-n]` | Installs the declared skills of the installed spaces under `SPEC` into their directories (the skills half of `install`) |
| `wsm skill rm [-y] SPEC...` | Asks, then removes a space's declared skills from it, or one (`<space id>/<name>`); skills it does not declare stay |
| `wsm install [SPEC...] [-n] [-f] [-y]` | Links spaces into `$WSM_SPACES_HOME/<id>`, clones their repositories, links their `source:` entries to the sources and installs their `skills:`. With no `SPEC`, the space at `.`, which must hold a `space.yml` |
| `wsm remove [-y] SPEC...` | Asks, then unlinks installed spaces; cloned repos and your own files stay |
| `wsm new [ORG/]PATH` | Creates a space in the source that serves the path (`lgat/marketing/x`: lgat's marketing source), with a new id; installs it when the space around it is installed. Each tool that owns a section of space.yml gives its part: `-i` asks, else each takes its default (docs/concepts/space-sections.md); silent but for `next:`, `-v` says which tool wrote what |
| `wsm sections [ORG/]PATH` | What `wsm new` would ask for it: each section, its tool, its default and where that comes from; `--json` the questions (the ui's wizard) |
| `wsm id [SPEC] [--new]` | Prints a space's id (`id:` in its `space.yml`; no `SPEC`: the space around `.`; a prefix: `SPACE STATUS ID` rows, STATUS `ok`, `no id`, `invalid id` or `duplicate id`). `--new` writes one into each space `SPEC` names that has none, and never changes one. `wsm ls` notes `no id` (of an installed space) and `duplicate id` |
| `wsm validate [SPEC]` | Checks each `space.yml` `SPEC` names (none: the space at `.`) against its schema: `SPACE LEVEL FIELD MESSAGE`, a row per finding naming the field with the schema's description (`--json`: `description`, the whole of it), or `ok`. Errors are what wsm refuses (the manifest's, with `wsm ls`'s and install's words) or the schema does not allow; warnings, what is kept and read as `none` (`coordinator:`, `anfs:`) or not read at all (a key the schema does not know). Down the tree: an `except` naming another space's repository, a policy a subspace loosens ("A space governs its own repositories" below). Exit 1 on an error. "The schema" below |
| `wsm policy ls [SPEC]` | Each space's policies (`lib/anfs/policies`: the guard's level, `approvals:`) as the spaces from the root space down merge them, tightened only: `SPACE FIELD VALUE FROM DECLARED BY` (FIELD its path in `space.yml`; VALUE the one in force, none when no space states it; FROM the space that states it; DECLARED the space's own, which when it differs from VALUE is looser and not applied; BY its reader, agm or anfsd); `--json` adds `id`. anfsd reads `approvals:` from it (anfs-30w1u) |
| `wsm event ls [SPEC...] [-f [--once]] [--type G] [--subject S] [--since D] [--by A] [--after ID]` | The event log of the space around `.`, or of the spaces `SPEC` names: `EVENT SUBJECT SPACE BY`, oldest first; `--json` the CloudEvent lines. `-f --once` waits for a match (lib/anfs/events.sh; AGENTS.md "Events") |
| `wsm event ls ... --cursor FILE` | Reads from the log positions FILE holds and saves the ones reached: resumes exactly, whatever the ids (`--after` is id order, and a line can arrive late with an older id) |
| `wsm lease ls\|holder\|claim\|renew\|release` | Leases: a role held in the space at `.` by one process at a time (`$ANFS_STATE_HOME/leases/<space id>/<role>.json`), live while its pid runs and its renewal is younger than its TTL; `lease.claimed`, `lease.released`, `lease.expired` events. A dispatched run cannot claim (77) (lib/anfs/lease.sh; AGENTS.md "Leases") |
| `wsm wait [--type G]... [--window D] [--max D] [--hook] --claim ID ROLE` | Waits for the events that wake the role's holder, from the lease's cursor (nothing between two holders is missed), renewing the lease; prints the batch and exits 0 (`--hook`: stderr, exit 2). For the `coordinator` role the types and window default to the space's `coordinator:` |
| The coordinator (06b, 06b2) | Every installed space has a coordinator unless its `space.yml` says `coordinator: none`: a session of a coding agent that holds the space's `coordinator` lease and waits for its events (`wsm wait --hook`). `wsm install` (and `wsm id --new`) records that policy beside the lease for the agent's adapter, and `wsm ls` notes `coordinator outdated` when space.yml has changed since (`wsm show` has both: Policy, the policy now with each value's layer, and Recorded at install, what was recorded against it; `wsm install <space>` records it again). A space's `anfs: enabled|none` (absent: the machine's `WSM_ANFS`, wsm's setting: `wsm config set WSM_ANFS=none`, default `enabled`) says whether anfs acts for agent sessions there at all; `none`: no coordinator, no inbox line, no status line. wsm records it beside the policy (`anfs.policy`), and a value that is neither is warned about and taken as `none`. The adapter is the harness's package, extending wsm in `~/.local/lib/wsm.d/<package>/`: Claude Code's is anfs/claude's (`~/.local/lib/wsm.d/claude/hook`, with the hooks and status line it puts into `~/.claude/settings.json`; its README) |
| `wsm add FILE...` | Moves files (or every file under a directory) into the source, then links them back |
| `wsm move [-n] [-f] ORG/PATH TO-SOURCE` | Moves a space (to a source id: `lgat/marketing` takes `lgat/x` to `lgat/marketing/x`) and the spaces under it to another source with its history (commits in both, nothing pushed); when installed, its directory under the root moves too (clones and your files inside untouched) and its links are made again. Ids that name it are not rewritten: the check lists them |
| `wsm cd [-s] [QUERY]` | Jumps to an installed space; with no `QUERY`, to the deepest one you are in, then enters it (`wsm run`, below). `-s`, `--source`: to its directory in the source instead (nothing entered) |
| `wsm run [-n] [SPACE] [-- CMD...]` | Completes the space you are in (or SPACE) as its `wsm.on_enter` says: what `wsm ls` calls `incomplete` or `stale`, done by install's own steps for that space (below, "Entering a space"); then runs `CMD` in the space's directory with `ANFS_SPACE` its id, what the completion said on stderr, and exits with `CMD`'s status (`wsm run acme -- git status`, from anywhere). No `CMD`: the completion alone. `wsm cd` runs it once there, and so does an agent session's start (agm's start hook, the harness's adapter). `-n` says what the completion would do; `--json` one object (neither takes a `CMD`) (`space`, `on_enter`, `from`, `state`, `dry_run`, and the lists `link`, `rest`, `did`, `left`, `failed`, `never`) |
| `wsm path [-s] [QUERY]` | Prints that path (what `cd` is built on) |
| `wsm implode [-y]` | Unlinks every installed space and deletes wsm's state; contents are kept |

`SPEC` is an **id** or a **prefix**:
- an id, `lgat`, `lgat/tech/web`: that space only (`lgat` is the default source's root space);
- a prefix ending in `/`, `lgat/`, `lgat/tech/`: every space at or under it, in every source of the
  organisation (`lgat/` takes `lgat/marketing/...` too; `install` asks first);
- the first segment is the organisation when it is the label of one with `spaces/`; otherwise the
  spec is a path (`tech/web`, `marketing/social`), taken from the highest-priority organisation
  that has it.

`install` takes several specs (`wsm install lgat/ cnfs/partitia`); a spec that names no space fails
before anything is linked. `remove` takes the same forms, matched against what is installed.

`QUERY` for cd and path is an installed id; failing that, the installed ids that end in it (`web`,
`tech/web`); failing that, a source (`lgat` or `lgat/`) names `<root>/lgat`. An ambiguous query
lists the candidates and exits 2. With `-s`, a source-qualified query needs nothing installed:
`wsm cd -s lgat/spikes` is `<lgat>/spaces/spikes`.

`~/.config/sh/20-tools/wsm.sh` also exports `WSM_SPACES_HOME` (from `wsm config get`, once per shell; a value already in the environment wins), which a coding agent's hooks read (Claude Code's: anfs/claude): after `wsm config set WSM_SPACES_HOME=...`, open a new shell (until then the old value is the environment's, and wins).

`wsm cd` needs the shell function in `~/.config/sh/20-tools/wsm.sh`: a subshell cannot change its parent's
directory, so the binary prints the path and the shell does the `cd`.

## Entering a space: wsm run, on_enter

Entering a space completes it (anfs-7lsa5): `wsm run [SPACE] [-- CMD...]`, which `wsm cd` runs once it is there and
an agent session's start runs in the session's directory with no terminal (agm's start hook:
anfs/claude's `~/.local/lib/agm.d/claude/hook start`, what it says first in the session's
context). What `wsm ls` would call `incomplete` or `stale` is done then, by `wsm install`'s own
steps for that space alone, as its setting `wsm.on_enter` says; then `CMD`, when given, runs in
the space's directory (`ANFS_SPACE` its id, so the events it logs are the space's), its exit status
`wsm run`'s; a completion that failed still runs it (it said why, on stderr):

```yaml
wsm:
  on_enter: ask        # auto | ask | off
```

| Value | What entering does |
| --- | --- |
| `auto` | all of it, and says what it did (`wsm: rws: linked 1 file, cloned infra`) |
| `ask` (the default) | the links (its files and leftovers, a source's link, a skill's link) silently; a clone (a repository, a source not cloned here) or the coordinator's setup (what install records for the harness's adapter) it shows and asks about at a terminal, and with none names them (`not done (on_enter ask, no terminal): clone infra; wsm install rws does it`) |
| `off` | nothing (`wsm ls` shows what is missing) |

What is in the way is never moved (`wsm install -f` does that, said as `never on entering`),
nothing is pulled, and the person's files are never touched: it only adds what is missing and
re-applies what changed. One run per space at a time (a lock under `$WSM_STATE_HOME/run/`), so
two sessions starting at once never race. Each completion that did something is an event,
`space.completed` (data `on_enter`, `did`, `left`; the registry's "Spaces").

`on_enter` is a setting (the glossary's): a space inherits it from the spaces above it, up to the
root space, and any space changes it by stating its own. The cascade, lowest first: wsm's default
(`ask`), the machine's default (`WSM_ON_ENTER`, `wsm config set WSM_ON_ENTER=auto`), the root
space, each space down to this one, the machine's override (`WSM_ON_ENTER_OVERRIDE`: `off` turns it
off on this machine). `wsm show SPACE` has the settings merged, each value with its layer (`--json`:
`settings`, layers.sh's values and provenance); a value that is not one of the choices is warned
about and left out (the layer below stands), and `wsm validate` says it.

## Skills down the spaces

A space's skills are its own `skills:` and, while its setting `wsm.inherit_skills` is true (the
default; anfs-49rxo), the skills of the space above it as that one has them: up the spaces to the
root space, or to the first that does not inherit. A subspace adds its own; a skill it states that
a space above states too is installed once; `inherit_skills: false` is its own alone, and the
subspaces below it inherit that unless one says `true` again (a setting: the cascade as
`on_enter`'s). An inherited skill is installed in the subspace's own directory when the subspace is
installed or entered (`wsm install acme/team`, `wsm cd acme/team`), never by the parent's install:
`wsm ls` says `incomplete` (`1 skill link missing`) until then. One the spaces above no longer state
leaves it the same way (`N skill links no longer declared`): a link in its skill places into a
source's `skills/` that no space of its chain declares is wsm's, and goes; a link or copy of
yours stays. An inherited entry that cannot be (no such skill) is its own space's to say: the
subspace leaves it out quietly.

## The state: wsm ls

Nothing is recorded: `wsm ls` reads each space's state off the disk, `SPACE STATE HARNESS LEASE
NEXT`. With no SPEC it lists from the current directory down, as `ls` does (`ANFS_SCOPE=directory`):
in a space, it and its subspaces; in a directory between spaces (no `space.yml`), the spaces under
it; in an organisation's root space, the organisation; outside every organisation, all of them
(as `--all`). Its first line on stderr says which (`lgat/spikes and below (from the current
directory); --all for every organisation`). A directory as SPEC (`.`, `..`, `../lgat`, an absolute
path) is taken the same way, resolved logically from `$PWD` (`../lgat` from `lgat/next` is `lgat`,
wherever `lgat/next` is on disk), whatever `ANFS_SCOPE` says.

| STATE | What causes it | NEXT |
| --- | --- | --- |
| `ok` | installed, and everything `space.yml` declares is in place | `-` |
| `not installed` | `<root>/<id>/space.yml` is not a link to the space's `space.yml` | `wsm install <space>` |
| `incomplete` | installed, and something `space.yml` declares is missing or wrong on disk: a file's or `links:` link (`missing`, `wrong`), a repository not cloned or a source's link not made (`N repos missing`), a skill's link, a `leftover` (a link whose file left the source), a path `in the way` (a file or directory of yours where a link goes: `wsm add FILE` keeps it), no id | `wsm install <space>` (`-f` when something is in the way: it is moved to wsm's backup directory), `wsm id --new <space>` for the id (a duplicate's: delete the copy's `id:` line first) |
| `stale` | installed from an older `space.yml`: what install records beside the space, not in it (the coordinator's policy and `anfs:`, for the agent's adapter), is not what `space.yml` says now, and only a re-install applies it | `wsm install <space>` (`coordinator setup changed`, `anfs: changed`) |
| `invalid` | `space.yml` does not validate: the schema, a refused `links:` or `files:` entry, a dropped key, an invalid id, a repository that cannot be; installed or not | `wsm validate <space>` (the first error) |
| `not in the source` | the tree has the space's `space.yml` link, the source no longer has the space | `wsm remove <space>` |

A space both incomplete and stale is `incomplete`, its NEXT naming both (`wsm install lgat/next (1
repo missing, coordinator setup changed)`); with no id, two commands (`wsm install rws (1 repo
missing); wsm id --new rws (no id)`). HARNESS is the kind of what holds the space's `coordinator`
lease (`claude`, `herdr`, `firstmate`, `shell`; `-` none), LEASE that lease as `wsm lease holder`
judges it: `live, 2m ago` (its last renewal), `expired 3h ago` (when it lapsed), `dead` (its
holder's process is gone), `-` (never held, or released).

`wsm ls --json` keeps every key it had: `status` (`ok`, `partial`, `invalid`, `not in the source`,
`not installed`) and `note` (`1 missing, 1 leftover, coordinator outdated, no id`) as they were,
the counts as `missing`, `wrong`, `in_the_way` and `leftover`, `coordinator` (the policy's state,
`ok` or `outdated`), `coordinator_kind` and `coordinator_holder` (`{kind, session, pid}`; null
when none is live). It adds `state`, `harness`, `lease` (`{state, last, kind}`: `live`, `expired`
or `dead`, its last renewal, its holder's kind; null never held or free), `next` (the commands,
`; `-separated) and `reason` (theirs), and the cells `lease_summary` and `next_summary`. `wsm ls
<id> --json` adds `files`: each of the space's files and its state (`ok`, `missing`, `wrong`, `in
the way`, `leftover`), relative to the space. `wsm show` has `state`, `next` and `reason` too.

What other tools take of a `space.yml` is in `wsm ls --json` too, so none reads one itself
(anfs-860hm), all the spaces in one call (the cheap path: a `wsm show` a space is seconds):

| Key | What |
| --- | --- |
| `parent` | the nearest space above it (`lgat` for `lgat/tech/web` when there is no `lgat/tech`), null at a root |
| `sections` | its `stores`, `notices`, `agents`, `approvals`, `access`, `dispatcher`, `rules`, `post_merge`, `reports`, `context` and `people`, as written (the schema's shape; a `space.yml` of two documents merged); a key absent when the file has none, `{}` for none at all. Read with jq: `wsm ls --json \| jq '.[] \| {space, docs: .sections.stores.docs}'` |
| `stamp` | the `space.yml`'s git blob hash: it changes when the file's content does, so a reader caches what it took on it |

`wsm show --json` has the three too (`wsm show` prints `Parent`, `Stamp` and `Sections`).

`repo ls` reports each repository as `clean`, `dirty`, `unpushed`, `no upstream` (both may follow
`dirty, `), `missing`, `not a repo`, `not installed`, `no path` or `invalid`; its `--json` adds
`space`, `path` and `dir` (where it is cloned, null while its space is not installed).

There is no `repo update`: a space's repositories are never pulled (what is checked out is
yours), and no `repo add`/`remove`: a repository is declared in the source's `space.yml`;
`repo move` is the one verb that edits `space.yml` for you, and only to move an entry. Cloning
and the states are `lib/anfs/repo.sh`, shared with `anfs source`, and so is `repo push` (`anfs source
push`): pushing is the one thing wsm does to a clone after it is made, and only when asked.

### Lists that follow the directory

With `ANFS_SCOPE=directory` (anfs's setting, `~/.config/anfs/anfs.local.env`; default `all`),
`wsm ls`, `wsm repo ls` and `wsm skill ls` with no SPEC, run inside an organisation's folder
(`<spaces>/lgat`, anything below it, or a source checkout of it), are that organisation's:
`wsm ls` in `<spaces>/lgat/next/docs` is `wsm ls lgat/`, and says so on stderr (`lgat (from the
current directory); --all for every organisation`). A subspace's folder scopes to its
organisation, not to the space. A SPEC (`wsm ls cnfs/`) or `-a`/`--all` lists as before; `--json`
is scoped the same, with no line. Outside any organisation's folder (`~`), every space. A wsm run
by another tool lists everything (core AGENTS.md, "Lists and --json").

A bare name (no `/`) follows the directory the same way: `wsm new marketing` in `<spaces>/anfs`
creates `anfs/marketing`, and in `<spaces>/anfs/technical` (a subspace) `wsm new frontend` creates
`anfs/technical/frontend`, a child of the space you are in; with `-v` or `-n` it says what it took
the name as (`wsm: new anfs/marketing (from the current directory)`). Outside every organisation's
folder a bare name is refused (`wsm new <org>/<name>`), except an organisation's own name (its root
space, as before). `show`, `path`, `cd`, `install` and `remove` take a bare name as the first space
(installed, for `path`, `cd` and `remove`) of the walk up from the space you are in: a child of it,
the space itself when the name is its last segment (`wsm show marketing` in
`<spaces>/anfs/marketing`), a sibling, and so on up to the organisation's; with `-v` or `-n` they
say which (`wsm: anfs/marketing (from the current directory)`). None: a space the name is as written
(another organisation's root, `wsm cd rws`), else exit 1 naming what was tried, never the space
around you. Tab completion offers the same bare names, for every one of them (resolve.sh's
`anfs_complete_scoped`). A name with a `/` is as written, wherever you are.

## Working in the tree

`wsm new` takes a path from where you are:

- **`SOURCE/PATH`** works anywhere (`wsm new lgat/tech/api`).
- **`PATH`** is below where you are: inside the tree (`wsm new web` in `<spaces>/lgat/tech` is
  `lgat/tech/web`), or below `spaces/` in a source checkout (anywhere else in the checkout, under
  `spaces/`, which is created if missing).

The space is created in the source. If the nearest space around it is installed, it is installed
too; a space made inside a space takes the files below it, and their links are already right.
`--commit` commits its `space.yml` in the source (nothing else; never pushed), as it does for
`wsm add`, `wsm id --new`, `wsm migrate` and `wsm repo move` (core's `--commit`; `ANFS_COMMIT=auto`
makes it the default). Without it, wsm says where to commit.

`wsm add` moves each file to the same place in the source and links it back as install would; it
then belongs to its nearest space, which must be installed. A directory adds every plain file
below it. It refuses, or skips quietly under a directory:

- anything inside a git repo (a clone);
- a repository's path;
- what the source's `.gitignore` ignores, so keep `.env` and the like there;
- a file under no space;
- `.DS_Store`.

Some tools save by renaming over a file, which replaces wsm's link with a plain copy (`in the
way`). `wsm add FILE` named explicitly puts the copy in the source, where `git diff` shows what
changed.

## space.yml

```yaml
repositories:               # paths relative to the space's directory
  - url: git@github.com:lgat/app
    path: repos/app         # optional; left out, the name git clone would use (app)
  - url: git@github.com:lgat/docs    # cloned into docs
    name: docs              # optional; left out, the URL's last part
  - source: anfs/kernel       # an anfs source by its id: its clone stays where anfs keeps it, linked here
    path: core              # optional; left out, the id's last segment (url: clones one no list has)
skills:                     # agent skills in the space's directory, and each subspace's that inherits them
  - anfs/pmm-images                  # a source's skill: linked, live (git-excluded)
  - vercel-labs/agent-skills:deploy-to-vercel   # anything else: npx skills (no :skill: all)
  - repo: ./skills                   # the older form, npx's: a repo or a path relative to
    skills: [a-skill]                #   this space.yml, and its skills (all when left out)
mcp:                        # MCP servers for the space's agent sessions (a run gets none)
  - name: grafana                    #   a stdio server: its program and arguments
    command: [bash, -c, 'exec "$(pcm path telemetry)/mcp-grafana"']
  - name: glitchtip                  #   an HTTP one, and a command printing its headers (a token's)
    url: http://localhost:8000/mcp
    headers: [bash, -c, 'exec "$(pcm path glitchtip)/mcp-headers" project=app']
containers: [postgres, anfs/valkey] # what the space works with: references (pcm's names)
machines: [debian-13]                #   and pmm's; never started by wsm
wsm:                        # wsm's settings: inherited down the spaces, any space changes one
  on_enter: ask                      #   auto | ask | off: what entering it does ("Entering a space")
  inherit_skills: true               #   the skills of the space above too ("Skills down the spaces")
```

**The top-level keys are the space's resources** (anfs-pvkbg), each read by the one tool that
manages it: `id`, `repositories` and `wsm` (its settings) are wsm's, `skills` psm's addresses; `stores:` (which
repository is the docs store and the register, by name: `{docs: docs, register: docs}`) and `notices:`
dsm's (`dsm store spaces` says which store each space reads); `guard:` (`{level: block, except: [<name>]}`) the workflow's;
`reports:` (the reports the space runs: `[{name: weekly, report: weekly-summary}]`) rsm's; `people:` (the seats: `[{role: CEO, person: jdoe, owner: true}]`)
hrm's; `rules:` and `approvals:` anfsd's. A tool names a repository by its
name, learnt through `wsm repo ls --json` (`name`; `<space>/<name>` beyond its space), never by
reading `repositories:`. A repository's id is `.anfs/id` on its default branch (`wsm repo id
--new`, then commit it).

**The old shape** (a repository's `role:`, `policy:`, `dispatch:`) is still read by the tools
that read it, and `wsm validate` warns about it; `wsm migrate [SPEC]` rewrites a `space.yml` into
the new one: `role: docs`/`register` into `stores:`, `policy:` into `notices:` and
`approvals:`, the sources `stores.also`, `guard.also` and `links:` name into `source:` entries
(those keys go; an id that is no source here is dropped and said), `dispatch:` into `rules:`
(`as:` is `wake:`), two YAML documents into one. The guard is agm's section (`agents.hooks`,
`agm help hooks`): `role: reference`, `policy:`'s guard and a top-level `guard:` are not
migrated (dropped and said; `wsm validate` warns of a `guard:` left). Comments
stay where yq keeps them (a blank line between keys does not). `wsm role ls` still shows the old
shape's roles.

**A space governs its own repositories** (anfs-r43pk). A subspace inherits everything its
parent space states (and so on up to the root space) and states only what it changes; a space
delegates its subspaces' repositories to them, so the guard's `except` names only its own, by
name. A setting a subspace changes freely; a policy (`lib/anfs/policies`: the guard's level,
`approvals:`) it tightens, never loosens. `wsm validate` says what agm finds wrong in its
section (`agm __section_check`: an `except` naming another space's repository among it) as an
error, and a looser policy than a space above states as a warning: its reader holds to the stricter one (agm's guard in its own cascade; anfsd's
`approvals:` from `wsm policy ls`, anfs-30w1u). `wsm policy ls [SPEC]` shows each space's
policies as the spaces above it merge them: the value in force, the space that states it, the
space's own, and the tool that reads it.

**One YAML document.** A `space.yml` is one document: `wsm id --new` writes the id after a
leading `---`, never before it; `wsm validate` warns about a file of two.

**The schema** (`~/.local/share/wsm/space.schema.yml`, anfs-18cb) declares every key above, and
anfsd's, once: each field's label (`title`), help (`description`), default, choices (`enum`),
examples and constraints, for `wsm validate` and for the forms that will edit a space (the
terminal's and the ui's: one declaration, two renderings). It is JSON Schema (draft 2020-12) in
YAML, the form editors' YAML language servers read (`# yaml-language-server: $schema=<its $id>`),
and wsm reads it with yq: only `type`, `enum`, `pattern`, `minLength`, `properties`,
`additionalProperties: false`, `required`, `items` and a `oneOf` whose branches differ by type are
checked. A key marked `x-wsm-check` is checked by wsm's own reader, which says it in its own words
(the manifest's errors, `coordinator:`, `anfs:`, `id:`, and the old shape's warnings); an
`x-anfs-owner` key is another tool's, declared for the forms and checked by it alone: anfsd's
(`access:`, `agents:`, `rules:`, `approvals:`, `dispatcher:`, `notify:`, `post_merge:`: `anfs
agents rules`), dsm's (`stores:`, `notices:`), hrm's (`people:`), rsm's (`reports:`), the workflow's (`guard:`); `deprecated`
keys are the ones that went.
A key the schema does not know is kept and is a warning, never an error. `wsm ls` and `install`
are unchanged: what they refuse is what they refused before.

**What went** (units/machines/08, wsm 0.17: no space used them): `depends:`, `files:`, a
repository's `ref:`; and `links:` (anfs-mtsyn, wsm 0.51: a source in the space is a `source:`
entry; `stores.also` and `guard.also` went with it, read by nothing now). A `space.yml` that still has one is `invalid` in `wsm ls` (the first error
is its note) and `wsm install` says every error and installs nothing; each error says what to do
instead (install each space you need; keep the file in the space, where it is linked; check out
what you want in the clone).

**`containers:` and `machines:`** name what the space works with, as a stack's lists do: a name or
`<org>/<name>`, references only (the resource is pcm's or pmm's). wsm checks their form (anything
else makes the space `invalid`) and shows them (`wsm ls <id> --json`: `containers`, `machines`);
it never starts them: `pcm up` and `pmm up` do.

A repository's id is `<space id>/<path>` (`lgat/tech/web/app`). Its path may not leave the space,
lie inside a subspace or hold one (`invalid`), so the longest prefix of an id that is a space is
always its space. Two repositories of one `space.yml` may not share a path.

**A `source:` entry** (anfs-mtsyn) is the anfs source of that id (`anfs/kernel`, `anfs/extensions`, or
`anfs` for the organisation's default source), never a clone of the space's: its clone stays where
anfs keeps the sources (`~/.local/share/anfs/sources/<org>/<name>`, a default source's at
`<org>/anfs`), and `install` links the entry's path to it (absolute, so a moved space keeps it). A
source no list has is added (`anfs source add <id> <url>`, the entry's `url:`) and one not cloned is
cloned there (`anfs source update <id>`) first. Anything else at the path (a clone, a directory, a link
elsewhere) is refused, said, and never moved, `-f` or not. The space depends on the source, never
the reverse: a space moved or reorganised never breaks the tools that run from the source. `wsm ls
<id> --json`'s `links` has each one's state (`ok`, `missing`, `missing src`, `wrong`, `in the
way`, `invalid`); `wsm repo ls` lists it (`source`, `source_dir`; its status the source's, `not
linked` until the link is there), and the other tools count it as one of the space's repositories
(dsm's store, agm's guard, from either path). Its pulls are `anfs source update`'s and its pushes
`anfs source push`'s (`repo ssh`, `push` and `id` pass it over); `remove` takes the link only while it
points at the source, never the clone.

**A source's skill** (`<source>/<name>`, psm's addresses) is linked, never copied: its directory at
`.agents/skills/<name>` and in each installed harness's project folder (`meta.skills.project`,
e.g. `.claude/skills`), so an edit in the source is live. The links point at an absolute place on
this machine, so when the space's directory is inside a git repository wsm lists them in that
repository's `.git/info/exclude`; `remove` takes the links and the lines.

**Every other `skills:` entry** goes through the skills CLI (`npx skills`, without `-g`, run in the space's directory),
for the agents ppm installed (packages that declare `meta.agent`). The CLI writes
`.agents/skills/<name>/`, an agent's own directory (`.claude/skills/<name>`) and
`skills-lock.json`; `wsm add` steps around them. A path's skills are copied again on every
install (edits in the source arrive that way); a remote's when missing for an agent. No agent yet
is `waiting` and no skills CLI a warning: neither fails an install, and a space without `skills:`
never runs it. A space's skills are its own: a subspace's install never installs its parent's.
Installing an agent package (`ppm install`) installs every installed space's skills for it;
removing one unlinks them from it. `remove` takes a space's declared skills first, never one you
added by hand. The CLI is Homebrew's `skills`, which wsm's package declares (never npx).

**`mcp:`** (anfs-mszto) declares the MCP servers the space's agent sessions get. wsm knows no
harness: install hands the list (as JSON, with the space's id) to every installed harness adapter
that has an `mcp` script (`~/.local/lib/wsm.d/<package>/mcp sync <space id> <dir>`, the list on
stdin), which writes it where its harness reads a project's servers (anfs/claude: the space's
`.mcp.json`, merged with the servers already there) and says what it wrote, which wsm lists in the
repository's `.git/info/exclude` as it does a source skill's links. A token is never in the file: a
server's `headers:` command prints it when the harness asks. An entry that is not one of the two
shapes is warned about and left out; a space with no id gets none; `remove` (and a space.yml with no
`mcp:`) hands the adapter an empty list, which takes the space's out.

Install never pulls: what is checked out is yours. Re-running it is how a space picks up files
and repositories added since, and drops the links to files the source no longer has.

## How it is kept

- **Linked, as ppm links packages** (`lib/anfs/link.sh`): one relative link per file, exactly as `stow --no-folding` wrote them, so a clone never lands in the source. Every file is linked,
  `README.*`, `LICENSE.*` and `.gitignore` included; only `.DS_Store` is not. Anything already in
  the way fails that space before anything is linked, every file named. **`-f` moves it aside**,
  to `$WSM_STATE_HOME/backup/<source>/<path>` (`.1`, `.2` when taken), and links; nothing puts it
  back (`remove` does not restore: there is no record).
- **Nothing is recorded.** A space is installed when its `space.yml` link is there; each file's
  state is its link checked against the source, with one `readlink` for every link. A link whose
  file left the source is found by looking only at the directories of `<root>/<source>/` that
  mirror one of the source's `spaces/`, plus one level for a space that vanished. So a clone of
  any size inside a space costs one directory entry, and **a space that vanished two or more levels
  below the nearest directory the source still has is not seen** (remove its directory by hand).
- **No root inside a source**: the source would be linked into itself, and the clones would land
  in it.
- **wsm acts only on what it derives from the source**: the spaces' files, its leftovers, the
  repository paths (cloned when missing, never pulled, never deleted), the `links:` dests, and
  what the skills CLI writes for the skills a space declares. Your files, your links and
  other tools' links in the tree (ovm's) are never listed, changed or removed.
- **remove and implode only take links** still pointing at the space's files, the leftovers, and
  `space.yml` last (an interrupted remove leaves the space `partial`), then the directories that
  leaves empty. Clones, your own files and a subspace's links keep a directory alive. `implode`
  also deletes `$WSM_STATE_HOME`, the backups included.

**Exit codes.** `0` success, `1` not found or failed, `2` ambiguous, `64` usage, `69` yq or git
missing, `73` already exists.

## Tests

```sh
bats packages/wsm/tests/
```

The suite runs the script straight out of the package with `HOME`, the XDG dirs and
`WSM_SPACES_HOME` in a temporary directory, and clones over `file://` from bare repos it makes; no
network.

`bench/run` is wsm's benchmark set for `vrm perf <release> --now` and the release's perf step (core's
`lib/anfs/bench.sh`): `wsm ls`, timed by its own `--time`, on an organisation of 10 and 100
installed spaces in a HOME of the fixture's own (dev tooling, never installed).
