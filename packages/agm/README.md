# agm

agm, the agent manager: agents, harnesses, and their runs

```bash
agm                     # the overview; -h every command, --help the details
agm list                # the items: ITEM STATUS DESCRIPTION (--json: and their paths)
agm show <item>         # one item
agm config list         # the settings (AGM_STALE_DAYS), and where each is from
```

An item is a file in `~/.local/share/agm/items/`, its first line the description; one not
changed for `AGM_STALE_DAYS` days (30) is `stale`. That is the generator's example: replace
it with what agm manages.

- Settings: `~/.config/agm/agm.env` documents each; this machine's values go in
  `agm.local.env` beside it (`agm config set NAME=value`).
- Tests: `bats tests/agm.bats </dev/null` (a temp HOME; `ANFS_TEST_LIB` points at a core
  checkout's `lib/anfs`, else the installed one).
- `anfs tool check agm` checks it against the standard (core's AGENTS.md, "The Command Line").

