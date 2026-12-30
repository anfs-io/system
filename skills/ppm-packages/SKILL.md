---
name: ppm-packages
description: Write or change an anfs package (packages/<name>/ with its package.yml, a home/ linked into ~, install.sh hooks) or a stack (stacks/<name>/stack.yml), and check and install them with ppm and stm - depends (packages, and skills/<name> for a tool's skill), declared software (brew, cask, system, mise), links and files, meta (layer, kinds, section, no_skill), onboard questions, ppm validate, ppm install -n, ppm show, stm validate, stm install -n. Use when asked to put software or config on the host, make a new package or stack, give a tool its skill, add an onboarding question, fix a package.yml ppm refuses, or make ppm validate or stm validate pass; not for containers (pcm-containers) or VM images (pmm-images), nor for a tool's commands (anfs-tool) or writing a skill (psm-skills).
---

# Packages and stacks (ppm, stm)

Every change anfs makes to a host is a package: shown in a plan (`-n`) before it is made, and
undone by `ppm remove` and `anfs implode`. Never install software or change a setting by hand,
and never from a hook what a key can declare. A **package** is ppm's resource kind; a **stack** is
stm's, a set of resources installed together. Search before writing one (`ppm list --all`,
`stm list`, `anfs catalog list packages`); extend a package with a copy of it in a higher-priority
source (a layer: per-file override) rather than forking it. The full rules: core's AGENTS.md,
"Package Structure", "package.yml", "install.sh Hooks", "Stacks"; `packages/ppm/README.md`.

## The layout

```
packages/<name>/
  package.yml   required: what it is, needs, installs; only the keys ppm reads
  install.sh    optional: hooks, for what only code can do
  home/         optional: linked into $HOME, one relative link per file (the only directory linked)
  README.md     what it is for; tests/ its bats
```

Per platform is said in package.yml (`platforms:`), never with a `macos/` or `linux/` directory.
A tool's command goes in `home/.local/bin/<tool>`, its library in `home/.local/lib/anfs/tools/<tool>/`
(linked whole), its settings in `home/.config/anfs/tools/<tool>/<tool>.env` (every one, with its default).

## package.yml

ppm reads only `version author title description depends platforms categories brew cask system
meta onboard links files replaces` (`PPM_CORE_KEYS`). Any other top-level key makes it invalid:
metadata for other tools goes under `meta:`.

```yaml
version: 0.1.0                 # set at a release (vrm freeze), never between
author: rjayroach
description: "frob, the frobnicator: one quoted line under 80"   # a MUST when it ships a command
categories: [pde]
depends:
  - core
  - mise                       # it ships a mise toml
  - skills/frob                # its skill, installed with it
links: [.local/lib/anfs/tools/frob/]   # a directory (trailing /) as one link
files: [.config/frob/local.conf]       # copied when missing, then the person's
brew:
  macos: [jq]
system:
  debian: [sqlite3]
meta:
  layer: common
```

- **`links:`**: `<dir>/` one link (a file added upstream is there after a pull);
  `{path, platforms}` only there; `{src, dest, platforms}` a link out of the tree. **`files:`**:
  copied once, never overwritten; `-n` says `differs`. **`replaces: [<pkg>]`**: files moved here
  from another package. A wrong manifest is refused with every error (`ppm show` lists them).
- **`meta.layer`** (a MUST): `core`, `agents`, `common`, `agents-extensions`, `fleet`,
  `fleet-extensions` or `person`. A package depends on its own layer and those below it only
  (core's AGENTS.md, "Layering"); `ppm validate` checks it.
- **`meta.kinds`**: a resource kind (or a state kind) the package's tool keeps, joining the kinds
  register (`anfs kind list`): `{name, manifest, installed: true, order, summary, stack: {...}}`
  (packages/psm and packages/pcm are the examples). A kind is a declaration, never a core edit.
- **`meta.section`**: its block of a space's space.yml, `{schema: section.schema.yml, command:
  true}` when its tool has a `section` command (the space-sections contract).
- **`meta.no_skill: "<why>"`**: a tool with no skill says why ("--help is enough: one command").
  Other `meta` keys are their tools' (`ui.plugin`, `rpc`, `keeps`); `ppm list --meta <key>` finds them.

## Dependencies

- A bare name is every layer of it, found in the package's own source or a lower-priority one;
  `<org>/<name>` is that layer only. A package calls only the tools of what it declares, and
  loads no library but its own and core's. No cycle (`ppm validate`'s `depends` row).
- **`skills/<name>`** (the first part no organisation): a skill, installed at the end of the
  install through psm (`psm install -y --by package:<org>/<pkg> <name>`), recorded in the
  tracker (`resources:`), let go on `ppm remove` (psm removes it once nobody else asks). An entry
  dropped from `depends:` is let go at the next install. One whose tool is not installed yet is
  `pending`, installed by the run that installs the tool. This is how a tool's skill reaches
  agents, at the user scope; `ppm validate`'s `depends-kind` row checks the skill exists.
- Who asked is the tracker's `by:` (`manual`, `stack:<org>/<stack>`, `dep:<org>/<pkg>`);
  `ppm remove` lets go of one claim, and the package goes only when nobody else asks.

## Hooks (install.sh)

`pre_install`, `install_macos`/`install_linux`, `post_install`, `pre_remove`,
`remove_macos`/`remove_linux`, `post_remove`, `upgrade[_<os>]` with `upgrade_check`, and
`install_check`. For what only code can do: a service, generated config, a vendor installer.

- Every change has its reverse in the same package: what `post_install` does, a remove hook
  undoes, restoring what was there before (record it in a state file).
- A change beyond the package's own files (a system setting, another package, a stack) prints a
  line from `install_check` (read-only), so `ppm install -n` shows it. A setting another
  package changes as a side effect gets a package of its own (anfs/linger).
- Helpers: `user_message`, `user_notice` (a change outside the package), `ppm_fail` (then
  `return`), `_system_sudo` right before what needs root, `ppm_dirs_made` for directories made.

## Software: declared, never installed by hand

`brew:`, `cask:` and `system:` (a list, or a map by platform: `macos`, `linux`, `debian`,
`fedora`) are installed in one batch per manager before any hook runs, and removed with the last
package that declares them. A tap's formula (`openai/tools/tart`) trusts the tap. Mise tools: a
toml in `home/.config/mise/conf.d/<tool>.toml` and `depends: [mise]`. Never `brew install`,
`apt-get install` or `mise use` in a hook. `ppm upgrade` brings them up to date; install never does.

## Onboarding questions (`onboard:`)

`onboard: {offer: "<one line>", steps: [{name, summary, topic, after, before, questions}]}`, each
step implemented in install.sh as `onboard_<step>_detect` and `onboard_<step>`. A question has
`name`, `type` (`input`, `confirm`, `select`, `multi`), `prompt`, `help`, `flag`, `choices`
(`{value, label, help}`), `default`, and as needed `check`, `when`, `power`, `secret`,
`installs`, `collect` (core's AGENTS.md, "Your Customization Repo"). The text is a newcomer's:

- `prompt` is the question as a person asks it ("Which SSH key should this computer use?"); a
  `help` on every question, one line saying why it is asked.
- No tool names (anfs, ppm, psm, vsm, fnox, the package's own command) and no `<org>/<name>` ids
  in a prompt, a help or a choice's label; a package is shown by its `title:`. Ids belong in `flag:`.
- What a newcomer need not decide is `power: true`. `anfs tool validate`'s `onboard` row checks it.

## A stack

```yaml
# stacks/<name>/stack.yml
version: 0.1.0
description: LGAT's rails app and what it runs on
stacks: [lgat/base]                    # installed first, recursively
packages: [anfs/ruby, anfs/rails]
skills: [lgat/rails-conventions]
containers:
  - anfs/ui: {status: running}         # running|stopped; containers and machines only
machines: []
```

Keys: `version`, `description`, `stacks` and the kinds (any other is refused). Installed in
anfs's order (packages, skills, containers, machines), each kind by its tool under the claim
`stack:<org>/<name>`; `stm remove` is the reverse, from its record, keeping what others ask for.
Use a stack for any install that is repeated or spans resources; a tool's own skill belongs in
its package's `depends:`, a space's skills in its space.yml, not in a stack.

## Checking

```bash
ppm validate [pkg...]          # manifest, layer, depends cycle, depends-kind; -a every row
ppm validate .                 # a checkout's package, not installed, by its directory
ppm show <pkg|dir> [--json]    # layers, dependencies, placed files, kinds, questions, errors
ppm install -n <org>/<pkg>     # the plan: links, copies, off, conflicts, software, hooks, skills
ppm remove -n <org>/<pkg>      # what would go and what stays, and why
ppm installation validate      # what is placed, against the trackers
stm validate [stack...]        # a stack's rules
stm show <stack>               # its resources, declared and actual
stm install -n <stack>         # the plan, each tool's own -n too
```

Run `-n` and `validate` before handing work back (a staged package.yml is checked again at
commit); after a merge, `ppm git diff <base>..<head>` says what to install.

## What is the person's

Installing on the person's live host beyond a job's sandbox, pushing a source, adding a package
to another organisation's source, `sudo`, and anything on another host or real infrastructure
are asked, with the `-n` plan and a recommendation, never done.
