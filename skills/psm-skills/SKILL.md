---
name: psm-skills
description: Write or change an agent skill in an anfs source (skills/<name>/ with its SKILL.md, its skill.yml and its references), and say how it reaches agents - a space's psm.skills (addresses and selectors, anfs/ --audience user), the umbrella every space has, a skill's requires, the person's user scope; a tool's package names it (meta.skill) - with psm install, list, show and validate. Use when asked to write, adopt or derive a skill, to give a tool its skill, to make psm validate pass, when a skill does not load in a session, or when asked "should this be a skill or a tool?" (the anfs-tool skill answers that); not for installing a skill by hand once (psm install) nor for a space's skills block (wsm-spaces).
---

# Skills: writing one, and how it reaches agents

A skill is instructions an agent follows with judgement; a tool is what must happen the same way
(the `anfs-tool` skill says which). In anfs a skill is a resource of the kind `skills`, kept by
psm: a folder `skills/<name>/` in a source, linked whole and live into `~/.agents/skills` and each
harness's folder, so an edit there is in every agent at once (on the source checkout's branch).

## Before writing one

Search first (the `anfs` skill's rule): `psm ls --all` (every source's skills, installed or not),
`anfs catalog list skills`, and the skills CLI's for outside ones. A skill that exists elsewhere is
adopted (taken as it is) or derived (ours, made from it), never copied without saying so.

## The folder

```
skills/<name>/
  SKILL.md        what the harnesses read: front matter, then the instructions
  skill.yml       what anfs knows of it (psm's packages/psm/skill.schema.yml)
  references/     longer material SKILL.md points to, read only when needed (optional)
  scripts/        helpers it runs (optional; deterministic work is a tool's, not a script's)
```

**SKILL.md**: front matter `name:` (the folder's name) and `description:` (one line, under 1024
characters), then the body. The description is what an agent sees before loading it: say what it
covers, then "Use when ..." with the words a person would use, then "not for ..." to keep it off
its neighbours' ground. The body: the rules that need judgement, the commands to run (only real
ones: check each with `<tool> <command> -h`), a few short examples. Keep it under ~150 lines;
detail goes to `references/`. Use the glossaries' words (kernel `docs/concepts/glossary.md`,
the store's `GLOSSARY.md`).

**skill.yml**:

```yaml
kind: original           # original (ours alone), derived (ours, made from another's), adopted (another's as it is)
version: 0.1.0
upstream: {repo: mattpocock/skills, path: skills/grilling, commit: 1a2b3c4}   # derived and adopted only
harnesses: [<agent id>]  # the harnesses it is written for; left out, every one
requires: [anfs]         # the skills it needs: every skill requires the umbrella, anfs
```

`requires:` is installed with the skill, first and recursively, each claimed for the skill that
needs it (`skill:<address>`), and taken away with the last skill that needed it. A name or
`<org>/<name>` is found in the skill's own organisation or a lower-priority one; an outside one is
`owner/repo:<skill>`. A cycle, or a requirement no source has, refuses the install. Name only what
the skill says to load with it (orient requires dsm), never a loop (two skills may name each
other in prose; only one of them requires the other).

## How it reaches agents: who asks

A skill is installed because someone asks; it goes when nobody does (`psm ls`'s BY).

| Who asks | Where | Scope |
| --- | --- | --- |
| Every space | nothing to state: the umbrella `anfs` (wsm links it, through psm) | the space and the spaces below it |
| A space | its `space.yml` `psm.skills`: addresses and selectors (wsm installs them in the space's directory) | that space and the spaces below it (`psm.inherit`) |
| A skill | its `skill.yml` `requires:` | wherever the skill is; in a space, unless the user scope has it |
| The person | `psm install <address>`, or a stack in their own source (`stack.yml` `skills:`) | the user scope: every session on the host |

- **The user scope is the person's**: what they choose (their own skills), never anfs's tool
  skills by default. A space states the skills its agents need, and gets the umbrella anyway.
- **A space selects as psm list does** (anfs-2fev4): an entry of `psm.skills` is an address
  (`anfs/dsm`, `owner/repo:<skill>`) or a selector, `<org>/`, a glob, a `!<glob>`, and any of
  the list's filters, a `skill.yml` field among them: `anfs/ --audience user` (every anfs skill
  for working in a space), `anfs/ --audience developer` (for building on anfs), `anfs/pim-*`.
  `psm ls --all <selector>` shows what one selects. A skill the user scope has is left to it.
- **A tool names its skill; it never installs it**: `meta.skill: <name>` in its package.yml (or
  `meta.no_skill: "<why none>"`: its `--help` is enough), for `anfs tool validate`'s `skill` row.
  A resource kind names the skill that teaches writing it: `meta.kinds[].skill`.
- **A space's own**: a discipline (ux-design, ruby-ui), a workflow of that space (bug-fix), a
  third party's.

## Checking

```bash
psm validate                    # every source's skill: skill.yml, upstream, requires
psm validate <org>/<name>       # one; or its directory
psm install -n <org>/<name>     # the plan: each link, each requirement, each record
psm show <name>                 # its record, links, kind, requires, SKILL.md
psm ls                          # SKILL STATUS HOW BY: ok, partial, missing, replaced, moved
```

A skill that does not load in a session: in a space, `wsm skill ls` (is it there, `ok`?) and
`wsm skill install` (links what is missing); at the user scope `psm ls` and `psm apply`; then
whether the harness reads that folder (`psm help harnesses`).

## Adopting and deriving

- **Adopted**: installed as it is from its repository (`psm install owner/repo:<skill>`, or a
  space's `psm.skills`); write nothing of ours.
- **Derived**: ours, in a source's `skills/`, its `skill.yml` `kind: derived` with `upstream:`
  (the repository, the path, the commit taken). Say in SKILL.md whose it was and its licence (MIT:
  keep the notice). Keep the upstream's name when other skills call it by that name
  (domain-modeling is a drop-in).

## What is the person's

Pushing a source, adding a skill to another organisation's source, and a skill that changes what
every session reads first (the umbrella, the start hook) are asked, with a recommendation.
