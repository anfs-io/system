# psm — Personal Skills Manager

Installs agent skills at the user scope and records each install. `psm help` documents the
commands; this file covers what the code and the usage text can't. The model is plan
`resources/03-skills` (anfs-dev docs), decided 2026-12-14.

The engine is `lib/anfs/skill.sh` (anfs/core): addresses, live links, agent detection, the
skills CLI with a scope. Its type-free parts (addresses, links from sources, the install
record and `--by`) are `lib/anfs/resource.sh`, the resource standard's library (core AGENTS.md,
"Resources: the standard"), with the type `skills`; psm's `_rec_*` are thin calls into it. psm runs it at the user scope (`$HOME`, `-g`); wsm runs it with a
space's directory (core AGENTS.md "wsm: spaces"). The CLI is Homebrew's `skills` formula, which
psm's and wsm's package.yml declare (`brew: [skills]`), called directly, never through npx: its
version is the formula's, moved only by an upgrade (`ppm upgrade`), not asked of the npm registry
on every call (anfs-etut4).

## Two origins, one address

- **A source's skill is live.** `<source>/<name>` (`skills/<name>/SKILL.md` in any anfs source)
  is installed as a link to its directory in the source checkout, never through npx:
  `~/.agents/skills/<name>`, plus `<folder>/<name>` in each installed harness's declared skills
  folder. Editing it in the source changes every install at once, a file added to it included
  (the one-link rule of `links: [<dir>/]`, core AGENTS.md "Linking"). Links are relative
  (`lib/anfs/link.sh`'s `anfs_link_one`).
- **Every other address is npx's**: `owner/repo` (every skill: `-s '*'`), `owner/repo:<skill>`,
  a URL (`git@host:o/r[:skill]`), added with `npx skills add -g` for the detected agents.
- **psm intercepts**: an npx address whose repo is a source's (its URL in the source lists,
  GitHub forms compared as `owner/repo`) is that source's skill, and `:<skill>` naming a skill a
  source has is that source's (the source wins over npx). A source named as a whole repo
  (`org/top` for the source `top`) is refused: name its skills.
- A bare name is the highest-priority source's skill; the same name in a lower source is
  `shadowed` (`psm ls --all`) and said at install. `<source>/` is every skill of a source (asks).
- No local skills directory: a skill is developed in a source, as a package is. `~/.config/anfs/tools/psm/
  *.yml` configs and the `repo` commands are gone; a config still there is said (not read) on
  `ls`/`sync`; `example.yml` is the migration note.

## Who asks sets the scope

| Who asks | Declared in | psm |
| --- | --- | --- |
| The person, everywhere | a stack in their user source (`stack.yml` `skills:`) | `stm install` runs `psm install -y --by stack:<source>/<stack>`; `stm remove` runs `psm remove -y --by stack:<source>/<stack>` |
| By hand, this machine | nothing: the record only | `psm install <addr>`, `psm rm <addr>` |
| A space | `space.yml` `psm.skills`: addresses and selectors (`anfs/ --audience user`) | wsm's, in the space's directory; not in psm's record. `psm __space` reads the entries for wsm: a selector as `psm list --all` selects, what each requires, the umbrella `anfs`, each unless the user scope has it |
| Every space | nothing: the umbrella `anfs` | `psm __space` adds it at the root space's place |
| A skill that needs it | the other skill's `skill.yml` `requires:` | `psm install` (and `apply`) installs it, claimed `skill:<the requiring skill's address>`; `remove` lets go of the claim when that skill goes; in a space (`__space`), linked unless the user scope has it |
| A package | nothing: it names its skill (`meta.skill`) for `anfs tool validate`, never installs it | |

## skill.yml and requires

A source's skill may hold a `skill.yml` beside its SKILL.md (anfs-euh1y's first step, built by
anfs-fk39q): `kind` (original, derived, adopted), `version`, `upstream` (repo, path, commit),
`harnesses`, `requires`; its schema is `skill.schema.yml` in this package, found beside the
command (`_psm_pkg_dir`: its links followed), read by `lib/anfs/schema.sh`.

- **The walk** (`_req_walk`): depth first from each source skill install names, its requires
  resolved by `_req_one`: a name or `<org>/<name>` of an organisation with skills by resolve.sh's
  dependency rule (`anfs_find_into skills <spec> <idx> <idx>`: the requiring skill's
  organisation, any of its sources, or a lower-priority one), anything else by
  `anfs_skill_parse` (the skills CLI's, a leaf). A requirement on the current path is a cycle
  (`a -> b -> a`), one nothing has (or only a higher organisation has) is said; either refuses the
  install before anything is linked. REQ_ORDER is the install order, REQ_BY who requires each.
- **The claim** is `skill:<address>` (PSM_REQ_CLAIM), one per requiring skill, stored like any
  `--by` label. psm makes it itself, so it reads it: `remove` (and `prune`'s dead entries), once
  an entry is gone, unclaims `skill:<it>` on every entry (`_req_release`), and one nobody asks for
  goes, recursively. `remove -n` says it with the entries it takes counted gone (REQ_GONE).
- **apply** (`_req_apply`, after the links): walks every recorded source skill as it is now; a
  requirement not claimed for a skill is installed (when not recorded) and claimed; a `skill:<x>`
  claim whose `<x>` is not recorded or no longer requires it is let go (`release`). A walk that
  fails lets nothing go (what it required is unknown); a recorded skill no source has keeps its
  claims (prune's).
- A space's skills (wsm) do not read requires yet: anfs-fk39q's question.

**The record** is `$ANFS_PSM_STATE_HOME/skills.yml` (plan resources/05-records): one entry per
canonical address, `{address, asked: [the addresses it was asked for by], name, how: link|npx,
scope: user, dir (link: where it was last linked from) or repo (npx), ref (link: the source's
short commit) or version (npx: its folder hash in npx's `~/.agents/.skill-lock.json`, when
there), by: [manual, stack:<source>/<stack>], installed_at}`. `by` holds `manual` and the opaque
labels callers pass with `--by` (lib/anfs/record.sh; psm never reads anything into one; a `hand`,
manual's name before 2026-12-14, is read and written back as `manual`; a bare `stack`, psm 0.2's,
is dropped by anfs's one-time migration, `psm remove --by stack`). `remove` drops one claim
(`--by <claim>`, else `manual`) and takes
the skill away only once nobody asks (`keep   <addr>: still asked for by stack:anfs/system`); it
finds an entry by its address, any address in `asked`, or its name.
Writes are whole and atomic, under a run lock (`$ANFS_PSM_STATE_HOME/run.lock`: install, remove, sync,
update, prune, implode, agents remove; 75 when another run holds it). npx's lock file knows
nothing of the links, and `npx skills update` leaves them alone, as intended.

- `psm ls` (`status` is an alias): `SKILL STATUS HOW BY` (`--json` adds `name`, `path`, `asked`,
  `ref`). STATUS for a link: `ok`, `partial` (a harness folder lacks it), `missing`, `replaced`
  (something else at `~/.agents/skills/<name>`: `npx skills add` run by hand over it), `moved`
  (its directory is elsewhere now: its address resolves to another place, or only its name does,
  in another source; `psm apply` unlinks the old place, records the new address, keeping the old
  in `asked` and every claim, and links it), `missing src` (no source has it); for npx: `anfs_skill_status`'s, `waiting` (no agent yet), `unknown` (no
  npx). `--all` adds every source's skill not recorded (status null) and the shadowed ones.
  `anfs` reads `skill` and `status` (`ok`, `partial` count as installed).
- `psm install <addr>` again puts a `replaced` link back: an npx copy of that name at the shared
  place is removed through npx first (`anfs_skill_remove -g`, scoped). A plain directory of the
  name in the shared place or a harness folder (`~/.claude/skills/<name>`, from before psm) that is
  a copy of the source's skill (a SKILL.md, and every file byte for byte one of the versions of
  that path in the source's git history or as it is now) is moved to
  `$ANFS_PSM_STATE_HOME/backup/<time>/<its path under ~>`, said (`backup ...`). Anything else in the way
  stays and fails (`in the way of <addr>: ...`, with the file that is not the source's). A dangling
  link there is replaced.
- `psm apply` puts every recorded skill in place for what is installed now (ppm's callback runs it
  when an agent package comes); `update` is `npx skills update -g` (when anything is npx's), then
  sync; `prune` removes npx skills nobody recorded (`unrecorded`) and links whose skill no source has
  (`dead`: neither its address nor its name resolves, so not a `moved` one, which sync re-links):
  the entry goes whole, every claim with it, and its links in `~/.agents/skills` and each
  harness's folder (the ones into its recorded directory). It asks (`-y` does not); `-n` only
  says (decided 2026-12-14, plan resources/05-records open question 5).
- `psm agent rm <id>` unlinks psm's links from the folder that agent's package declares (unless
  it is the shared `~/.agents/skills` or an installed harness still declares it), then npx's.
  It asks once, after its plan (`-y` does not); ppm's callback passes `-y` (the package's remove
  was the question).
- `-n` (`--dry-run`) on install, remove, sync, update, prune and agent rm prints the plan and
  changes nothing (no run lock, no skills CLI call but its `list`): each link made or unlinked,
  each backup, each `skills add`/`remove`/`update` line as it would run, each record entry;
  without `-y` the plan comes before the question (install asks only for a whole `<source>/`).

## Harness folders

npx puts a skill in `~/.agents/skills/<name>` and links it into each agent's own folder. For a
linked skill psm does both itself, from a declaration beside `meta.agent` in the harness's
package, so a new harness changes no psm code (as for the adapters, stack AGENTS.md "Harness
adapters"):

```yaml
meta:
  agent: {claude-code: Claude Code}   # the skills CLI's id: the name `list --json` shows for it
  skills:
    user: ~/.claude/skills      # one path or a list; ~ or relative to HOME
    project: .claude/skills     # relative to a project (a space's directory)
```

`meta.agent` is a map, one entry per id (anfs/antigravity has two); one id or a list of them is
ids with no display name, whose skills `sync` always re-adds. A harness whose `project` is the
shared `.agents/skills` (opencode, pi) reads the CLI's copy itself, which counts as installed for
it (`anfs_skill_universal`).

`anfs_skill_folders <user|project>` reads them from the installed packages (ppm's trackers).
A folder that is the shared one (pi and opencode read `.agents/skills` themselves), or a link to
it (a person's `~/.claude/skills -> ~/.agents/skills`), gets no second link: places are compared
canonical. What each harness reads, checked 2026-12-14:

- **Claude Code**: `~/.claude/skills/<name>/SKILL.md` and `<project>/.claude/skills` (from the
  start directory up to the repository root). It follows a linked skills folder (on the person's
  machine `~/.claude/skills` is a link to `~/.agents/skills`, and those skills load); a per-skill
  link is what npx itself makes for it in a project (`.claude/skills/<name> ->
  ../../.agents/skills/<name>`).
- **pi**: `~/.pi/agent/skills`, `~/.agents/skills`, `.pi/skills` and `.agents/skills` (cwd up to
  the repository root); it follows symlinked skill directories and dedupes by canonical path
  (pi's docs/skills.md and CHANGELOG).
- **OpenCode**: its config discovery reads `~/.claude` and `~/.agents` and, from the cwd up,
  `.claude`, `.agents` and `.opencode` (strings of the 2.5.1 binary), resolving real paths.

## Live means the checkout's branch

A linked skill is whatever branch its source's main checkout is on, in every session, as for a
stowed package. Work is done in worktrees (agm's guard: a job's worktrees, `agm job`): a skill changes everywhere when its branch
is merged into the checkout, not before. A source checked out on a feature branch serves that
branch's skills to every agent on this machine.

## What the skills CLI actually does

Found by experiment against `skills@latest` on 2026-09-15, none of it
documented upstream. Re-check it if the CLI changes.

- **Symlinked skill directories are invisible to it.** A hub of
  `hello -> …/pkg/hello` links yields `No skills found`; it filters directory
  entries without following links. So psm's links in `~/.agents/skills` are
  not in `skills list -g`, and npx neither updates nor prunes them.
- **Symlinked *files* are followed.** A real `<name>/` holding a symlinked
  `SKILL.md` is found, and supporting files (`references/`, …) are copied
  through dereferenced. This is why the old stowed hub worked: ppm stows with
  `--no-folding`, so skill directories are real and only their files are links.
- **It copies, it does not link back to the source.** Editing a copied skill
  changes nothing until it is copied again: why a source's skill is now linked
  by psm itself, never given to npx.
- **`skills list --json` reports `source: none` for anything installed from a
  local path** (remote skills carry `owner/repo`). prune keeps what a recorded
  `owner/repo` (every skill) installed by that source.
- **Agents are named two ways**: display name in `list --json` ("Claude Code"),
  id on the command line (`claude-code`). The harness package's `meta.agent`
  maps them (`_agent_display`, lib/anfs/skill.sh's `anfs_skill_display`), 1 for
  an id it doesn't name, so an unmapped agent gets re-added rather than wrongly
  skipped.
- **`remove -a <id>` unlinks from that agent only** and leaves the skill for the
  others (checked 2026-09-25). `-a` is variadic: it takes every argument after
  it as an agent, so skill names go first — `remove hello -g -y -a claude-code`,
  never `remove -g -y -a claude-code hello` ("Invalid agents: hello").
- **Universal agents (OpenCode, and whatever else `add` reports as
  `universal:`) have nothing to unlink.** They read `~/.agents/skills`, the
  canonical copy, directly. `remove -a opencode` reports success and keeps the
  copy, so they go on listing every skill. `psm agent rm` notes it rather
  than treating it as a failure.

### With a project scope (no `-g`)

Checked 2026-10-21 against `skills@1.7.4` in a scratch directory with no git
and no `package.json`, a temp `HOME` (what wsm does in a space's directory):

- **The scope is the current directory**, no project marker needed.
  `add <path> -y -a claude-code opencode` writes `./.agents/skills/<name>/`
  (the copy), `./.claude/skills/<name> -> ../../.agents/skills/<name>` for the
  non-universal agent, and `./skills-lock.json` (`version`,
  `skills.<name>.{source, sourceType, computedHash}`; the source relative to the
  canonical cwd even when given absolute). **With only non-universal agents**
  (`-a claude-code`) there is no `.agents`: the copy is `./.claude/skills/<name>/`.
- `list --json` answers for the cwd only (`[]` from a subdirectory). Rows carry
  `name`, `path`, `scope: project`, `agents` and, for a local source, its
  absolute path (the global scope says `source: none`). **Pi is not listed**
  for a skill installed for it (OpenCode, the other universal agent, is), so
  `anfs_skill_has` counts a universal agent (its package's `meta.skills.project`
  is `.agents/skills`: pi's, opencode's) as installed when the copy is there.
- **`remove <name> -y` without `-a` sweeps every agent's project directory**,
  and three of them are not hidden: `skills/<name>`, `data/skills/<name>`,
  `agent/skills/<name>` (the CLI's agent table). In a space, `skills/<name>` is
  as likely as not the space's own files or the user's: a test removed a user's
  `skills/hello/SKILL.md`. So wsm never removes without `-a` (the agents the skill
  is on), and deletes itself what that leaves for universal agents: the
  `.agents/skills/<name>` copy and its `skills-lock.json` entry. The CLI also
  lists a skill as installed for AstrBot when a `data/skills/<name>` of the
  user's exists.
- **The global scope sweeps too** (checked by the orchestrator and again here, 1.7.4, temp
  `HOME`): `remove -g -y foo` deleted a user's own `~/agent/skills/foo/` (it left `~/skills` and
  `~/data/skills`). So every remove psm makes (`remove`, `prune`, `implode`; `agents rm` already
  did) goes through `anfs_skill_remove -g`: `-a` for the agents `list` puts the skill on, then the
  `~/.agents/skills/<name>` copy and the `~/.agents/.skill-lock.json` entry go if the CLI kept
  them. A skill not installed is skipped; one only on agents with no known id stays, with a
  warning. **Never call `skills remove` without `-a`, in any scope.**
- `remove -a <agent>` removes that agent's link or copy only; a full remove
  leaves empty `.agents/skills`, `.claude/skills` and a `skills-lock.json` with
  `"skills": {}`, which wsm tidies (`rmdir`, and the lock deleted when empty).
- Inside an agent session it prints `Agent detected — installing
  non-interactively`.

### Claude Code and project skills in parent directories

From Claude Code's documentation (code.claude.com/docs/en/skills, read
2026-10-21): "Claude Code loads project skills from `.claude/skills/` in the
directory where you start it and in every parent directory up to the
repository root, so starting in `packages/frontend/` still picks up skills
defined at the root." Skills in a `.claude/skills/` below the start directory
load lazily, the first time Claude reads or edits a file there. In a linked git
worktree the walk stops at the worktree root. The page does not say what the
walk does outside any git repository (where a space's directory under
`~/spaces` usually is), and does not mention `.agents/skills`.

So: started in a child space that is not in a repository, whether a parent
space's `.claude/skills` loads is undocumented; started inside a clone in a
space (a repository), the walk stops at the clone's root and the space's own
skills above it are not loaded from there. Nothing is built for either (unit
decision 16): a space's skills are its own.

## Reacting to agent packages

`post_install` registers `psm_ppm_changed` with ppm
(`anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" psm_ppm_changed`), which ppm
calls after every install/remove run with the event and the packages involved:

- `package.installed`: `psm apply` when psm itself or any `meta.agent` package is
  in the run (links into the new harness's folder, npx adds for the new agent).
- `package.removed`: `psm agent rm <id>` for each removed package's `meta.agent` ids,
  unless another installed package still declares the id. A removed package whose `package.yml`
  is gone (its source dropped it) declares nothing readable: the callback compares the ids it
  recorded last (`$ANFS_PSM_STATE_HOME/agents`, the installed packages' ids, written by each callback
  that reads them: an install run with an agent package, every remove run) with those declared
  now, and says (a note, no unlink) only an agent left without a package. A gone package that
  never declared an agent says nothing.

## Command surface

- `install` (alias `add`), `list` (aliases `ls`, `status`), `show`, `remove`, `sync`, `update`,
  `prune`, `agents list|remove`, `implode`. `show <skill>` is one recorded skill (its address, an
  address it was asked for by, or its name): `list`'s keys, `links[path,state]` (each place
  `anfs_skill_places` gives, the link's `anfs_link_src_state`; an npx skill's: there or not) and
  `skill_md`, the SKILL.md as written (anfs-ui's skill page reads it through the toolkit API). `path` is plumbing for the `psm cd` function in
  `sh/20-tools/psm.sh` (the config directory, where `example.yml` is), kept out of the usage and
  the completion.
- `list` follows the directory (`ANFS_SCOPE=directory`, anfs.env; lib/anfs/scope.sh): inside an
  organisation's folder only the linked skills of that organisation's sources (`<org>/<name>`;
  an npx skill is no organisation's), with one line on stderr; `-a`/`--all` (which also adds
  every source's skill, recorded or not) lists every organisation's. psm never reads a claim
  (`space:<id>`) to decide: the address's organisation is the scope.
- Commands name other commands in their output ("psm prune", "psm install <addr>"), so renaming
  one means grepping the strings, not just the dispatch.
- The record is edited with yq building each entry whole (resource.sh's `anfs_res_rec_put`): in yq 4.52 an assignment inside an
  array constructor (`[$x | .a = 1]`) yields the input unchanged, so no `|=` there.

## Deliberately not built

- Package-installed skills: dropped (anfs-fk39q, the person 2026-12-30): a package names its
  skill for the validator; a space's `psm.skills` installs it.
- `psm adopt <addr> <source>` (an npx skill copied into a source): optional in the plan.
- An npx `owner/repo` (every skill) cannot be checked ahead for names a source has: if it brings
  one, npx replaces the link and `psm ls` says `replaced`; `psm install <source>/<name>` puts it
  back.
