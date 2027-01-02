# psm — personal skills manager

Agent skills for every AI agent on the machine, from your sources or from the skills CLI, with a
record of who asked for each one.

A **skill** is a directory with a `SKILL.md`: instructions an agent follows with judgment (a
tool is what must always happen the same way). psm installs skills at the user scope, for every
harness installed (Claude Code, OpenCode, pi, ...), and keeps one record of them, so a skill
comes off the machine only once nobody asks for it any more. A space's own skills are wsm's
(below).

```bash
psm install anfs/pmm-images      # a source's skill: linked, live
psm install obra/superpowers     # every skill of a repo, through the skills CLI
psm list                         # SKILL STATUS HOW BY
psm remove anfs/pmm-images
```

## Addresses

What `install` and `remove` take (`psm help addresses`):

| Address | What it is |
| --- | --- |
| `anfs/pmm-images` | a source's skill (`skills/pmm-images/SKILL.md` in a source of the organisation `anfs`): linked, live |
| `pmm-images` | the highest-priority source's skill of that name (the same name in a lower source is *shadowed*: `psm list --all`) |
| `anfs/` | every skill of a source (asks first) |
| `owner/repo` | every skill of a repository, through the skills CLI |
| `owner/repo:<skill>` | one of them; a source's skill of that name wins |
| `git@host:o/r[:skill]` | a repository by URL, through the skills CLI |

**A source's skill is live.** It is installed as a link to its directory in the source's
checkout: `~/.agents/skills/<name>`, and `<folder>/<name>` in each harness's own skills folder.
An edit to it in the source is in every agent at once, a file added to it too. Live means the
checkout's branch: change a skill in a worktree, and it changes everywhere when the branch is
merged (`psm help live`).

**Every other address is the skills CLI's** (Homebrew's `skills` formula, which psm's package
installs), which copies the skill into `~/.agents/skills` and links it for each agent it finds.
An address whose repository is one of your sources is that source's skill instead, linked, not
copied: your sources always win over a copy.

## Who asks

A skill stays as long as someone asks for it (`psm help records`):

| Who asks | Where it is said | What runs |
| --- | --- | --- |
| You, on every machine | a stack in your own source lists it (`stack.yml`'s `skills:`) | `stm install <stack>` installs it, recorded as `stack:<source>/<stack>`; `stm remove` lets go |
| You, on this machine | nothing but the record | `psm install <address>`, recorded as `manual`; `psm remove <address>` |
| A space | its `space.yml`'s `psm:` block: addresses and selectors (`anfs/ --audience user`) | wsm installs it in the space's directory, not in psm's record; with what each requires and the umbrella `anfs`, unless you have them here |
| A skill that needs it | the other skill's `skill.yml` `requires:` | installed with it, recorded as `skill:<its address>`; goes when that skill goes |

```yaml
# <your source>/stacks/me/stack.yml
version: 0.1.0
description: My agent skills
skills:
  - anfs/pmm-images                     # a source's skill: linked, live
  - mattpocock/skills:grill-with-docs   # the skills CLI's, one skill
  - obra/superpowers                    # the skills CLI's, every skill of the repo
```

`psm remove` drops one claim (`--by <claim>`, else `manual`) and takes the skill away only when
none is left: `keep <address>: still asked for by stack:...` says why it stayed.

The record is `~/.local/state/anfs/tools/psm/skills.yml`: each skill's address (and the addresses it was
asked for by), how it is installed (`link` or `npx`), the source's commit or the CLI's version,
who asked, and when.

## What a skill needs: skill.yml

Beside a source's `SKILL.md` (what the harnesses read), a `skill.yml` says what anfs knows of the
skill ([skill.schema.yml](skill.schema.yml)):

```yaml
# <source>/skills/grill-with-docs/skill.yml
kind: derived                 # original (ours alone), derived (ours, made from another's), adopted (another's as it is)
version: 0.1.0
upstream: {repo: mattpocock/skills, path: skills/grill-with-docs, commit: 1a2b3c4}   # derived and adopted
harnesses: [<agent id>]      # the harnesses it is written for (meta.agent ids); left out, every one
requires: [anfs, grilling]    # the skills it needs
```

`psm install` installs what a skill requires first, recursively, each recorded as asked for by
the skill that needs it (`skill:<address>`), so `psm remove` takes a requirement away with the
last skill that needed it. A name or `<org>/<name>` is found in the requiring skill's
organisation or a lower-priority one, as every dependency is; `owner/repo:<skill>` is the skills
CLI's (installed, not read further). A cycle, or a requirement no source has, refuses the install
before anything changes. A skill.yml is live like the rest of the skill: `psm apply` installs what
one requires now and lets go of what it no longer does. `psm show` gives a skill's `kind` and
`requires`; `psm validate` checks every source's skill.yml against the schema, an upstream for a
derived or adopted skill, and that its requires resolve with no cycle.

## The state: psm list

`psm list` (`ls`, `status`) shows `SKILL STATUS HOW BY`; `--json` adds each skill's name, path,
the addresses it was asked for by and its commit. `--all` adds every source's skill not
installed, and the shadowed ones. Inside an organisation's folder the list is that
organisation's skills only (one line on stderr says so); `--all` lists every organisation's.

| Status | Means | What fixes it |
| --- | --- | --- |
| `ok` | in place for every harness | |
| `partial` | a harness's folder lacks it | `psm apply` |
| `missing` | its link is gone | `psm apply` |
| `replaced` | something else is at `~/.agents/skills/<name>` (a skills CLI copy over the link) | `psm install <address>` puts the link back |
| `moved` | its skill is somewhere else now (another source, another path) | `psm apply` links the new place and records it |
| `missing src` | no source has it any more | `psm prune` |
| `waiting` | a skills CLI skill with no agent installed yet | installing a harness |

`psm show <skill>` is one skill: its record, each place it is linked and the link's state, and
its `SKILL.md`.

## Commands

| Command | Does |
| --- | --- |
| `install <address>...` (`add`) | install skills and record who asked (`--by <claim>`, else `manual`) |
| `list` (`ls`, `status`) | every recorded skill and its status |
| `show <skill>` | one recorded skill (by its address, an address it was asked for by, or its name) |
| `search <word>...` | skills.sh's skills for the words, `SKILL INSTALLS AUDIT` (below) |
| `remove <address>...` (`rm`) | let go of a claim; the skill goes once nobody asks for it |
| `sync` | put every recorded skill in place for every harness installed now |
| `update` (`set`) | update the skills CLI's skills, then sync |
| `prune` | remove the skills CLI's skills nobody recorded, and links whose skill no source has |
| `agent list`, `agent remove <id>` | the agents skills are installed for; take psm's links out of one |
| `implode` | remove every skill, psm's config and its record |
| `section` | psm's block of a new space's `space.yml` (wsm create asks it) |
| `validate` | check every source's skill (its skill.yml, its requires), psm's settings and what it put in place |

`-n` (`--dry-run`) on `install`, `remove`, `sync`, `update`, `prune` and `agent remove` prints the
plan, each link made or taken away and each record entry, and changes nothing. `prune`, `agent
remove` and an install of a whole source ask first; `-y` does not.

When something is in the way of a link (a copy of the skill made before psm, at
`~/.claude/skills/<name>`), psm moves it aside to `~/.local/state/anfs/tools/psm/backup/<time>/` only when
every file in it is a version of the source's own; anything else stays where it is, and the
install fails naming the file.

## Finding skills: psm search

`psm search <word>...` asks skills.sh's search for the words (`https://skills.sh/api/search?q=`,
what the skills CLI's `find` asks; one anonymous request, no npx, nothing of who asks) and lists
`SKILL INSTALLS AUDIT`, the most installed first; `SKILL` is the address `psm install` takes
(`owner/repo:<skill>`). Each row is kept in this machine's feeds database (`anfs path show feeds`),
in the table `skills_sh`, by the schema `anfs/skill-listing`, with when it was fetched (skills.sh's
terms encourage caching results). `--owner <o>` asks for one GitHub owner's repositories;
`--audit` asks for each row's audits too (`/api/v1/skills/audit/<source>/<skill>`, one request a
row, one at a time, stopping at a 429; audits asked within the day are not asked again): `AUDIT`
is the worst verdict and how many auditors gave it (`fail 1/5`), `none` when none listed it.
`--cached` reads the table alone, offline. `--json` adds name, source, skill_id, id, duplicate,
fetched_at, audited_at and audits. Over RPC: `psm.skill.search`, a read.

skills.sh's whole catalog is not a feed: its listing needs a Vercel token, and its robots.txt
keeps crawlers off `/api/`, so the table holds what searches brought (herring, anfs-bk802).

## Harnesses

A harness is a package with `meta.agent`: its ids for the skills CLI, and the folders it reads
skills from (`psm help harnesses`):

```yaml
meta:
  agent: {claude-code: Claude Code}   # the CLI's id: the name its list shows
  skills:
    user: ~/.claude/skills            # where psm links a source's skills too
    project: .claude/skills           # in a project (a space's directory)
```

So a new harness needs no change to psm. A harness that reads the shared `~/.agents/skills`
itself (OpenCode, pi) gets no second link. When a harness package is installed, psm syncs every
skill into its folder; when one is removed, psm takes its links out.

## A space's skills

A space's `space.yml` lists the skills its agents get in its `psm:` block; wsm installs them into
the space's directory, and into each child space that inherits them:

```yaml
psm:
  skills: [anfs/dsm, anfs/agm]
  inherit: true      # the skills of the spaces above too (the default)
```

See [wsm's README](../wsm/README.md#skills-down-the-spaces).

## Not built

- A package that brings its own skills: not wanted (anfs-fk39q). A package names its skill
  (`meta.skill`) for `anfs tool validate`; a space's `psm.skills` installs it.
- A skills CLI copy of a whole repository cannot be checked beforehand for names one of your
  sources has: if it brings one, the copy replaces the link and `psm list` says `replaced`;
  `psm install <source>/<name>` puts the link back.

## Files

| Path | What |
| --- | --- |
| `~/.agents/skills/<name>` | every skill, the shared place |
| `<harness folder>/<name>` | a source's skill, linked for a harness (`~/.claude/skills/<name>`) |
| `~/.local/state/anfs/tools/psm/skills.yml` | the record |
| `~/.local/state/anfs/tools/psm/backup/` | what was moved out of a link's way |

Developers: [AGENTS.md](AGENTS.md) holds how psm works inside, and what the skills CLI does that
its own documentation does not say.
