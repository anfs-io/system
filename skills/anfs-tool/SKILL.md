---
name: anfs-tool
description: Write or change an anfs tool — a command a package puts in ~/.local/bin on core's libraries (cli.sh, table.sh, log.sh, paths.sh), such as ppm, pcm, tsm, ventoy or one of your own. Use when asked to make a new tool (`anfs tool new`), add or change a tool's commands, lists, settings, help or messages, or make `anfs tool check` pass. Not for a package that only ships config or software (pmm-images and pcm-containers cover definitions).
---

# Writing an anfs tool

An anfs tool is a package (`packages/<name>/` in a source) whose command is built on core's
libraries. Everything a person meets (help at four levels, the check of what was typed,
completion, `--json`, `-q`, `-v`, `--color`, the log, the exit codes) comes from the libraries;
the tool declares its commands once and writes the `cmd_` functions. **ppm is the reference for
what a person sees** (its help, lists, show and per-item output); the generator's template is the
reference for the code, small enough to read whole.

The levels are RFC 2119's: MUST, MUST NOT, SHOULD, MAY. The rules here point into core's
`AGENTS.md` (`~/.local/share/anfs/sources/core/AGENTS.md`); read the section named before
changing what it governs.

## 1. Generate

```bash
anfs tool new <name> --description "<name>: what it manages, one line"   # your own source
anfs tool new <name> --source <alias-or-dir>                              # another
ppm install <source>/<name>                                               # it works at once
```

It writes `package.yml` (a quoted description), `home/.local/bin/<name>` (a list through
`anfs_table`, `show`, the config group), `home/.config/<name>/<name>.env`, the completion line in
`home/.config/sh/20-tools/<name>.sh`, `tests/<name>.bats` (a temp HOME, every XDG directory in
it) and a README. Its example items (files in `~/.local/share/<name>/items/`) are there to be
replaced with what the tool manages; keep the shapes. Commit it in the source (on a branch, where
the project works that way).

## 2. Check

```bash
anfs tool check <name>             # CHECK STATUS DETAIL; exit 1 on a fail
anfs tool check <name> --status=fail,warn
bats packages/<name>/tests </dev/null
```

`anfs tool check` runs the tool in a temp HOME and tests the mechanical MUSTs: package.yml parses,
the description is quoted and under 80 characters, the libraries and `cli_cmd`, every setting the
code reads is in `<name>.env` (and the config group with it), tests, completion, no `Error:`
lines, the help's sizes per level and its 80 columns, the bare help's time, an unknown command,
`--json` valid, a list in 80 columns, no colour when piped. Run it after every change to the
tool; a `fail` is not done.

## 3. The rules that need judgement

### The command line (AGENTS.md "The Command Line")

- MUST declare every command once (`cli_cmd`, `cli_group`), with a summary under 72 characters
  that stands alone; never parse its own options or write a second-level `case`.
- MUST set `CLI_DESCRIPTION` and `CLI_COMMON` (3-6 common commands for the bare overview).
- MUST put a concept longer than `--help`'s 80 lines in a help topic (`cli_topic`, `topic_<name>`),
  never in `cli_help_epilogue`, which is a line pointing there.
- MUST NOT read the network, pull a source or change anything for help (`cli_wants_help`).
- SHOULD give every command that takes an argument an example (`--example`).
- SHOULD share command names with sibling tools where the meaning is the same (`list`/`ls`,
  `remove`/`rm`, `show`, `install`, `path`, `cd`, `validate`, `implode`; `-y`, `-f`, `-n`), and
  only then: a different meaning gets a different name.
- MUST ask (`anfs_confirm`) before what destroys or replaces something, or acts on more than was
  named; `-y` skips it. MUST keep the exit codes AGENTS.md lists (64 usage, 69 missing, 73 exists,
  77 needs a terminal).

### Lists and output (AGENTS.md "Lists and --json", "Messages, Debugging and the Log")

- MUST print every list through `anfs_table` from a `--table` declaration; the first column is
  the thing (`source/name` when it comes from a source), `STATUS` second where there is a state.
- MUST keep a list's default columns to what fits 80 columns; a long value (a URL, a path, a key)
  is `--json` or `--columns` only. SHOULD have at most 5 default columns.
- MUST NOT rename or remove a `--json` key another tool may read; a tool reads another's list with
  `--json`, never by column.
- MUST say an action as ppm install does: what is about to happen (when more than was named), one
  `anfs_item` per thing, `anfs_summary` when more than one or one failed, `anfs_next` when a next
  step is obvious. MUST run a child (brew, git, podman, npm) through `anfs_run`: its output never
  reaches the terminal at default verbosity.
- MUST speak through `anfs_info`, `anfs_note`, `anfs_warn`, `anfs_die`/`anfs_fail` (and the
  `_next` forms): one line, `<tool>: <what is wrong>`, paths in `~` form (`anfs_display`). MUST NOT
  `echo "Error: ..."`, print banners (`==`), or "Done!".
- MUST leave colour to the libraries (only on a terminal; `NO_COLOR`, `--color`); the word is
  always there.

### Where things go (AGENTS.md "Where files go", "Configuration", "Records", "Linking")

- MUST read definitions only from the sources (`lib/anfs/catalog.sh`), plus the tool's `local`
  source (its config directory), and resolve a bare name to the highest-priority source's.
- MUST put each file by what it is: CONFIG only what the person declared (never as a side
  effect), STATE what the tool recorded, DATA what it manages, CACHE what can be rebuilt.
- MUST document every setting in `<tool>.env` (`#NAME=default`, the tool's prefix) and call
  `anfs_tool_paths <tool>` and `anfs_config_declare`; a machine's values are `<tool>.local.env`'s.
- MUST, when the tool installs things on someone's behalf, record who asked (`by:`, through
  `lib/anfs/record.sh`) and remove a thing only when nobody asks for it any more.
- MUST keep `~/.local/lib/<tool>/` one directory link (`links: [.local/lib/<tool>/]`).
- MUST NOT write into `~/.ssh`, a source's checkout, or another tool's folders; MUST NOT print a
  secret (mask it, or say where it is); MUST NOT install software by hand: what the tool needs is
  declared in its `package.yml` (brew, cask, mise, depends) and ppm installs it.

### Tests (AGENTS.md "Testing")

- MUST test in a temp HOME with every XDG variable inside it, never the person's HOME, as the
  generated `tests/<name>.bats` does; stub what reaches the network.

### MAY

- A `status` command that ends with a summary and `next:` lines, as stack's cim does (the shape
  stays cim's until a second tool wants it in the library).
- `cd` (a `cmd_cd` that says the shell function is missing, and a wrapper through `_anfs_cd` in
  the package's `20-tools/<name>.sh`) and `implode` (remove everything the tool put here).
