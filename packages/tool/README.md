# tool — writing tools

For a developer: anyone writing tools and packages, for anfs or in a source of their own. A
consumer's machine has none of it, so its `anfs -h` stays short. Each command is an
`anfs-<name>` that `anfs <name>` runs (core AGENTS.md, "From packages"), on core's libraries.

| Command | What |
| --- | --- |
| `anfs tool new <name>` | a new tool to the standard (core's `lib/anfs/tool.sh`, its `tool/template`) |
| `anfs tool validate <package>...` | the standard's mechanical rules: THING RULE STATUS DETAIL, the validate group's (the anfs-tool skill has the rest) |
| `anfs callback list` | who listens to which tool's callbacks (core's `lib/anfs/callbacks.sh`); whether a ppm listener's package is installed is ppm's library's `ppm_installed` |

And bats (`bats-core`), which runs a package's tests.

```bash
stm install anfs/tool    # the package and the anfs-tool skill
ppm install anfs/tool    # the package alone
```

The benchmark set by hand is vrm's (`vrm perf <release> --now`); the git hooks are core's
(core AGENTS.md, "Git hooks").

Its tests: `bats packages/tool/tests/<file>.bats </dev/null`, on this checkout's core.
