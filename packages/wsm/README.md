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

`wsm install lgat/tech` links that space's files into `~/.local/share/anfs/organizations/lgat/spaces/tech/`,
one absolute link per file, to the source's file (so the directories stay real, what you put in them
stays yours and a space moved to another depth keeps its links), then clones the repositories its
`space.yml` declares. It installs the spaces above it first, those that are not installed, the root
at least (anfs-imyze R13): a space never looks up to a parent that is not there.

Each organisation's spaces are in its own directory, beside what else it runs here (anfs-384f5):
the space `<org>/<rest>` is at `$XDG_DATA_HOME/anfs/organizations/<org>/spaces/<rest>`, an
organisation's root space at `organizations/<org>/spaces/` (`anfs path show space lgat/marketing`;
the paths register, `anfs path list`). wsm writes nothing in your home outside XDG. `wsm help`
prints the template, and `wsm ls` and `wsm show <space>` give each space's directory (`--json`'s
`dir`): `wsm cd <space>` goes there. A shorter path is your own link (`ln -s
~/.local/share/anfs/organizations/lgat/spaces ~/lgat`).

### The homes

Every organisation's spaces and jobs (agm's, `organizations/<org>/jobs/<job>`) are under the
paths register's organisations' root, `$XDG_DATA_HOME/anfs/organizations`; a machine moves it
whole with `anfs path update data.organizations=<dir>`. The layout from before (one
`~/.local/share/anfs/spaces` for every organisation) is moved by `anfs migrate` (wsm's step,
`wsm __migrate`: each `spaces/<org>` to `organizations/<org>/spaces`).

The tree you work in mirrors the source. `wsm create` and `wsm file adopt` carry what you create there back
into the source, and `wsm ls` shows what differs. The source then holds everything but the clones.

wsm comes with anfs (`anfs/wsm`, part of the base install), and `anfs source install <source>` runs
`wsm install <org>/` after the other tools.

## Commands

| Command | What it does |
| --- | --- |
| `wsm ls [SPEC]` | The spaces at and below the active space, the current directory's, as `ls` lists one (with `ANFS_SCOPE=directory`; `--space SPACES` those in its place, `--space all` every space), each one's state and what fixes it: `SPACE STATE HARNESS LEASE NEXT` (below). SPEC is a space, a prefix (`lgat/`) or a directory (`.`, `../lgat`, resolved logically from `$PWD` as `cd` does); each space's directory is in `--json` (`dir`) and `wsm show`, and its `version` (its space.yml's blob: what a command that rewrites it takes as `--if`, anfs-sbfx0) |
| `wsm show SPACE` | One space (an id, not a prefix): `wsm ls`'s state and its files and links, each skill and repository it declares with its state and its name, its policy (the coordinator, `agm.coordinator`, and `wsm.anfs` merged, each value's layer in a comment: `# space.yml`, `# ANFS_WSM_ANFS (wsm.local.env)` or `# wsm's default`; `--json`: `merged`, the values and their provenance), its settings (`wsm:`, merged down the spaces, each value's layer: `--json` `settings`), the policy install recorded against it, and its `space.yml` as written, with its `version` (anfs-ui's space page reads `--json`) |
| `wsm repo ls [SPEC]` | The repositories the `space.yml` files under `SPEC` (none: the active space and the spaces below it) declare, and their state: `REPOSITORY STATUS URL` (`--json`: `name`, how the other tools name it, and `source`, `source_dir` for a `source:` entry). `--instances`: the repositories that hold instances alone, `REPOSITORY STATUS DIRECTORIES`, each with the instances' directories at its top ("Instances" below) |
| `wsm repo find DIRECTORY [--space S] [--write]` | Where a package's instances are ("Instances" below): the repositories that hold instances with DIRECTORY at their top, `REPOSITORY SPACE BY` (`--json`: `dir`, `url`); `--write` the one a write goes to. The helper every tool calls, a read in the toolkit API (`wsm.repo.find`) |
| `wsm repo create SPACE NAME --url URL [--instances]` | A new repository in SPACE: its entry in `space.yml` (`--instances`: `instances: true`), and, SPACE installed, its clone made here (main, origin URL, empty: its identity is its entry). Never pushed; the remote is yours to make (its first push, after its first commit: `git push -u origin main` in the clone). A fleet's first repository at a machine's first setup (`fleet create --url`, anfs-zc92a) |
| `wsm migrate [-n] [SPEC]` | Rewrites each `space.yml` into the shape by package (below): the old top-level keys into their packages' blocks, each under its package's comment, the comments moving with their keys; the older shape (a repository's `role:`, `policy:`, `dispatch:`, `links:`) first; two YAML documents into one; an id for a space with none; a source's skill no source has dropped, and said. `-n` prints each file's diff. `--commit` commits them; without it nothing is committed |
| `wsm repo show [SPEC\|REPOSITORY] [--new]` | Each clone's id, `.anfs/id` on its default branch (lib/anfs/repo.sh's `anfs_repo_id`): `REPOSITORY STATUS ID` (`ok`, `no id`, `uncommitted`, `invalid id`, `duplicate id`, `not cloned`); `--new` writes one into each clone that has none, never changes one, and says to commit it |
| `wsm repo install [SPEC\|REPOSITORY] [-n]` | Clones what the installed spaces under `SPEC` declare and is missing, or one repository, and links their `source:` entries; pulls nothing (the clone half of `install`) |
| `wsm repo push [SPEC\|REPOSITORY...] [--all] [-n]` | Pushes the current branch of each named clone (as `repo ls` names it), of the clones under each SPEC (resolved as `repo ls` resolves it: `cnfs/partitia` that space's, `cnfs/` every space under it; ahead ones pushed, the rest `up to date`; a bare id with none of its own but children with some says `did you mean cnfs/?`), or of every one ahead of its upstream (`-a`, `--all`: the active space's and those of the spaces below it; with `--space SPACES` those spaces', `--space all` every space's), with plain `git push`: never forced, no `--set-upstream`; uncommitted changes stay and the commits still go. One row each, `REPOSITORY STATUS BRANCH UPSTREAM` (`pushed N`, `up to date`, `no upstream`, `detached`, `rejected`, `not cloned`); `-n` says what would be pushed. Exit 1 when one was not pushed. Neither names nor `--all` lists the ones ahead (the active space's). A `source:` entry is the source's clone, pushed as `anfs source push` pushes it, and said on stderr (`wsm: cnfs/technical/anfs is the source cnfs/anfs: its clone, ..., as anfs source push cnfs/anfs pushes it`). As `anfs source push` |
| `wsm repo move REPOSITORY SPACE [-n] [-v] [-i]` | Moves a repository to another space (any source's): its entry leaves the one `space.yml` for the other with its comments and keys, and its clone moves in one rename, its uncommitted changes, stashes, branches and worktrees with it (the worktrees elsewhere are repaired, a job's record of it as `anfs work`'s origin follows). A `source:` entry's link moves; the source stays where anfs keeps it. REPOSITORY as `repo ls` names it, `<space>/<name>`, a bare name from the directory, or the end of one id; SPACE as `show` takes one. Refused, with nothing changed, when something is at the new place, it is on another filesystem, the space it goes to is not installed (while there is a clone to move), or either `space.yml` cannot be edited as text without changing more than the entry (a list on one line: write one entry a line). What else in the `space.yml` names it (`dsm.stores`, the guard's `except`) is said (with `-v` or `-n`), not edited. As `mv`: silent when it is done, `-v` says each step as it is done (`moved`, `edited`, `repaired`), `-n` each step it would take; it does not ask, `-i` asks first. Nothing is committed but with `--commit`: it says which sources to commit in |
| `wsm skill ls [SPEC]` | Each skill the spaces under `SPEC` (none: the active space and the spaces below it) have (their own, and those of the spaces above that they inherit: `--json` `from`, the space that states it), and its state in the space: `SKILL STATUS REPO` (`ok`, `partial`, `missing`, `waiting` for an agent, `*` for a whole remote repo; a linked one `replaced`, `missing src`; `-` while the space is not installed) |
| `wsm skill show SPACE/NAME` | One skill a space declares: its state, how it is installed (`link`, `npx`), its directory, each place in the space it is linked or copied to with that one's state, and its `SKILL.md` |
| `wsm skill install [SPEC] [-n]` | Installs the declared skills of the installed spaces under `SPEC` into their directories (the skills half of `install`) |
| `wsm skill rm [-y] SPEC...` | Asks, then removes a space's declared skills from it, or one (`<space id>/<name>`); skills it does not declare stay |
| `wsm mcp apply [SPEC] [-n]` | Hands each installed space's MCP servers (`agm.mcp`, as `agm mcp list` gives them) to every harness's adapter (the MCP half of `install`). The list itself is agm's: `agm mcp list` (`wsm mcp list` is gone) |
| `wsm install [SPEC...] [-n] [-f] [-y]` | Links spaces into `~/.local/share/anfs/organizations/<org>/spaces/<rest>`, clones their repositories, links their `source:` entries to the sources, installs their `psm.skills` and hands their MCP servers (`agm.mcp`, as `agm mcp list` gives them) to the harnesses' adapters. With no `SPEC`, the space at `.`, which must hold a `space.yml` |
| `wsm remove [-y] SPEC...` | Asks, then unlinks installed spaces; cloned repos and your own files stay |
| `wsm create [ORG/]PATH` | Creates a space in the source that serves the path (`lgat/marketing/x`: lgat's marketing source), with a new id; installs it when the space around it is installed. Each package that owns a block of space.yml (`meta: {section: {schema: section.schema.yml, command: true}}`; without `command: true`, its schema alone) gives its block: `-i` asks, else each takes its default (docs/concepts/space-sections.md); written in the blocks' order, each under its package's comment; silent but for `next:`, `-v` says which package wrote what. A refused name is a field error (`space`: `invalid`, `reserved`, `taken` (73); `--json`: `{error, field, code}`) |
| `wsm section list [ORG/]PATH` | What `wsm create` would ask for it: each block, its tool, its default and where that comes from; `--json` the questions (the ui's wizard) |
| `wsm section set SPACE BLOCK --value JSON` | A package's block of SPACE's `space.yml` set whole (`null` takes it out; merging is the caller's), checked against the block's schema as `wsm validate` checks it (a block no installed package declares: refused); only its lines change, a new one under its package's comment where `wsm create` puts it. `--commit` commits `space.yml` where the file is (through a link); `--json`: `{space, block, value, file, commit}` |
| `wsm id create SPEC` | Writes an id into each space `SPEC` names that has none, and never changes one. `wsm ls` notes `no id` (of an installed space) and `duplicate id` |
| `wsm validate [SPEC]` | Checks each `space.yml` `SPEC` names (none: the space at `.`) against its schema: `SPACE LEVEL FIELD MESSAGE`, a row per finding naming the field with the schema's description (`--json`: `description`, the whole of it), or `ok`. Errors are what wsm refuses (the manifest's, with `wsm ls`'s and install's words) or the schema does not allow; each block against its package's schema (a block whose package is not installed here: a warning); the old shape's keys are errors naming their blocks (`wsm migrate`); warnings, what is kept and read as `none` (`agm.coordinator`, `wsm.anfs`) or not read at all (a key the schema does not know). Down the tree: an `except` naming another space's repository, a policy a child space loosens ("A space governs its own repositories" below). Exit 1 on an error. "The schema" below |
| `wsm policy ls [SPEC]` | Each space's (under SPEC; none: the active space and the spaces below it) policies (`lib/anfs/policies`: the guard's level, `anfsd.approvals`) as the spaces from the root space down merge them, tightened only: `SPACE FIELD VALUE FROM DECLARED BY` (FIELD its path in `space.yml`; VALUE the one in force, none when no space states it; FROM the space that states it; DECLARED the space's own, which when it differs from VALUE is looser and not applied; BY its reader, agm or anfsd); `--json` adds `id` (FIELD without its leading dot: `anfsd.approvals.merge`, `agm.hooks.before-edit.guard.level`). anfsd reads `anfsd.approvals` from its rows in wsm's projection (anfs-30w1u, anfs-1e99h Q6) |
| `wsm projection apply [-n]` | wsm's projection of the installed spaces on the bus (anfs-1e99h Q6, Q13), in wsm's KV bucket: each space anfsd loads (an id and a directory; not invalid, not in the source) as `space.<host>.<space id>`, its row of `wsm ls --json --space all` (`space`, `id`, `dir`, `status`, `file`, every block but wsm's as `sections`) with its rows of `wsm policy ls --json` (`policies`), then the list, `spaces.<host>` (`{host, published, spaces: [{space, id}]}`); a key of this host's space no longer installed removed. A row each, published, kept (as it is) or removed; `-n` the plan. anfsd reads it instead of calling wsm: without the list it loads no space. Published by wsm itself after a run that installed or removed a space (before its callbacks), by `anfs bus up\|restart\|reload` (`meta.projection`) and by anfsd's clock every 5 minutes (`meta.schedule`: an edit or a pull); 69 without the bus (anfs/nats: optional, Q12) |
| `wsm projection validate [-a] [--strict]` | wsm's projection on the bus against the spaces' files (anfs-1e99h Q13): `THING RULE STATUS DETAIL`, a row each, ok (in step), fail (not on the bus, or not as the files say), warn (a key of a space no longer installed); skip without the bus. Only reads; exit 1 on a fail |
| `wsm event ls [SPEC...] [-f [--once]] [--type G] [--subject S] [--since D] [--by A] [--limit N] [--after CURSOR]` | The event log of the space around `.`, or of the spaces `SPEC` names: `EVENT SUBJECT SPACE BY`, oldest first; `--json` the CloudEvent lines. `-f --once` waits for a match (lib/anfs/events.sh; AGENTS.md "Events") |
| `wsm event ls ... --cursor FILE` | Reads from the log positions FILE holds and saves the ones reached: resumes exactly, whatever the ids (a page, `--limit` and `--after`, is by id, and a line can arrive late with an older id) |
| `wsm lease`, `wsm wait` | Retired (anfs-5biq8): the coordinator's lease is agm's, `agm coordinator claim\|release\|show [space]`, and its wait `agm __listen` (lib/anfs/lease.sh; AGENTS.md "Leases") |
| The coordinator (06b, 06b2) | Every installed space has a coordinator unless its `space.yml` says `agm: {coordinator: {harness: none}}`: a session of a coding agent that holds the space's lease (keyed by the space) and waits for its events (`agm __listen --hook`; `agm help coordinators`). `wsm install` (and `wsm id create`) records that policy beside the lease for the agent's adapter, and `wsm ls` notes `coordinator outdated` when space.yml has changed since (`wsm show` has both: Policy, the policy now with each value's layer, and Recorded at install, what was recorded against it; `wsm install <space>` records it again). A space's `wsm.anfs: enabled|none` (absent: the machine's `ANFS_WSM_ANFS`, wsm's setting: `wsm config set ANFS_WSM_ANFS=none`, default `enabled`) says whether anfs acts for agent sessions there at all; `none`: no coordinator, no messages line, no status line. wsm records it beside the policy (`anfs.policy`), and a value that is neither is warned about and taken as `none`. The adapter is the harness's package, extending wsm in `~/.local/lib/wsm.d/<package>/`: Claude Code's is anfs/claude's (`~/.local/lib/wsm.d/claude/hook`, with the hooks and status line it puts into `~/.claude/settings.json`; its README) |
| `wsm file adopt FILE...` | Moves files (or every file under a directory) into the source, then links them back |
| `wsm move [-n] [-f] ORG/PATH TO-SOURCE` | Moves a space (to a source id: `lgat/marketing` takes `lgat/x` to `lgat/marketing/x`) and the spaces under it to another source with its history (commits in both, nothing pushed); when installed, its directory under the root moves too (clones and your files inside untouched) and its links are made again. Ids that name it are not rewritten: the check lists them |
| `wsm cd [-s] [QUERY]` | Jumps to an installed space; with no `QUERY`, to the deepest one you are in, then enters it (`wsm exec`, below). `-s`, `--source`: to its directory in the source instead (nothing entered) |
| `wsm exec [-n] [SPACE] [-- CMD...]` | Completes the active space (SPACE, else the current directory's) as its `wsm.on_enter` says: what `wsm ls` calls `incomplete` or `stale`, done by install's own steps for that space (below, "Entering a space"); then runs `CMD` in the space's directory with `ANFS_SPACE` its id, what the completion said on stderr, and exits with `CMD`'s status (`wsm exec acme -- git status`, from anywhere). No `CMD`: the completion alone. `wsm cd` runs it once there, and so does an agent session's start (agm's start hook, the harness's adapter). `-n` says what the completion would do; `--json` one object (neither takes a `CMD`) (`space`, `on_enter`, `from`, `state`, `dry_run`, and the lists `link`, `rest`, `did`, `left`, `failed`, `never`) |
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

`wsm cd` needs the shell function in `~/.config/sh/20-tools/wsm.sh`: a subshell cannot change its parent's
directory, so the binary prints the path and the shell does the `cd`.

## Entering a space: wsm exec, on_enter

Entering a space completes it (anfs-7lsa5): `wsm exec [SPACE] [-- CMD...]`, which `wsm cd` runs once it is there and
an agent session's start runs in the session's directory with no terminal (agm's start hook:
anfs/claude's `~/.local/lib/agm.d/claude/hook start`, what it says first in the session's
context). What `wsm ls` would call `incomplete` or `stale` is done then, by `wsm install`'s own
steps for that space alone, as its setting `wsm.on_enter` says; then `CMD`, when given, runs in
the space's directory (`ANFS_SPACE` its id, so the events it logs are the space's), its exit status
`wsm exec`'s; a completion that failed still runs it (it said why, on stderr):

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
re-applies what changed. One run per space at a time (a lock under `$ANFS_WSM_STATE_HOME/run/`), so
two sessions starting at once never race. Each completion that did something is an event,
`space.completed` (data `on_enter`, `did`, `left`; the registry's "Spaces").

`on_enter` is a setting (the glossary's): a space inherits it from the spaces above it, up to the
root space, and any space changes it by stating its own. The cascade, lowest first: wsm's default
(`ask`), the machine's default (`ANFS_WSM_ON_ENTER`, `wsm config set ANFS_WSM_ON_ENTER=auto`), the root
space, each space down to this one, the machine's override (`ANFS_WSM_ON_ENTER_OVERRIDE`: `off` turns it
off on this machine). `wsm show SPACE` has the settings merged, each value with its layer (`--json`:
`settings`, layers.sh's values and provenance); a value that is not one of the choices is warned
about and left out (the layer below stands), and `wsm validate` says it.

## Skills down the spaces

A space's skills are its own `psm.skills` and, while its `psm.inherit` is true (the
default; anfs-49rxo; `wsm.inherit_skills` before anfs-98gdy), the skills of the space above it as that one has them: up the spaces to the
root space, or to the first that does not inherit. A child space adds its own; a skill it states that
a space above states too is installed once; `psm: {inherit: false}` is its own alone, and the
child spaces below it inherit that unless one says `true` again (a setting: the cascade as
`on_enter`'s). An inherited skill is installed in the child space's own directory when the child space is
installed or entered (`wsm install acme/team`, `wsm cd acme/team`), never by the parent's install:
`wsm ls` says `incomplete` (`1 skill link missing`) until then. One the spaces above no longer state
leaves it the same way (`N skill links no longer declared`): a link in its skill places into a
source's `skills/` that no space of its chain declares is wsm's, and goes; a link or copy of
yours stays. An inherited entry that cannot be (no such skill) is its own space's to say: the
child space leaves it out quietly.

psm reads the entries that are addresses (anfs-fk39q; `psm __space`, when psm is installed): a
selector picks source skills as `psm ls --all` does (`anfs/ --audience user`, `anfs/pim-*`,
anfs-2fev4), what each linked skill requires (its `skill.yml`) comes with it, and every space has
the umbrella `anfs` without stating it, at its root space's place; each unless the user scope
has it already (`~/.agents/skills/<name>`: the person's, met there). An entry that selects
nothing is said, as one no source has.

## The state: wsm ls

Nothing is recorded: `wsm ls` reads each space's state off the disk, `SPACE STATE HARNESS LEASE
NEXT`. With no SPEC it lists from the active space down (the current directory's, as `ls` does;
`ANFS_SCOPE=directory`): in a space, it and the spaces below it; in a directory between spaces (no
`space.yml`), the spaces under it; in an organisation's root space, the organisation; outside every
organisation, all of them (as `--space all`). Its first line on stderr says which (`lgat/spikes
and below (from the current directory); --space all for every space`). A directory as SPEC (`.`, `..`, `../lgat`, an absolute
path) is taken the same way, resolved logically from `$PWD` (`../lgat` from `lgat/next` is `lgat`,
wherever `lgat/next` is on disk), whatever `ANFS_SCOPE` says.

| STATE | What causes it | NEXT |
| --- | --- | --- |
| `ok` | installed, and everything `space.yml` declares is in place | `-` |
| `not installed` | `<root>/<id>/space.yml` is not a link to the space's `space.yml` | `wsm install <space>` |
| `incomplete` | installed, and something `space.yml` declares is missing or wrong on disk: a file's link (`missing`, `wrong`), a repository not cloned or a source's link not made (`N repos missing`), a skill's link, a `leftover` (a link whose file left the source), a path `in the way` (a file or directory of yours where a link goes: `wsm file adopt FILE` keeps it), no id | `wsm install <space>` (`-f` when something is in the way: it is moved to wsm's backup directory), `wsm id create <space>` for the id (a duplicate's: delete the copy's `id:` line first) |
| `stale` | installed from an older `space.yml`: what install records beside the space, not in it (the coordinator's policy and `wsm.anfs`, for the agent's adapter), is not what `space.yml` says now, and only a re-install applies it | `wsm install <space>` (`coordinator setup changed`, `wsm.anfs changed`) |
| `invalid` | `space.yml` does not validate: the schema (a block's too), a key of the old shape (`wsm migrate`), a refused `links:` or `files:` entry, a dropped key, an invalid id, a repository that cannot be; installed or not | `wsm validate <space>` (the first error) |
| `not in the source` | the tree has the space's `space.yml` link, the source no longer has the space | `wsm remove <space>` |

A space both incomplete and stale is `incomplete`, its NEXT naming both (`wsm install lgat/next (1
repo missing, coordinator setup changed)`); with no id, two commands (`wsm install rws (1 repo
missing); wsm id create rws (no id)`). HARNESS is the kind of what holds the space's coordinator
lease (`claude`, `herdr`, `firstmate`, `shell`; `-` none), LEASE that lease as `agm session show`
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
| `sections` | every block but wsm's, by package, as written (a `space.yml` of two documents merged): `psm`, `dsm` (`stores`, `notices`), `pcm` (`containers`), `pmm` (`machines`), `agm` (`coordinator`, `routes`, `hooks`, `mcp`, `routines`), `anfsd` (`approvals`, `access`, `routes`, `post_merge`, `dispatcher`), `hrm` and any other block; a block absent when the file has none, `{}` for none at all. A tool reads `.sections.<its package>`: `wsm ls --json \| jq '.[] \| {space, docs: .sections.dsm.stores.docs}'` |
| `description` | the space's `description:`, what it is for in plain words (the ui's Add a space shows it beside each space its organisation offers); null when it has none |
| `stamp` | the `space.yml`'s git blob hash: it changes when the file's content does, so a reader caches what it took on it |
| `sources` | the sources the space works on, its `source:` entries (linked into it), by the entry's path: `source` (as written), `name`, `dir` (the source's clone, where anfs keeps it) and `status` (the link's: `ok`, `missing`, `missing src`, `wrong`, `in the way`, `invalid`); `{}` for none. How the other tools find them (agm's guard), with their spaces (`wsm ls --json \| jq '.[] \| {space, sources: (.sources \| keys)}'`) |

`wsm show --json` has them too (`wsm show` prints `Description`, `Parent`, `Stamp` and `Sections`).

`repo ls` reports each repository as `clean`, `dirty`, `unpushed`, `no upstream` (both may follow
`dirty, `), `missing`, `not a repo`, `not installed`, `no path` or `invalid`; its `--json` adds
`space`, `path` and `dir` (where it is cloned, null while its space is not installed).

There is no `repo update`: a space's repositories are never pulled (what is checked out is
yours), and no `repo add`/`remove`: a repository is declared in the source's `space.yml`;
`repo move` is the one verb that edits `space.yml` for you, and only to move an entry. Cloning
and the states are `lib/anfs/repo.sh`, shared with `anfs source`, and so is `repo push` (`anfs source
push`): pushing is the one thing wsm does to a clone after it is made, and only when asked.

### The active space

The **active space** is the space whose context a command acts in: the one its SPEC names, else
the current directory's, else none (every space). With `ANFS_SCOPE=directory` (anfs's setting,
`~/.config/anfs/anfs.local.env`; default `all`), every list and every action on several spaces'
things, given no SPEC, follows it, the active space and the spaces below it, as `wsm ls` lists a
directory (above): `ls`, `repo ls`, `repo show`, `skill ls` and `policy ls` say so on stderr
(`cnfs/technical and below (from the current directory); --space all for every space`; not under
`--json` or `-q`); `repo push`, `repo install`, `skill install` and `mcp apply`,
which change things, say it with `-v` or `-n`. In `<spaces>/cnfs/technical/partitia` (a clone of
cnfs/technical) `wsm repo push --all` pushes cnfs/technical's repositories and those of the spaces below it that
are ahead, never another space's. An organisation's root space or folder is the organisation. A
SPEC names the space (`wsm repo ls cnfs/`, `wsm repo push anfs/docs`). Outside any organisation's
folder (`~`), every space. A wsm run by another tool (agm's guard, the ui's RPC) is never scoped
(core AGENTS.md, "Lists and --json"). `event ls`, `install`, `validate` and `migrate` take the
space at `.` as before; `show`, `path`, `cd`, `remove`, `create` and `repo move` resolve a bare
name from it (next). One function decides it, `_active_space`.

`--space SPACES` replaces the active space for one command, from anywhere: a comma list, each a
space as wsm names one (an id, `anfs/docs`; a name from the active space, `marketing` in
`<spaces>/anfs`; an organisation's name, its spaces; a glob, `'cnfs/*'`), each with its
child spaces; `--space all` is every space. `wsm repo ls --space anfs,cnfs/technical`, `wsm repo
push --all --space all`. A name that is no space exits 1 naming it; a SPEC and `--space` together
are a usage error (64). On the lists (`ls`, `repo ls`, `skill ls`, `policy ls`) it is the REST
grammar's filter flag of their `space` key (`--<key> VALUES`: core's `cli.sh`), taken as the
active space rather than as a filter of the rows; the actions (`repo push|install|show`,
`skill install`, `mcp apply`) declare it. No short form (`-s` is `cd`'s and `path`'s
`--source`). `all` is reserved: no space and no organisation may be called it (core's
`reserved-names`, its `name` lines; `wsm create` and `wsm validate` refuse it).

A bare name (no `/`) follows the directory the same way: `wsm create marketing` in `<spaces>/anfs`
creates `anfs/marketing`, and in `<spaces>/anfs/technical` (a child space) `wsm create frontend` creates
`anfs/technical/frontend`, a child of the active space; with `-v` or `-n` it says what it took
the name as (`wsm: new anfs/marketing (from the current directory)`). Outside every organisation's
folder a bare name is refused (`wsm create <org>/<name>`), except an organisation's own name (its root
space, as before). `show`, `path`, `cd`, `install` and `remove` take a bare name as the first space
(installed, for `path`, `cd` and `remove`) of the walk up from the active space: a child of it,
the space itself when the name is its last segment (`wsm show marketing` in
`<spaces>/anfs/marketing`), a sibling, and so on up to the organisation's; with `-v` or `-n` they
say which (`wsm: anfs/marketing (from the current directory)`). None: a space the name is as written
(another organisation's root, `wsm cd rws`) or an organisation's own name (its folder when it has
no root space, `wsm cd cnfs`, the same from anywhere), else exit 1 naming what was tried, never the space
around you. Tab completion offers the same bare names, for every one of them (resolve.sh's
`anfs_complete_scoped`). A name with a `/` is as written, wherever you are.

## Working in the tree

`wsm create` takes a path from where you are:

- **`SOURCE/PATH`** works anywhere (`wsm create lgat/tech/api`).
- **`PATH`** is below where you are: inside the tree (`wsm create web` in `<spaces>/lgat/tech` is
  `lgat/tech/web`), or below `spaces/` in a source checkout (anywhere else in the checkout, under
  `spaces/`, which is created if missing).

The space is created in the source. If the nearest space around it is installed, it is installed
too; a space made inside a space takes the files below it, and their links are already right.
`--commit` commits its `space.yml` in the source (nothing else; never pushed), as it does for
`wsm file adopt`, `wsm id create`, `wsm migrate` and `wsm repo move` (core's `--commit`; `ANFS_COMMIT=auto`
makes it the default). Without it, wsm says where to commit.

`wsm file adopt` moves each file to the same place in the source and links it back as install would; it
then belongs to its nearest space, which must be installed. A directory adds every plain file
below it. It refuses, or skips quietly under a directory:

- anything inside a git repo (a clone);
- a repository's path;
- what the source's `.gitignore` ignores, so keep `.env` and the like there;
- a file under no space;
- `.DS_Store`.

Some tools save by renaming over a file, which replaces wsm's link with a plain copy (`in the
way`). `wsm file adopt FILE` named explicitly puts the copy in the source, where `git diff` shows what
changed.

## space.yml

```yaml
id: tkj76y3nfx              # wsm create wrote it: never change it (wsm show says it)
repositories:               # paths relative to the space's directory
  - url: git@github.com:lgat/app
    path: repos/app         # optional; left out, the name git clone would use (app)
  - url: git@github.com:lgat/docs    # cloned into docs
    name: docs              # optional; left out, the URL's last part
  - source: anfs/kernel       # an anfs source by its id: its clone stays where anfs keeps it, linked here
    path: core              # optional; left out, the id's last segment (url: clones one no list has)
  - url: git@github.com:lgat/operations
    instances: true         # it holds instances: fleet/, deployments/ ... at its top ("Instances")
sections: {}                # the defaults wsm create gives the spaces made below, by block

# wsm: the space's settings: what entering it does, whether anfs acts for its agent sessions
wsm:
  on_enter: ask             # auto | ask | off: what entering it does ("Entering a space")
  anfs: enabled             # or none (left out: the machine's ANFS_WSM_ANFS)

# psm: the agent skills installed in the space
psm:
  skills:                   # in the space's directory, and each child space's that inherits them
    - anfs/pmm-images                # a source's skill: linked, live (git-excluded)
    - vercel-labs/agent-skills:deploy-to-vercel   # anything else: npx skills (no :skill: all)
    - repo: ./skills                 # the older form, npx's: a repo or a path relative to
      skills: [a-skill]              #   this space.yml, and its skills (all when left out)
  inherit: true             # the skills of the space above too ("Skills down the spaces")

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores: {docs: docs}

# pcm: the containers the space works with
pcm:
  containers: [postgres, anfs/valkey]   # references (pcm's names); never started by wsm

# pmm: the machines the space works with
pmm:
  machines: [debian-13]

# agm: the agents that work in the space, what their sessions get, the hooks around them
agm:
  agents:
    coordinator: {harness: claude}      # or none; wake, window, arm
  mcp:                      # MCP servers for the space's agent sessions (a run gets none)
    - name: grafana                  #   a stdio server: its program and arguments
      command: [bash, -c, 'exec "$(pcm path telemetry)/mcp-grafana"']
    - name: glitchtip                #   an HTTP one, and a command printing its headers (a token's)
      url: http://localhost:8000/mcp
      headers: [bash, -c, 'exec "$(pcm path glitchtip)/mcp-headers" project=app']

# anfsd: what the person is told of, who approves landing a run, what a dispatched run may reach
anfsd:
  approvals: {merge: person, install: person, push: person}
```

**The shape is by package** (anfs-98gdy). The space's own keys are at the top, wsm's: `id`,
`repositories` and `sections`. Then one block per package that reads a part, keyed by the
package's name (not the command's), each under its package's one-line comment (its schema's
`title`), in one order: `wsm`; what the space has, `psm`, `dsm`, `pcm`, `pmm`; who works in it,
`agm`, `anfsd`; what watches and reports, `telemetry`, `hrm`; then any other, as
written (`wsm validate` never enforces the order). A block's keys are its package's own words, and
its package reads it alone: `wsm.{on_enter,anfs}` wsm's; `psm.{skills,inherit}` psm's (wsm
installs them); `dsm.{stores,notices}` dsm's (`stores`: which repository is the document store and
the register, by name, `{docs: docs, register: docs}`; `dsm store list --json` says which spaces
read each store); `pcm.containers`, `pmm.machines`; `agm.coordinator` (`{harness:
claude|none, wake, window, arm}`, and what its runs get), `agm.routes` (what wakes the coordinator), `agm.hooks` (the lifecycle hooks, the guard
`before-edit`'s: `{guard: {level: block, except: [<name>]}}`) and `agm.mcp` agm's;
`anfsd.{approvals,access,routes,post_merge,dispatcher}` anfsd's; `hrm.people` (`[{role: CEO,
person: jdoe, owner: true}]`). `rsm:` and `cxm:` are retired: a space's reports and context are
its `agm.routines`; `wsm validate` warns of a block left, naming the routines (`agm routine
migrate -n` prints them) and the `wsm section set` that moves it. Every other tool takes a block from `wsm ls --json`'s `sections`, never the file. A
tool names a repository by its name, learnt through `wsm repo ls --json` (`name`;
`<space>/<name>` beyond its space), never by reading `repositories:`. A repository's id is
`.anfs/id` on its default branch (`wsm repo show --new`, then commit it). `parent` is never
written: the tree says it.

**The old shape is invalid**: a top-level `skills:`, `stores:`, `notices:`, `containers:`,
`machines:`, `agents:`, `mcp:`, `coordinator:`, `anfs:`, `approvals:`, `access:`, `rules:`,
`post_merge:`, `dispatcher:`, `reports:`, `context:`, `people:`, `dispatch:`, `notify:`,
`guard:` or `policy:`, `wsm.inherit_skills` and a repository's `role:` are each an error naming
the key's block, `next: wsm migrate <space>`; no tool reads them. **`wsm migrate [SPEC] [-n]`**
rewrites a `space.yml` into blocks, as text, so each comment moves with its key (a commented-out
key too) and nothing is reflowed: `skills` into `psm.skills` (`wsm.inherit_skills` into
`psm.inherit`), `stores` and `notices` into `dsm`, `containers` into `pcm`, `machines` into
`pmm`, `coordinator` into `agm.coordinator` (`claude` as `{harness: claude}`), `agents`'
`coordinator` into `agm.coordinator` and its `hooks` into `agm.hooks` (its other entries, roles,
dropped and said: anfs-5biq8; so are `agm.agents`', its `coordinator` becoming `agm.coordinator`), `mcp` into `agm.mcp`, `anfs` into `wsm.anfs`,
`approvals`, `access`, `rules` (as `routes`), `post_merge` and `dispatcher` into `anfsd`, `reports`, `context`
and `people` into `rsm`, `cxm` and `hrm`. The result is checked against the same move done on the
data: when they differ the file is left as it was, and said. Before that, the older shape: `role:
docs`/`register` into `dsm.stores`, `policy:` into `notices` and `approvals`, the sources
`stores.also`, `guard.also` and `links:` name into `source:` entries (those keys go; an id that is
no source here is dropped and said), `dispatch:` into `rules` (`as:` is `wake:`); `role:
reference`, `policy:`'s guard and a top-level `guard:` are dropped and said (the guard is agm's,
`agm help hooks`). Two YAML documents become one, a space with no id gets one, and a source's
skill no source has (`anfs/chorus`) is dropped from `psm.skills`, and said. `-n` prints each
file's diff; `--commit` commits them. A file already in the new shape is left as it is.

**A space governs its own repositories** (anfs-r43pk). A child space inherits everything its
parent space states (and so on up to the root space) and states only what it changes; a space
delegates its child spaces' repositories to them, so the guard's `except` names only its own, by
name. A setting a child space changes freely; a policy (`lib/anfs/policies`: the guard's level,
`anfsd.approvals`) it tightens, never loosens. `wsm validate` says what agm finds wrong in its
block (`agm __section_check`: an `except` naming another space's repository among it) as an
error, and a looser policy than a space above states as a warning: its reader holds to the stricter one (agm's guard in its own cascade; anfsd's
`anfsd.approvals` from `wsm policy ls`, anfs-30w1u). `wsm policy ls [SPEC]` shows each space's
policies as the spaces above it merge them: the value in force, the space that states it, the
space's own, and the tool that reads it.

**One YAML document.** A `space.yml` is one document: `wsm id create` writes the id after a
leading `---`, never before it; `wsm validate` warns about a file of two.

**The schema** (`~/.local/share/anfs/tools/wsm/space.schema.yml`, anfs-18cb) declares the top and wsm's
block once: each field's label (`title`), help (`description`), default, choices (`enum`),
examples and constraints, for `wsm validate` and for the forms that will edit a space (the
terminal's and the ui's: one declaration, two renderings). Every other block's schema is its
package's (`package.yml` `meta: {section: {schema: section.schema.yml}}`, the space-sections contract:
docs/concepts/space-sections.md), which wsm composes into it at `properties.<package>`; a block
whose package is not installed here is a warning, kept. It is JSON Schema (draft 2020-12) in
YAML, the form editors' YAML language servers read (`# yaml-language-server: $schema=<its $id>`),
and wsm reads it with yq: only `type`, `enum`, `pattern`, `minLength`, `properties`,
`additionalProperties: false`, `required`, `items` and a `oneOf` whose branches differ by type are
checked. A key marked `x-wsm-check` is checked by wsm's own reader, which says it in its own words
(the manifest's errors, `wsm.anfs`, `id:`); `deprecated` keys are the ones that went and the old
shape's (each an error naming what to do instead); `x-wsm-blocks` is the blocks' order.
A key the schema does not know is kept and is a warning, never an error. `wsm ls` and `install`
are unchanged: what they refuse is what they refused before.

**What went** (units/machines/08, wsm 0.17: no space used them): `depends:`, `files:`, a
repository's `ref:`; and `links:` (anfs-mtsyn, wsm 0.51: a source in the space is a `source:`
entry; `stores.also` and `guard.also` went with it, read by nothing now). A `space.yml` that still has one is `invalid` in `wsm ls` (the first error
is its note) and `wsm install` says every error and installs nothing; each error says what to do
instead (install each space you need; keep the file in the space, where it is linked; check out
what you want in the clone).

**`pcm.containers` and `pmm.machines`** name what the space works with, as a stack's lists do: a
name or `<org>/<name>`, references only (the resource is pcm's or pmm's, and so is each block's
schema). wsm never starts them: `pcm up` and `pmm up` do; `wsm ls --json` gives them as
`sections.pcm` and `sections.pmm`.

A repository's id is `<space id>/<path>` (`lgat/tech/web/app`). Its path may not leave the space,
lie inside a child space or hold one (`invalid`), so the longest prefix of an id that is a space is
always its space. Two repositories of one `space.yml` may not share a path.

**A `source:` entry** (anfs-mtsyn) is the anfs source of that id (`anfs/kernel`, `anfs/extensions`, or
`anfs` for the organisation's default source), never a clone of the space's: its clone stays where
anfs keeps the sources (`~/.local/share/anfs/sources/<org>/<name>`, a default source's at
`<org>/anfs`), and `install` links the entry's path to it (absolute, so a moved space keeps it). A
source no list has is added (`anfs source create <id> <url>`, the entry's `url:`) and one not cloned is
cloned there (`anfs source pull <id>`) first. Anything else at the path (a clone, a directory, a link
elsewhere) is refused, said, and never moved, `-f` or not. The space depends on the source, never
the reverse: a space moved or reorganised never breaks the tools that run from the source. `wsm ls
<id> --json`'s `links` has each one's state (`ok`, `missing`, `missing src`, `wrong`, `in the
way`, `invalid`); `wsm repo ls` lists it (`source`, `source_dir`; its status the source's, `not
linked` until the link is there), and the other tools count it as one of the space's repositories
(dsm's store, agm's guard, from either path). Its pulls are `anfs source pull`'s; `repo push`
takes it by its id as `repo ls` prints it (`cnfs/technical/anfs`), a spec or `--all` too, and
pushes the source's clone as `anfs source push` does (one command, `lib/anfs/repo.sh`'s; each clone
once), saying so on stderr; `repo show` reads its id, `--new` never writes one there (the source's
own); `remove` takes the link only while it
points at the source, never the clone.

**A source's skill** (`<source>/<name>`, psm's addresses) is linked, never copied: its directory at
`.agents/skills/<name>` and in each installed harness's project folder (`meta.skills.project`,
e.g. `.claude/skills`), so an edit in the source is live. The links point at an absolute place on
this machine, so when the space's directory is inside a git repository wsm lists them in that
repository's `.git/info/exclude`; `remove` takes the links and the lines.

**Every other `psm.skills` entry** goes through the skills CLI (`npx skills`, without `-g`, run in the space's directory),
for the agents ppm installed (packages that declare `meta.agent`). The CLI writes
`.agents/skills/<name>/`, an agent's own directory (`.claude/skills/<name>`) and
`skills-lock.json`; `wsm file adopt` steps around them. A path's skills are copied again on every
install (edits in the source arrive that way); a remote's when missing for an agent. No agent yet
is `waiting` and no skills CLI a warning: neither fails an install, and a space without `psm.skills`
never runs it. A space's skills are its own: a child space's install never installs its parent's.
Installing an agent package (`ppm install`) installs every installed space's skills for it;
removing one unlinks them from it. `remove` takes a space's declared skills first, never one you
added by hand. The CLI is Homebrew's `skills`, which wsm's package declares (never npx).

**`agm.mcp`** (anfs-mszto; agm's since anfs-98gdy) declares the MCP servers the space's agent
sessions get. wsm reads it from agm (`agm mcp list <space> --json`: agm warns about an entry that
is not one of the two shapes and leaves it out; `wsm mcp list` is gone) and knows no harness:
install (and `wsm mcp apply`) hands the list (as JSON, with the space's id) to every installed
harness adapter that has an `mcp` script (`~/.local/lib/wsm.d/<package>/mcp sync <space id>
<dir>`, the list on stdin), which writes it where its harness reads a project's servers
(anfs/claude: the space's `.mcp.json`, merged with the servers already there) and says what it
wrote, which wsm lists in the repository's `.git/info/exclude` as it does a source skill's links.
A token is never in the file: a server's `headers:` command prints it when the harness asks. A
space with no id gets none; `remove` (and a space.yml with no `agm.mcp`) hands the adapter an
empty list, which takes the space's out.

Install never pulls: what is checked out is yours. Re-running it is how a space picks up files
and repositories added since, and drops the links to files the source no longer has.

## Instances

What an organisation runs and keeps a record of (its fleet, its deployments, its people) is
**instances**, kept apart from the definitions in its sources and from the organisation itself in
its `.anfs` (anfs-mh1cm; anfs-imyze). A repository entry with `instances: true` holds them: each
package's in its directory at the repository's top, laid out as in `.anfs` (`fleet/`,
`deployments/`, `people/<handle>/`), the directory there being the declaration. Only a flagged
repository is looked in, so a code repository's own `deployments/` is never read as the
organisation's; no space's name means anything.

A package declares its directory in its `package.yml`, with the default holder when it has one
(wsm reads the installed packages' declarations and names none of them):

```yaml
meta:
  instances:
    - {directory: people, holder: .anfs}   # hrm; holder: the organisation's .anfs when none has it
```

`wsm repo find <directory>` answers every tool the same way. A read: every flagged repository of
the organisation installed here with the directory (`--space S` narrows it to S's subtree; none:
the active space's organisation), the union, and the default holder when it has it. A write
(`--write`): the nearest flagged repository up the space tree from S (none: the active space)
that has it, else the organisation's only one that has it, else the package's default holder,
else none, and the tool asks for its own `--repository` (the first write names its place; making
the directory there declares it). Several may hold one directory, a department's or a region's:
at most one a space (`wsm validate` warns at two, and a write there is refused as ambiguous). Who
sees what is git's access to each repository. `wsm repo list --instances` shows each flagged
repository and the directories it holds, looked at.

The organisation (`organization.yml`) and its spaces (`spaces/`) are its `.anfs`'s alone: `wsm
validate` refuses either at the top of any other repository of a space cloned here.

## How it is kept

- **Linked, as ppm links packages** (`lib/anfs/link.sh`), but **absolute**: one link per file to
  the source's canonical file (`_ANFS_LINK_ABSOLUTE`), so a clone never lands in the source and a
  space moved to another depth (`rws` -> `rws/technical`) keeps its links; install rewrites a
  relative one, an absolute one already right stays. Its skills' links are absolute too, and a
  `source:` entry's link is the source's directory. Every file is linked,
  `README.*`, `LICENSE.*` and `.gitignore` included; only `.DS_Store` is not. Anything already in
  the way fails that space before anything is linked, every file named. **`-f` moves it aside**,
  to `$ANFS_WSM_STATE_HOME/backup/<source>/<path>` (`.1`, `.2` when taken), and links; nothing puts it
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
  leaves empty. Clones, your own files and a child space's links keep a directory alive. `implode`
  also deletes `$ANFS_WSM_STATE_HOME`, the backups included.

**Exit codes.** `0` success, `1` not found or failed, `2` ambiguous, `64` usage, `69` yq or git
missing, `73` already exists.

## Tests

```sh
bats packages/wsm/tests/
```

The suite runs the script straight out of the package with `HOME` and the XDG dirs (so the
spaces' home) in a temporary directory, and clones over `file://` from bare repos it makes; no
network.

`bench/run` is wsm's benchmark set for `vrm perf <release> --now` and the release's perf step (core's
`lib/anfs/bench.sh`): `wsm ls`, timed by its own `--time`, on an organisation of 10 and 100
installed spaces in a HOME of the fixture's own (dev tooling, never installed).
