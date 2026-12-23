# Space sections

A space's `space.yml` is written by more than one tool. wsm owns its id and its repositories;
the other keys each belong to the tool that reads them: `stores:` is dsm's, `skills:` psm's,
`mcp:` wsm's, `agents:` agm's. Each of those is a **section**, and the tool that owns it is its
**contributor**. When you make a space, every contributor gives its part, and you are asked only
what that tool needs to know.

## Making a space

```sh
wsm new acme/marketing        # no questions: each tool's default
wsm new -i acme/marketing     # each tool asks its own questions, in turn
wsm new -v acme/marketing     # says which tool wrote which section, and where its default came from
wsm sections acme/marketing   # what would be asked, and the defaults, without making anything
```

Without `-i`, each tool takes its default, so `wsm new acme/marketing` just works. With `-i`,
each asks at the terminal: dsm whether the space keeps its own docs store or uses its parent's,
psm which skills it installs (offering your sources' skills), wsm which MCP servers its agent
sessions get, agm which agents it runs. wsm then merges the sections, checks the result against
space.yml's schema and writes the file once. If a tool fails, or the result would not validate,
nothing is written. Like `mv`, it is silent but for what comes next (`next: wsm install ...`);
`-v` says what it wrote. `--commit` commits the new space.yml in its source.

A program (the dashboard's wizard) gives the answers instead of asking: `wsm sections <space>
--json` returns each section's questions and defaults, and `wsm new <space> --answers '{"stores":
{"store": "own", "docs": "docs"}}'` makes the space from them.

## Defaults for the spaces you make

A default comes from a `sections:` map, keyed by section, read in this order, each overriding the
one before:

1. the tool's own default (most leave the key out: the space inherits it);
2. this machine's `~/.config/anfs/machine.yml`;
3. the organisation's `organization.yml`;
4. each ancestor's `space.yml`, the organisation's root first, the nearest last.

```yaml
# in acme's root space.yml: every space made below it runs these skills and this MCP server
sections:
  skills: [acme/brand]
  mcp: [{name: crm, url: "https://crm.example/mcp"}]
```

An ancestor's `sections:` is for the spaces made below it; its own keys are its own.

## Writing a contributor

A tool that owns a top-level key of space.yml provides a contributor for it, so `wsm new` and the
dashboard can fill it in. wsm never names the tools: it calls whatever the installed packages
declare. The contract is `lib/anfs/sections.sh`:

1. Declare it in the package's `package.yml`, where the kinds are declared:
   `meta: {sections: {<key>: <tool>}}`. One tool owns a section: two packages declaring one key
   is refused, and so is a key wsm writes itself (`id`, `repositories`, `sections`).
2. In the tool, source `sections.sh`, call `anfs_section_declare <key>` before `cli_standard`,
   and define `section_<key>_default` (its built-in default, JSON; `null` leaves the key out),
   `section_<key>_questions` (a JSON array: `id`, `prompt`, `type` input, confirm, select or
   multi, `default`, `help`, `choices`, `when`) and `section_<key>_value <answers>` (the section
   from the answers, JSON). They read nothing from stdin and write nothing.
3. The library gives the tool `<tool> section <key>`: `--questions` (what it asks, and the
   section its defaults make), `--answers JSON`, `-i` (asks at the terminal, on stderr),
   `--defaults JSON` (the default in force, which wsm passes from the cascade). It is a read
   under the toolkit API: the write is `wsm new`.

dsm (`stores:`), psm (`skills:`), wsm (`mcp:`) and agm (`agents:`) are the examples; cxm's
`context:` registers the same way.
