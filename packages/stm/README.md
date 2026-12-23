# stm — the stack manager

stm, the `stm` command, is the installed anfs's (core's `distro/bin/stm`, beside `ppm`, which the
`anfs` formula installs); its work is `distro/lib/anfs/stacks.sh`. This package is what of it goes
in your home: its completion, and the shell's config reloaded after an install or remove.
`anfs stack <command>` is the same line (anfs's Tools section).

A stack is `stacks/<name>/stack.yml` in a source: packages, skills, containers and machines to
install together, and the stacks it builds on (core AGENTS.md, "Stacks").

| Command | What |
| --- | --- |
| `stm list` (`ls`) | every stack in every source: STACK STATUS VERSION |
| `stm show <stack>` | its resources through the stacks it depends on, declared and actual |
| `stm install <stack>... [-y] [--build]` | the plan, asked, then each kind by its tool (claims `stack:<id>`) |
| `stm remove <stack>... [-y]` (`rm`) | what the install's record says it added, that nothing else holds |
| `stm path <stack>` | the stack's directory |

The records are `~/.local/state/anfs/stacks/<org>/<name>.yml`. Tests: `bats packages/stm/tests`.
