---
name: anfs-tool
description: Write or change an anfs tool — a command a package puts in ~/.local/bin on core's libraries (cli.sh, table.sh, log.sh, paths.sh), such as ppm, pcm, tsm, ventoy or one of your own. Use when asked to make a new tool (`anfs tool new`), add or change a tool's commands, lists, settings, help or messages, or make `anfs tool validate` pass; also when asked "should this be a tool or a skill?". Not for a package that only ships config or software (pmm-images and pcm-containers cover resources).
---

# Writing an anfs tool

An anfs tool is a package (`packages/<name>/` in a source) whose command is built on core's
libraries. Everything a person meets (help at four levels, the check of what was typed,
completion, `--json`, `-q`, `-v`, `--color`, the log, the exit codes) comes from the libraries;
the tool declares its commands once and writes the `cmd_` functions. **ppm is the reference for
what a person sees** (its help, lists, show and per-item output); the generator's template is the
reference for the code, small enough to read whole.

The levels are RFC 2119's: MUST, MUST NOT, SHOULD, MAY. The rules here point into core's
`AGENTS.md` (`~/.local/share/anfs/sources/anfs/kernel/AGENTS.md`); read the section named before
changing what it governs.

## 0. Is it a tool?

A tool is deterministic (the same input gives the same result); a skill is not (instructions an
agent follows with judgment). What MUST always happen the same way is a tool or a service's
declared work; what needs judgment is a skill (the person, 2026-12-25). Beyond that, something
SHOULD become a tool only when it passes the tests: it owns state (files with a schema,
records with a lifecycle); it runs unattended (a timer, events); others call it (other tools, RPC,
the ui: a contract); it must be repeatable and auditable. A skill is the judgement an agent
applies in a session: the method, not the mechanism.

Skill first: a thing done a couple of times SHOULD be a skill or a note, and becomes a tool when
the tests pass. Formalising everything makes a dumping ground (the person's caution).

Good pairs are both: a tool for the mechanism, a skill that teaches agents to use it (dsm and its
skill, pcm and pcm-containers, `anfs tool` and this skill).

A command that manages one kind of resource MUST go in that kind's tool (packages are ppm's,
spaces wsm's), never at `anfs`'s top level, which holds what operates on anfs as a whole.

## 1. Where does its data live?

Each thing a tool keeps MUST be one of three classes, by what it is, not by how much there is:

| | Resource | Record | State |
| --- | --- | --- | --- |
| What | a definition: what something is or should be | what happened or is known | working data |
| Written by | a person, deliberately | a tool or agent, over time | the tool |
| Scope | any space or organisation | one space | one machine |
| Lifetime | versioned | accumulates, dated, a lifecycle | disposable, rebuildable |
| Where, format | a source; a manifest YAML | a document store; Markdown with front matter (a dsm type) | XDG state |
| Examples | packages, images, spaces, skills | items, reports, notices | leases, caches, an index, run logs |

Where its files go is the paths register's (core's `distro/lib/anfs/paths`, anfs-61j5z), never the
tool's choice: its own directories are `anfs_tool_paths <tool>`'s `ANFS_<TOOL>_{CONFIG,DATA,STATE,CACHE}_HOME`
(`<base>/anfs/tools/<tool>`); a job's, a source's, a space's or a scratch directory comes from
`anfs_path_reply <activity> <base> <key>=<value>...` (or `anfs path show`, `agm job path`). A tool
MUST NOT build such a path itself (`$ANFS_DATA_HOME/organizations/<org>/jobs/...`, `~/scratch`, `~/work`), and an
agent writing one MUST NOT pick a directory for its tests or VMs: `agm job path <job> scratch|vms`.

A tool MUST own a resource kind only when people author definitions for it; a tool MAY own only
records or state. One thing can be both: a report definition is a resource, the reports are
records. Every resource kind MUST have one anfs manifest, `<noun>.yml` (pcm's `container.yml`),
where its resource's head and every key of anfs's are; a standard format beside it stays plain
(pcm's `compose.yml`). When another file marks a resource's directory, the kind declares it as
its `marker:` (pcm's `compose.yml`; sage ndtesnoyxz Q16).

A tool MUST declare each kind it owns in its package's `package.yml`, never in a list of its own
or the kernel's (core AGENTS.md, "The kinds register"):

```yaml
meta:
  kinds:
    - {name: people, noun: person}                  # people/<handle>/person.yml, the tool hrm
    - {name: items, class: record, noun: item}      # a dsm type (record types), no manifest
```

`class` is `resource` unless given, `tool` the package's name, `manifest` `<noun>.yml`; `installed:
true` when the tool installs them, `nested: true` at any depth. Declared, the kind resolves and is
counted (`anfs source show`), listed by `anfs catalog list <kind>` and `anfs kind list`, and
reserved as a space's name. Its tool MUST have a `list` and a `show` for it (the tool's first
kind's are `list` and `show`, another's `<noun> list`, as `pmm image list`): `anfs tool validate`'s
`kinds` row.

A tool that owns a section of space.yml (a top-level key: dsm's `stores:`, psm's `skills:`) MUST
provide its contributor, so `wsm create` (and `-i`) and the ui's wizard fill it in: declared in
`package.yml` (`meta: {sections: {<key>: <tool>}}`), built on `lib/anfs/sections.sh`
(`anfs_section_declare`, `section_<key>_default|questions|value`; docs/concepts/space-sections.md).

## 2. Ask the tools first

MUST inspect anfs state with anfs's own tools before writing your own commands: the sources
(`anfs source ls [--fetch]`, `anfs source show <source>`: branch, ahead, behind, last fetch, changes),
packages (`ppm list`, `ppm show`), containers, machines, skills, spaces, stacks (`pcm`, `pmm`,
`psm`, `wsm`, `stm ls`/`show`), what every kind's sources hold (`anfs catalog list [kind...]`,
`anfs kind list`) and events (`anfs event ls`), with `--json` when a program reads it. When no tool can answer, note the gap in the project's BACKLOG (the question, what is
missing), then fall back to git, find or yq. A gap is a list or a show to add, the way `anfs source
show` came from a git loop over the sources (core AGENTS.md, "What This Is").

## 3. Generate

`anfs tool` (new, validate) is anfs/tool's, the developer package: `stm install anfs/tool` on a
developer's machine (the package and this skill; a consumer's has none).

```bash
anfs tool new <name> --description "<name>: what it manages, one line"   # your own source
anfs tool new <name> --source <org>/<label>-or-dir                              # another
anfs tool new <name> --records     # with install and remove that record who asked (--by)
ppm install <source>/<name>                                               # it works at once
```

It writes `package.yml` (a quoted description), `home/.local/bin/<name>` (a list through
`anfs_table`, `show`, the config group), `home/.config/anfs/tools/<name>/<name>.env`, the completion line in
`home/.config/sh/20-tools/<name>.sh`, `tests/<name>.bats` (a temp HOME, every XDG directory in
it) and a README. Its example items (files in `~/.local/share/anfs/tools/<name>/items/`) are there to be
replaced with what the tool manages; keep the shapes. With `--records` it also has `install` and
`remove` on `lib/anfs/record.sh`: `--by <claim>` stored as given (default `manual`), an item
removed only when nobody asks for it. Commit it in the source (on a branch, where
the project works that way): `--commit` does it.

## 4. Validate

```bash
anfs tool validate <name>          # THING RULE STATUS DETAIL; exit 1 on a fail
anfs tool validate <name> -a       # every row, the ok ones too
bats packages/<name>/tests </dev/null
```

Write it for the bash floor, 5.2 (core AGENTS.md, "The bash floor"): `#!/usr/bin/env bash`, never
`#!/bin/bash` (macOS's 3.2), a test's fakes too; the tool sources `lib/anfs/bash.sh` first, and
what it starts inherits the floor. Nothing but the bootstrap set (`lib/anfs/bootstrap.list`) is
written or tested for 3.2: no `${a[@]+"${a[@]}"}`, no 3.2 test case (`bash.shebang`,
`bash.bootstrap`).

`anfs tool validate` runs the tool in a temp HOME and tests the mechanical MUSTs: package.yml parses,
the description is one string under 80 characters (quoted: a SHOULD, a `warn`), the libraries and
`cli_cmd`, every setting the code reads is in `<name>.env` (and the config group with it), tests,
completion, the claims rules below (`claims`, `stack-blind`, `calls`), onboarding's text (`onboard`: below), no `Error:` lines, the help's sizes per level and its 80 columns, the bare help's time, an unknown command,
`--json` valid (every list; every command that previews, run `-n --json`, prints JSON only), a
list in 80 columns, the detail views (`detail`, `detail-json`, `detail-text`), the kinds it owns
(`kinds`: a manifest, a list and a show each; `validate`: a `<noun> validate` each, and `config validate`), no other tool's files (`keeps`: below), no colour
when piped, and its skill (`skill`: `package.yml` `meta.skill: <name>`, a source's, written to the
psm-skills skill; or `meta.no_skill: "<why none>"`; `anfs tool new` starts with the latter). Run it after every change to the
tool; a `fail` is not done. A script in `bin/` that is not a tool is named in `package.yml`'s
`meta.scripts: [<name>]`; validate skips it, and takes everything else in `bin/` as a tool.

Every tool has the validate family from cli.sh (core AGENTS.md, "Is it right: the validate
group"; anfs-gptfs Q23 b): `<tool> <noun> validate` per kind it keeps (the first kind's typed
`<tool> validate`, as `ppm validate` is `ppm package validate`), `<tool> config validate`, and
`<tool> installation validate` where it puts things on the machine. A tool SHOULD give each kind its rules,
`cli_validate_<noun> [name...]`, a row per finding through `anfs_finding <thing> <rule> <status>
<detail> [file=] [line=] [field=] [fix=]`; static (no network, secrets or running services),
never writing. Without them each is a `skip` row.

## 5. The rules that need judgement

### The command line (AGENTS.md "The Command Line")

- MUST declare every command once (`cli_cmd`, `cli_group`), with a summary under 72 characters
  that stands alone; never parse its own options or write a second-level `case`.
- MUST name every command `[<noun> [<sub-noun>]] <verb>` (AGENTS.md "The verbs"): its last word a
  verb of core's `lib/anfs/verbs` (a standard method, `list` `show` `create` `update` `remove`, or
  an action), the noun singular and its kind's (`meta.kinds[].noun`). The verb gives the grant and
  the short form (`ls`, `rm`, `new`, `set`, `mv`, `cp`): MUST NOT declare `--grant read` or
  `--alias`. A verb that is not there: first one that means the same; else add it to the file, in
  core, with its meaning, before a command uses it. A package with kinds sets `CLI_NOUN` (its first
  kind's noun) before the declarations and declares that noun in full (`cli_cmd "item list"`,
  typed `dsm item list`, the method `dsm.item.list`). `anfs tool validate`'s `grammar` row.
- MUST set `CLI_DESCRIPTION` and `CLI_COMMON` (3-6 common commands for the bare overview).
- MUST put a concept longer than `--help`'s 80 lines in a help topic (`cli_topic`, `topic_<name>`),
  never in `cli_help_epilogue`, which is a line pointing there.
- MUST NOT read the network, pull a source or change anything for help (`cli_wants_help`).
- SHOULD give every command that takes an argument an example (`--example`).
- SHOULD share command names with sibling tools where the meaning is the same (`list`/`ls`,
  `remove`/`rm`, `show`, `install`, `path`, `cd`, `validate`, `implode`; `-y`, `-f`, `-n`), and
  only then: a different meaning gets a different name.
- MUST declare a command that writes into a source (a resource, a record, a space)
  `--writes-source` and record each path it writes there with `anfs_wrote`: cli.sh gives it
  `--commit` (no short form), and commit.sh commits those paths alone, or says where to (AGENTS.md
  "The Command Line"). MUST NOT print a "commit it in" hint of its own; only a tool whose every
  write is a commit by design (dsm, dvm's records, vrm record) runs `git commit` itself.
- MUST print an action's plan and run as rows of THING CHANGE STATUS DETAIL (log.sh's
  `anfs_change`, AGENTS.md "The plan shape"): the plan's rows (STATUS `plan`) under `-n`, then
  `anfs_changes_plan`, which stops there under `-n` and asks (`anfs_confirm`) otherwise; the run's
  rows as it does each (`-q` silences them), then `anfs_changes_end` (the summary, one `next:`, 1
  when a row failed or was refused). A composed action nests its child's rows
  (`anfs_changes_from`), never passes its text through. A reversible change does not ask (`-i`
  asks first, as `wsm repo move -i`); an irreversible one confirms, the plan printed first.
- MUST declare a command that changes the machine `--changes` and give it `-n --dry-run`: the
  plan, the rows its run would act on, and nothing changed; without `-y` at a terminal the same
  plan comes before the question (`ppm remove -n` is the shape). `anfs tool validate`'s `dry-run` row.
- MUST make every change to the machine or the person's settings reversible, and SHOULD make it
  a package's install so it is shown (AGENTS.md "Every change to the machine is shown and
  reversible"): its reverse in the package's remove hook or the tool's `implode`, what was there
  before recorded and restored, never undone beyond it. A setting changed as a side effect of
  something else (linger turned on by a service's install, anfs-fdl9a) is a package of its own
  that the others depend on: then it is in the plan, in `ppm list`, and `ppm remove` undoes it.
  A command that runs never changes a setting the person did not ask for: it names the command.
- MUST ask (`anfs_confirm`) before what destroys or replaces something, or acts on more than was
  named; `-y` skips it. MUST keep the exit codes AGENTS.md lists (64 usage, 69 missing, 73 exists,
  77 needs a terminal).

### Onboarding text (AGENTS.md "Your Customization Repo": questions, profiles, collect)

A package's `onboard:` questions, and any prompt a tool puts to a person who may be new, are read
by someone who has never heard of anfs, ppm, vsm or fnox.

- MUST write prompts and onboarding text for a newcomer: the `prompt` is the question as a person
  would ask it ("What is your full name?"), with no tool names (anfs, ppm, vsm, fnox, psm, a
  tool of your own) and no ids (`<org>/<name>`, a step's name); those belong in `-v`, `--help`
  (the question's `flag:`) and `--answers -n`'s detail. A product's name as people write it is
  fine ("Bitwarden", "1Password"); its command (`bitwarden`, `bw`) is not.
- MUST give every question a `help`: one line saying why it is asked ("It goes on every change
  you save with git"), shown under it.
- MUST show choices by human names: a listed choice is `{value, label, help}` (the value is what
  the answers file stores, the label what a person picks); a package is shown by its package.yml
  `title:` (`title: 1Password`), so a command's choices print `value<TAB>label[<TAB>help]`
  (`ppm list --columns=package,title`). A choice "neither" is the question's `none:`.
- MUST make a power user's options flags, not questions: what a newcomer need not decide (the
  profile, extra packages) is `power: true`, its default taken unless the flag names one, and
  `--<name> ask` shows the choice.
- SHOULD give a step a `topic:` (the heading it is asked under: "About you", "Passwords") and a
  `summary` a newcomer reads ("Already set up: Your SSH key").

`anfs tool validate`'s `onboard` row fails a declared question with no prompt or no help, one whose
prompt or help names a tool (core's, or a command the package ships), one with a `<org>/<name>` id
in its prompt, and a listed choice whose label is an id.

### Lists and output (AGENTS.md "Lists and --json", "Detail views and --json", "Messages, Debugging and the Log")

- MUST print every list through `anfs_table` from a `--table` declaration; the first column is
  the thing (`<org>/<name>` when it comes from a source), `STATUS` second where there is a state.
- MUST keep a list's default columns to what fits 80 columns; a long value (a URL, a path, a key)
  is `--json` or `--columns` only. SHOULD have at most 5 default columns.
- MUST print every detail view (`show`, `info`, a one-object `status`) through `lib/anfs/detail.sh`
  from a `--detail` declaration (`anfs_field`, `anfs_items`, `anfs_entry`, `anfs_detail`). The
  text: `Name:` first, `Status:` the list's word; whatever can hold several values a list
  (`Label:` alone, then `  - <item>`), however many it holds; a blank line between sections;
  an exception marked on its item (`  - jq  (not installed by ppm: kept on remove)`), what is
  normal unmarked; who asked is `Requested by:`, a list. MUST NOT pad labels into a column or
  repeat a label. The JSON: the list's keys, then more; a fact is a key (`by_ppm: false`), never
  the note's words. MUST NOT answer a show's `--json` with `anfs_result` or hand-written JSON. A
  document as written or a check whose answer is its exit code declares `--detail text`.
- MUST make what the tool manages a first-class list (`<thing> list`, through `anfs_table`),
  never free text inside another command's output: what a package brings in is `ppm software
  list`, not lines in `ppm upgrade`'s. Another command that shows those things reads that list's
  rows.
- MUST keep one source of truth: a command that previews (`-n`) prints the lists it acts on, the
  same rows its run acts on, each through its list's declaration (`ppm upgrade -n` is `ppm list`'s
  and `ppm software list`'s rows); its `--json` those lists' arrays (`{"packages":[...],
  "software":[...]}`).
- MUST NOT rename or remove a `--json` key another tool may read; a tool reads another's list with
  `--json`, never by column.
- MUST say an action as ppm install does: what is about to happen (when more than was named), one
  `anfs_item` per thing, `anfs_summary` when more than one or one failed, `anfs_next` when a next
  step is obvious. MUST run a child (brew, git, podman, npm) through `anfs_run`: its output never
  reaches the terminal at default verbosity. Each `anfs_item` is a step for `--time` (the global
  flag; `ANFS_TIME=1`): it gets the time since the step before, and the run its total, on stderr,
  with no code of the tool's; so a slow step shows when the tool says each thing as it does it.
- MUST relay the output of a command a tool passes a secret to (an argument, the environment, a
  file descriptor) through `anfs_run_masked VAR... -- <cmd>...` (`lib/anfs/mask.sh`, loaded with
  cli.sh), never as it is: a CLI's hints and errors quote its command line, the secret included
  (tailscale's `--auth-key=`). Its stdout and stderr are each masked, `<VAR>` for the value, its
  exit status is the command's; `--stderr-copy FILE` keeps the masked stderr to look at after.
  Text the tool already holds is masked with the filter, `... | anfs_mask VAR...`. Under
  `anfs_run`: `anfs_run <label> -- anfs_run_masked VAR... -- <cmd>...` (the log is masked, its
  command line too). VAR is a variable's name, a local of the tool's is fine: a local named for
  the secret (`local TS_AUTHKEY="$key"`) is what the message shows. A value under 8 characters is
  not masked (`<VAR>` would replace common text), so a secret is longer. MUST NOT hand a secret to
  sed, grep or awk to mask it: that puts it in their argv, where `ps` shows it. `anfs tool validate`
  has no rule for this (a secret's variable cannot be told from its name reliably): it is review's.
- MUST say an action only through those helpers (and `anfs_info`, `anfs_note`, `anfs_warn`):
  its `--json` is then JSON Lines from the same calls, with no code of the tool's
  (`{"item":...}`, `{"note":...}`, `{"summary":...,"counts":...,"exit":N}`, `{"next":...}`;
  AGENTS.md "Messages"). MUST NOT `echo` or `printf` an action's lines, or write an `if
  anfs_json_on` branch that prints JSON by hand: under `--json` stdout is nothing but JSON.
- SHOULD end an action that made or changed one thing a caller will want by name with
  `anfs_result`, typed by the key's end (`noted? true`, `count# 3`, `tags[] "$list"`; else a
  string, empty null): one more line, `{"result":{...}}`.
- MUST NOT ask a question but through `anfs_confirm`, `anfs_ask`, `anfs_choose`, `anfs_prompt` or
  `-i`: they refuse under `--json` without `-y` (77, needs a terminal), so a program is never
  left waiting.
- MUST speak through `anfs_info`, `anfs_note`, `anfs_warn`, `anfs_die`/`anfs_fail` (and the
  `_next` forms): one line, `<tool>: <what is wrong>`, paths in `~` form (`anfs_display`). MUST NOT
  `echo "Error: ..."`, print banners (`==`), or "Done!".
- MUST leave colour to the libraries (only on a terminal; `NO_COLOR`, `--color`); the word is
  always there.

### Where things go (AGENTS.md "Where files go", "Configuration", "Records", "Linking")

- MUST read resources only from the sources (`lib/anfs/resolve.sh`'s `anfs_catalog`), plus the
  tool's `local` source (its config directory), and resolve a bare name to the highest-priority
  source's; a dependency between resources resolves in the dependent's source or a lower one.
- MUST put each file by what it is: CONFIG only what the person declared (never as a side
  effect), STATE what the tool recorded, DATA what it manages, CACHE what can be rebuilt.
- MUST document every setting in `<tool>.env` (`#NAME=default`, the tool's prefix) and call
  `anfs_tool_paths <tool>` and `anfs_config_declare`; a machine's values are `<tool>.local.env`'s.
  What the code reads with a default but is no setting (a test hook, an internal switch, a per-run
  value) goes under the file's `# --- Internal ---` heading, one `# NAME: why` line each.
- MUST, when the tool installs things on someone's behalf, record who asked (`by:`, through
  `lib/anfs/record.sh`) and remove a thing only when nobody asks for it any more.
- MUST merge and show a cascade through `lib/anfs/layers.sh` (AGENTS.md "Cascades: one library").

- SHOULD, for each kind of resource the tool reads from the sources (packages, containers, images,
  blueprints, targets...), give `[<kind>] path <name>` (`--grant read --result text`: the
  resource's directory, through the resolver; with no name, its default) and `[<kind>] cd
  [<name>]`, declared with `cli_cmd` and nothing else: no `cmd_` for it, no wrapper. Core's shell
  init reads the cd from the tool's `__schema` and gives the tool its function (`_anfs_cd`, which
  asks `path`; a tool's own function, when it must do more, calls `_anfs_cd_try <tool> "$@"`
  first); run as the binary, cli.sh says the function is missing and exits 69. A path that prints
  a file is `--file` and has no cd. Every argument of a cd or a path, and every one named for a
  kind, an id or a ref, completes (`complete_<word>`, `anfs_complete_kind`): validate's `cd` and
  `arg-kind` rows (AGENTS.md "Shell Integration"). A shell that was open before the cd existed
  still runs the binary: `ppm install` reloads the shell it runs in, any other open shell needs
  `zsrc` (zsh) or `. ~/.bashrc`; test `cd` in a fresh shell (`zsh -ic '<tool> cd <name> && pwd'`),
  never the one you started in.

### What it keeps (AGENTS.md "One tool keeps each kind")

- MUST keep only what its package declares (`meta.kinds[]`'s `files:` and `fields:`, `meta.keeps`,
  its XDG directories) and read another tool's records or state through that tool's `--json`
  commands, never its files, even to read them. If the command you need is missing, file it on
  that tool (an item) rather than reading around it.
- MUST declare in package.yml what the tool keeps, so validate can hold others to it: a record
  kind's `files:` and `fields:`, and `keeps:` for its store files, trailers and library.
- MUST NOT hand out a path to its own files in `--json` (a `file`, `manifest` or `<x>_file` key):
  hand out the fields, a record's body too. A record's path (`path`, a record kind's commands) and a
  validate row's `file` stay. The ratchet fails a new one (`<path>:<tool>:handout`).
- `anfs tool validate`'s `keeps` row and core's `tests/ownership.sh` find a hit; a known debt is a line
  of the checkout's `.ownership-allow` with the item that removes it, never a precedent.

### Calling other tools and containers (AGENTS.md "One tool keeps each kind", "Events")

The channel is by who calls (the person, 2026-12-30; anfs-lhj86). Each rule, then its example.

- MUST, in anfs's own tools, call another anfs tool's commands with `--json`, the tool's package
  in `depends:` (`tests/calls.sh` holds it), and read the result by key, never by column:

  ```bash
  REPLY=$(ppm list --json) && jq -r '.[] | select(.status == "installed") | .package' <<<"$REPLY"
  ```

- MUST, in a layer that consumes anfs (cnfs, a product, another organisation's tools), call anfs's
  tools through RPC (the toolkit API: `anfs rpc`, or an SDK over its socket), never their
  commands. Its methods are the commands (`rpc.discover` lists them, with their params). What RPC
  cannot carry yet is an item on anfs (the tool, or anfsd), never a workaround in the consumer:

  ```bash
  echo '{"jsonrpc":"2.0","id":1,"method":"pcm.container.list","params":{}}' | anfs rpc
  ```

- MUST put anything into another's container only through its bind hook, `pcm bind <container>
  --as <consumer> key=value...` (or `pcm.container.bind` over RPC), and take it out with `pcm
  unbind`: never write its `local.env` (the person's settings), its files or its volumes. A
  setting its hook lacks is asked for on the container (an item), never written around it. The
  settings a hook takes are the container's declared `bind:` (`pcm show <container> --json`; `pcm
  help` for the shape), never read from the hook file:

  ```bash
  pcm bind telemetry --as myapp scrape=myapp:9394 --json    # its pairs: {"result":{...}}
  pcm unbind telemetry --as myapp scrape=myapp:9394         # when myapp is removed
  ```

- MUST NOT `pcm exec` (or `pcm shell`) into another's container from a tool, but to run what that
  container's README lists for consumers: `exec` is for a person and the container's own hooks.
  Anything else is a `bind` key (a token, a user) or the service's published API:

  ```bash
  pcm exec -s server authentik -- printenv AUTHENTIK_BOOTSTRAP_PASSWORD   # listed for consumers
  ```

- MUST log events only through `anfs_event_log <noun>.<verb> <subject> [key=value...]` (core's
  `lib/anfs/events.sh`): one event per completed change someone else may act on, once per thing,
  the verb past tense; never for a read, a `-n`, a poll, or what anfsd already logs (containers'
  lifecycle, runs, approvals). It writes the namespace of the organisation whose source holds the
  tool's package (`io.cnfs.*` for a cnfs tool): no namespace to pass, and the type never starts
  with an organisation's name:

  ```bash
  anfs_event_log release.made "$version" commit="$sha"    # a cnfs tool: io.cnfs.release.made
  ```

### Claims: who asked (catalog/05-records; tools stay stack-blind)

- MUST: a tool that installs things takes `--by <claim>` on `install` and `remove`, stores the label
  as given (default `manual`) and matches it as given on remove, dropping only that claim.
  The `claims` row looks at the use of claims (record.sh's `by:` functions, a `--by`), not at
  `source record.sh`: a tool that takes only record.sh's run lock or atomic writes is a `skip`.
- MUST NOT interpret a claim label, or know what a stack, a space or onboarding is: only the caller
  knows what its label means. No `stack:*)` case, no `test("^stack:")`.
- MUST: a tool that installs or removes through another tool passes `--by <its own label>` (anfs
  `stack:<id>`, wsm `space:<id>`). A forgotten `--by` fails safe (recorded `manual`, never removed
  unasked), which is why validate, not a runtime guard, enforces it.
- SHOULD take `--if-missing` where "make sure it is there" differs from install (what is installed
  is left as it is, and claimed).
- MUST keep `~/.local/lib/anfs/tools/<tool>/` one directory link (`links: [.local/lib/anfs/tools/<tool>/]`).
- MUST NOT write into `~/.ssh`, a source's checkout, or another tool's folders; MUST NOT print a
  secret (mask it, or say where it is); MUST NOT install software by hand: what the tool needs is
  declared in its `package.yml` (brew, cask, mise, depends) and ppm installs it.

### Tests (AGENTS.md "Testing")

- MUST test in a temp HOME with every XDG variable inside it, never the person's HOME, as the
  generated `tests/<name>.bats` does; stub what reaches the network.

### MAY

- A `bench/run` in the package (dev tooling, never installed) when a command's time matters: the
  release's perf step and `vrm perf list <release> --now` call it as `bench/run -r RUNS -d FIXTURES [-s SIZES]`
  and take its stdout, one `<benchmark> TAB <size> TAB <ms>` row each, the best of RUNS, each
  timed by the tool's own `--time` on a fixture of known size it makes (and keeps in FIXTURES).
  dsm's and wsm's are the examples (core's `lib/anfs/bench.sh` is the contract).
- A `status` command that ends with a summary and `next:` lines, as stack's cim does (the shape
  stays cim's until a second tool wants it in the library).
- `implode` (remove everything the tool put here).
