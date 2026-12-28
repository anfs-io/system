# Space blocks

A space's `space.yml` is written by more than one tool. Its own keys are at the top, wsm's:
`id`, `repositories` and `sections` (the defaults for the spaces made below it). Then comes one
**block** for each package that reads a part of the file, keyed by the package's name, each under
its package's one-line comment:

```yaml
id: tkj76y3nfx
repositories:
  - {url: git@github.com:acme/docs, path: docs}

# psm: the agent skills installed in the space
psm:
  skills: [acme/brand]

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores: {docs: docs}

# agm: the space's coordinator, the routes that wake it, what its agents' sessions get, the hooks around them
agm:
  coordinator: {harness: claude}
  mcp: [{name: crm, url: "https://crm.example/mcp"}]

# anfsd: what the person is told of, who approves landing a run, what a dispatched run may reach
anfsd:
  approvals: {merge: person, install: person, push: person}
```

A block is the package's part of the file, and the package is its **contributor**. Inside
a block the keys are the package's own words, and only that package reads them; another tool
asks it, or takes the block from `wsm ls --json`'s `sections`. The blocks come in one order: wsm
(`on_enter`, `anfs`); what the space has: psm, dsm, pcm (containers), pmm (machines); who works
in it: agm (the coordinator, the hooks and MCP servers of agents' sessions), anfsd (approvals, access, rules); what
watches and reports: telemetry, rsm, cxm, hrm. `wsm validate` checks each block against its
package's schema, never the order.

When you make a space, every contributor gives its block, and you are asked only what that
package needs to know.

## Making a space

```sh
wsm create acme/marketing        # no questions: each package's default
wsm create -i acme/marketing     # each package asks its own questions, in turn
wsm create -v acme/marketing     # says which package wrote which block, and where its default came from
wsm section list acme/marketing   # what would be asked, and the defaults, without making anything
```

Without `-i`, each package takes its default, so `wsm create acme/marketing` just works. With `-i`,
each asks at the terminal: dsm whether the space keeps its own document store or uses its parent's,
psm which skills it installs (offering your sources' skills), agm which agents it runs and which
MCP servers their sessions get. wsm then writes the blocks in their order, each under its
package's comment, checks the result against the schemas and writes the file once. If a package
fails, or the result would not validate, nothing is written. Like `mv`, it is silent but for what
comes next (`next: wsm install ...`); `-v` says what it wrote. `--commit` commits the new
space.yml in its source.

A program (the dashboard's wizard) gives the answers instead of asking: `wsm section list <space>
--json` returns each block's questions and defaults, and `wsm create <space> --answers '{"dsm":
{"store": "own", "docs": "docs"}}'` makes the space from them, the answers keyed by block.

## Defaults for the spaces you make

A default comes from a `sections:` map, keyed by block, read in this order, each overriding the
one before:

1. the package's own default (most leave the block out: the space inherits it);
2. this machine's `~/.config/anfs/machine.yml`;
3. the organisation's `organization.yml`;
4. each ancestor's `space.yml`, the organisation's root first, the nearest last.

```yaml
# in acme's root space.yml: every space made below it installs this skill and gets this MCP server
sections:
  psm: {skills: [acme/brand]}
  agm: {mcp: [{name: crm, url: "https://crm.example/mcp"}]}
```

An ancestor's `sections:` is for the spaces made below it; its own blocks are its own.

## Writing a contributor

A package that reads a part of space.yml owns a block of it, keyed by its name, and declares it so
that `wsm create`, `wsm validate` and the dashboard can fill it in and check it. wsm never names the
packages: it calls whatever the installed packages declare. The contract is
`lib/anfs/sections.sh`:

1. Declare it in the package's `package.yml`, where the kinds are declared: `meta: {section:
   {schema: section.schema.yml}}`, the path of the block's schema, relative to the package's
   directory, and `command: true` beside it when the package's command gives the block (3). The
   block's key is the package's name (the part after `org/`), not the command's. One package owns
   a block: two installed packages of one name declaring one are refused.
2. Write the schema: JSON Schema (draft 2020-12) in YAML, `type: object`, the part wsm reads
   (`type`, `enum`, `pattern`, `minLength`, `properties`, `additionalProperties: false`,
   `required`, `items`, a `oneOf` whose branches differ by type). Its top-level `title` is the
   block's one-line comment, written above it as `# <package>: <title>` (a lowercase start, no
   full stop); its `properties` are in the order the block's keys are written. wsm composes it
   into space.yml's schema, and `wsm validate` checks the block against it; a block whose package
   is not installed on this machine is a warning, kept.
3. A package whose command says `command: true` gives the block's default and questions too. In the tool, source
   `sections.sh`, call `anfs_section_declare` before `cli_standard`, and define
   `section_default` (its built-in default, JSON; `null` leaves the block out),
   `section_questions` (a JSON array: `id`, `prompt`, `type` input, confirm, select or multi,
   `default`, `help`, `choices`, `when`; `_ANFS_SECTION_DEFAULT` is the default in force, a map or
   null) and `section_value <answers>` (the block from the answers, a JSON map; `null` leaves it
   out). They read nothing from stdin and write nothing.
4. The library gives the tool `<tool> section`: `--questions` (what it asks, and the block its
   defaults make: `{"key", "tool", "questions", "default"}`), `--answers JSON`, `-i` (asks at the
   terminal, on stderr), `--defaults JSON` (the default in force, which wsm passes from the
   cascade); otherwise it prints `{"key": "<package>", "value": <the block>}`. It is a read under
   the toolkit API: the write is `wsm create`.

A package without `command: true` (anfsd, cxm, rsm, hrm, pcm, pmm) declares its schema alone,
whatever command it has: nothing is asked of it, and `wsm create` leaves its block out. dsm (`stores`), psm (`skills`) and agm (`coordinator`, `mcp`) are the examples of contributors;
anfsd, cxm, rsm, hrm, pcm and pmm declare their schemas.

## The older shape

Each part used to be a top-level key (`skills:`, `stores:`, `agents:`, `mcp:`,
`coordinator:`, `approvals:`, ...). Those keys are now an error that names the key's block; `wsm
migrate <space>` rewrites a file into blocks, the comments moving with their keys, and `wsm
migrate -n` shows each file's diff first.
