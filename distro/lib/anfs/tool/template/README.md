# {{tool}}

{{description}}

```bash
{{tool}}                     # the overview; -h every command, --help the details
{{tool}} list                # the items: ITEM STATUS DESCRIPTION (--json: and their paths)
{{tool}} show <item>         # one item
{{tool}} config list         # the settings ({{TOOL}}_STALE_DAYS), and where each is from
#{{if records}}
{{tool}} install <item>...   # make items, recording who asked (--by <label>; manual when none)
{{tool}} remove <item>...    # let go: an item goes once nobody asks for it
#{{end}}
```

An item is a file in `~/.local/share/anfs/tools/{{tool}}/items/`, its first line the description; one not
changed for `{{TOOL}}_STALE_DAYS` days (30) is `stale`. That is the generator's example: replace
it with what {{tool}} manages.
#{{if records}}

Who asked for each item is recorded (core's `lib/anfs/record.sh`) in
`~/.local/state/anfs/tools/{{tool}}/installed/<item>.yml`. `--by` is the caller's label: {{tool}} stores it
as given and matches it as given on remove, and never reads meaning into it (a stack, a space,
onboarding: only the caller knows). A tool that installs through another passes its own label.
#{{end}}

- Settings: `~/.config/anfs/tools/{{tool}}/{{tool}}.env` documents each; this machine's values go in
  `{{tool}}.local.env` beside it (`{{tool}} config set NAME=value`).
- Tests: `bats tests/{{tool}}.bats </dev/null` (a temp HOME; `ANFS_TEST_LIB` points at a core
  checkout's `lib/anfs`, else the installed one).
- `anfs tool validate {{tool}}` checks it against the standard (core's AGENTS.md, "The Command Line").
