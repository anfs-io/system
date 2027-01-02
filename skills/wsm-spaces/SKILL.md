---
name: wsm-spaces
description: Read a space and its space.yml with wsm - what a space is (root space, child space, its directory under ~/.local/share/anfs/organizations/<org>/spaces), its blocks (repositories and source links, psm's skills and inherit, dsm's stores, agm's coordinator, hooks and guard, anfsd's approvals, hrm, pcm, pmm), the schemas that say each key, and the rule that restructuring spaces is the person's. Use when reading or changing a space.yml or a space's blocks, asked which skills a space has, about a new space, or "where does this space's X come from"; not for the document store's records (dsm, wim).
---

# Spaces (wsm)

A **space** is a directory where people and agents work on one project: a directory of a
source's `spaces/` that holds a `space.yml`, at any depth. Its id is `<org>/<path>`: the
organisation's default source's `spaces/space.yml` is its **root space** (`anfs`), any other
source mounts at its label (`anfs/technical`). A **child space** is a space inside another's
directory; its parent space is the nearest one above it, and a directory with no `space.yml`
between them is only a directory. A file belongs to the nearest space above it.

`wsm install` links a space's files into `~/.local/share/anfs/organizations/<org>/spaces/<rest>`,
one link per file to the source, and clones its repositories there. So a space has two places:
the source, where `space.yml` is written and committed (`wsm path -s <space>`), and the tree you
work in (`wsm path <space>`, `anfs path show space <space>`). Never edit `space.yml` through the
tree's link; never choose a directory yourself (`anfs path list` is where everything goes).

## Reading a space

- `wsm ls [SPEC]`: the spaces at and below the active space (the current directory's; `--space
  all` every one): `SPACE STATE HARNESS LEASE NEXT`. A state other than `ok` has its fix in
  NEXT; it is the person's to run (below).
- `wsm show <space>`: its state, files, links, parent, its blocks as written, its settings and
  policy merged with each value's layer. `--json` for programs (`sections`, `merged`,
  `settings`, `repos`, `skills`, `dir`).
- `wsm repo ls [SPEC]`: the repositories it declares and their git state (`--json` `name`, how
  every other tool names one; `source`, `source_dir` for a source's link).
- `wsm skill ls [SPEC]`: each skill the space has and its state; `--json` `from` is the space
  that states it. `wsm skill show <space>/<name>` one, with its `SKILL.md`.
- `wsm policy ls [SPEC]`: the policies in force (the guard's level, `anfsd.approvals`), the
  space that states each, and the tool that reads it.
- `wsm validate [SPEC]`: `space.yml` against the composed schema, a row per finding (`--json`
  adds each field's whole description). Exit 1 on an error.
- `wsm help spaces`, `wsm help topics`: wsm's own account.

A tool never reads another's block from the file: it takes `.sections.<package>` from `wsm ls
--json`, and a repository's name from `wsm repo ls --json`. Do the same in a script.

## space.yml: its blocks

The space's own keys are wsm's, at the top: `id` (written once by wsm, never changed),
`repositories` and `sections`. Then one **block** per package that reads a part, keyed by the
package's name, each under its package's one-line comment (`# psm: <its schema's title>`), in
this order: `wsm`, `psm`, `dsm`, `pcm`, `pmm`, `agm`, `anfsd`, `telemetry`, `rsm`, `cxm`, `hrm`,
then any other. Only that package reads its block.

| Block | Keys | What |
| --- | --- | --- |
| top | `repositories` | each `{url, name?, path?, instances?}`, cloned into the space; or `{source: <org>/<label>, path?}`, an anfs source linked in (its clone stays where anfs keeps it) |
| top | `sections` | defaults for the spaces `wsm create` makes below, by block |
| `wsm` | `on_enter`, `anfs` | what entering does (`auto`, `ask`, `off`); whether anfs acts for agent sessions here |
| `psm` | `skills`, `inherit` | the skills installed in the space's directory; whether it has the space above's too |
| `dsm` | `stores`, `notices` | which repository is the document store (`docs:`) and register, by name; who may demand what through the register |
| `pcm`, `pmm` | `containers`, `machines` | what the space works with, by name; references only, never started by wsm |
| `agm` | `coordinator`, `routes`, `hooks`, `mcp`, `routines` | the coordinator (`{harness: claude}` or `none`), what wakes it, the lifecycle hooks (the guard is `hooks.before-edit.guard: {level, except}`), the MCP servers its sessions get, the routines it runs (its reports, its context) |
| `anfsd` | `approvals`, `access`, `routes`, `post_merge`, `dispatcher` | who approves landing a run, what a dispatched run may reach, what the person is told of |
| `hrm` | `people` | its seats |

`rsm:` and `cxm:` are retired: a space's reports and its context are routines, its
`agm.routines` (`agm routine migrate -n` prints a block left as routines; `wsm validate` warns
of one).

The truth for every key is the schema, not this table: wsm's top and block in
`~/.local/share/anfs/tools/wsm/space.schema.yml` (in the kernel,
`packages/wsm/home/.local/share/anfs/tools/wsm/space.schema.yml`), each other block's in its
package's `section.schema.yml` (`packages/<package>/section.schema.yml`), composed by wsm at
`properties.<package>`. Read the key's `description` there before writing it; never invent one.
`docs/concepts/space-sections.md` is the contract a package follows to own a block.

The old shape (a top-level `skills:`, `stores:`, `coordinator:`, `approvals:`, `links:`...) is
invalid: `wsm validate` names each key's block and `wsm migrate` rewrites it.

## Where a value comes from

A child space **inherits** what it does not state, up to the root space; the host's settings
come under them all and its overrides over them all.

- **A setting** (`wsm.on_enter`, `psm.inherit`, a harness): a child space changes it freely.
  `wsm show <space>` gives each value's layer (`# space.yml`, the machine's, wsm's default).
- **A policy** (the guard's level, `anfsd.approvals`): a child space tightens it, never loosens
  it. `wsm policy ls` says the value in force and whose it is; `agm hook show <space>` the hooks'
  layers.
- **Skills**: a space's own `psm.skills` plus, while `psm.inherit` is true (the default), the
  space above's as that one has them, and the umbrella `anfs` without stating it. An entry is an
  address (`anfs/wim`) or a selector as `psm ls --all` takes one (`anfs/ --audience user`,
  `anfs/pim-*`); what a linked skill requires comes with it. `wsm skill ls --json`'s `from`
  names the space. What the person put at **the user scope** (`psm ls`) is met there, never
  linked again. Writing a skill and how it reaches agents: the `psm-skills` skill.
- **Repositories**: a space governs its own and delegates its child spaces' to them; the guard's
  `except` names only its own repositories, by name.

## The rule: restructuring is the person's

Creating, moving, installing and removing spaces is the person's: they run the wsm commands
themselves, as the end-to-end test of wsm. An agent:

- **proposes the command, never runs it**: `wsm create`, `wsm move`, `wsm install`, `wsm remove`,
  `wsm repo move`, and the rest that change the tree or a source (`repo install`, `skill install`,
  `skill rm`, `file adopt`, `id create`, `migrate`, `mcp apply`, `implode`) unless the person or
  the brief says so for that run. Pushing (`wsm repo push`) is the person's too.
- **never edits a `space.yml`'s structure by hand**: no repository entry added, moved or
  removed, no space made by writing a file. A gap in a command is filed (`wim create`) and the
  command proposed, never worked around.
- **may propose a block's change on a branch** of the source that holds the `space.yml` (`wsm
  path -s <space>` says which; for `anfs/technical`, the source `anfs`): in a job's worktree
  (`agm job path <job> <repo>`), one block's keys, its comment kept above it, the schema's
  description checked for each key, committed with the item's trailer (the `dsm` skill). Say in
  the hand-off what changes and what the person runs after it lands (`wsm install <space>`, then
  `wsm validate <space>`). `wsm validate` reads the source's clone or the tree, not a worktree.
- runs every read above freely, and reports a state other than `ok` with its NEXT.

`wsm create -n` does not exist; `wsm section list <space>` is the read for a new space: each
block, its tool, its default and where that comes from. Propose `wsm create <org>/<path>` (or
`-i`) with it.

## Next

- A space you have not seen: the `orient` skill first; its rules are its `AGENTS.md`.
- The guard and the hooks: the `agm` skill. A space's context: `context-keeper`. Its seats: `hrm`.
- The words: the consumers' glossary, `kernel/docs/concepts/glossary.md` (space, root space,
  child space, active space, inherit, block, setting, policy).
