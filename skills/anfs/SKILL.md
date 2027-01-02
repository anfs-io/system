---
name: anfs
description: What anfs is and what it already has, so you build on it rather than beside it - its organisations, sources and catalog, the spaces you work in, the rule to search the catalog before building anything, and a map from a need to its tool and the skill to load next. Load it first in any anfs space or on any host that runs anfs (a ~/.config/anfs, anfs on PATH), before planning or building anything (a tool, a package, a container, a VM, infrastructure, a skill, a script), and when asked "what is anfs", "is there already something for this", "which tool does X", or where something belongs.
---

# anfs: what is here, and the rule before building

anfs is the agent-native full stack, an open toolkit: the tools, packages and resources that
let people and agents run their work from one host or many. Two rules shape everything in it:

- **A tool for what must happen the same way, a skill for judgement.** A tool is a command (ppm,
  wsm, dsm...) with `--help`, `--json` and `-n`; a skill (like this one) is how an agent uses
  them well.
- **Every change to the host is a package, shown and reversible**: installed with a plan
  (`-n`), removed with its undo. Never install software or change a setting by hand.

## Where things are

- **Organisations** are the namespaces every address starts with (`anfs/pcm`, `lgat/solana`).
  `anfs organization list`.
- **Sources** are an organisation's git repositories of resources: its default source `.anfs`
  (which lists the others) and its public `<owner>/anfs-extensions`, each with a priority
  (`anfs source ls`). A bare name is the highest-priority source's.
- **The catalog** is every resource of every source on this host, by **resource kind**: the
  folder at the top of a source (`packages/`, `containers/`, `images/`, `skills/`, `stacks/`,
  `blueprints/`...) and the tool that keeps it. `anfs kind list`, `anfs catalog list [kind]`.
- **Spaces** are where work happens (`~/.local/share/anfs/organizations/<org>/spaces/...`): a
  space's `space.yml` says its repositories, its document store (its items, decisions,
  documents) and its skills; its `AGENTS.md` says its rules. Work happens on a branch in a job
  (`agm job`), never on a guarded default branch.
- **Paths are the register's**, never yours: `anfs path list`, `agm job path <job> scratch -p`.

## What is built on it

anfs is built on nothing but the host. cnfs, the Rails application framework on Partitia, is
built on anfs; the products are built on cnfs: RWS, a virtual cloud provider, and LGAT, its
first tenant. Roteoh helps organisations adopt anfs. Each has its own organisation, sources and
spaces; every space has this skill (wsm links it), and its `psm.skills` the rest.

## The rule: search before building

Before writing a tool, a script, a package, a container, an image, infrastructure code or a
skill, look for what exists:

1. `anfs catalog list [kind]` and `anfs catalog show <org>/<name>`: packages, containers,
   images, machines, stacks, skills, routines, blueprints of every source.
2. The kind's own tool: `ppm list --all`, `pcm ls`, `pmm image list`, `pim list` (the blueprint
   library: DNS, a site, a tailnet, Google Workspace...), `psm ls --all`.
3. Whether it was planned or decided: `dsm search <words>` and `dsm item list --up` (the stores of
   this space and those above it).

Then, in this order: **use it**; else **extend it in its source** (a layer, an image's `from:`,
an `x-` stanza: the kind's skill says how); else **raise it with the layer that owns it** (the
`anfs-interactions` skill) before writing one beside it. A workaround for something another
organisation's tool should do is that conversation, not code.

## The map: a need, its tool, the skill to load

| Need | Tool | Skill |
| --- | --- | --- |
| A space you have not seen | dsm | orient |
| Work items, plans, units, what is open | dsm | dsm |
| Findings, documents, questions for the person, notices | dsm | dsm |
| A space's context: CONTEXT.md, its facts and summary | dsm context | context-keeper |
| A space's `space.yml`, its blocks, a new space | wsm | wsm-spaces |
| Software or config on the host; a stack | ppm, stm | ppm-packages |
| A service (podman compose) | pcm | pcm-containers |
| A VM, its image, an ISO | pmm, iso | pmm-images |
| Cloud and SaaS infrastructure | pim | pim-blueprints |
| Secrets: how a tool gets one | vsm | vsm |
| People and a space's seats | hrm | hrm |
| Reports: the facts, the report skills, their routines | dsm fact, agm routine | dsm (references/reports.md) |
| A release | vrm | releases |
| Hosts and devices | dvm | dvm |
| Agent sessions, jobs, the guard, messages, hooks | agm | agm |
| A design or a decision across layers | agm interaction | anfs-interactions |
| The words: one per concept, the glossaries | dsm | domain-modeling |
| A new command, or changing one | anfs tool | anfs-tool |
| A page of the anfs ui | anfs-ui | anfs-ui-page |
| An outside project, compared to ours | | project-eval |
| A skill: writing one, how it reaches agents | psm | psm-skills |

A tool whose `--help` is enough has no skill: run `<tool> -h`, then `<tool> <command> -h`.

## Next

- In a space you have not seen: load `orient` first.
- Before writing a resource of a kind: load the kind's skill (the map), and validate what you
  wrote with its tool (`<tool> validate`).
- The space's `AGENTS.md` for its own rules; the glossaries for its words (the consumers' in
  `kernel/docs/concepts/glossary.md`, the developers' in the store's `GLOSSARY.md`).
- What is the person's (a push, real infrastructure, secrets, another host, a decision) is
  asked, never done: the space's rules say how.
