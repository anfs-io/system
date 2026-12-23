# agents

The agents door from another one (anfs-k61py; its name, anfs-mku3m). anfs has three front doors,
each a formula on `anfs-core` and an install script path: the agents door (`anfs-io/tap/anfs-agents`,
`install.sh`), the fleet door (`anfs-io/tap/anfs-fleet`, `install.sh --fleet`) and core alone
(`anfs-io/tap/anfs-core`, `install.sh --core`). Whichever came first, the others are packages, so
any order ends with the same machine:

```bash
install.sh --fleet              # Homebrew, anfs-fleet, anfs setup: the base and anfs/fleet
ppm install anfs/agents         # anfs-agents, then the agents layer: anfs/system and anfs/herdr

install.sh                      # Homebrew, anfs-agents, anfs setup: the base, anfs/system, herdr
ppm install anfs/fleet          # anfs-fleet (its brew:) and the fleet tool
```

Its name before anfs-mku3m was `anfs/anfs-temp`: that name stays in kernel as a stub
(`meta.renamed: agents`), and `ppm upgrade` folds an installed one into this one (ppm's
lib/ppm/rename.sh).

## What it does

- `brew: [anfs-io/tap/anfs-agents]`: the anfs-agents formula, which puts the agents layer's setup
  file in `<prefix>/share/anfs/setup.d/agents.yml`. Brewed only where anfs is Homebrew's; on a
  machine that runs anfs from a checkout (`anfs setup --dev`) ppm leaves it out and says so, and
  the checkout's own `distro/share/anfs/setup.d/agents.yml` is read.
- Its post_install runs what that file names, as `anfs setup` does: `stm install anfs/system -y`,
  then `ppm install -y anfs/herdr`. One there already is left alone.

## Undone

What the install added is recorded in `~/.local/state/anfs/agents` (one `stack <id>` or `package
<id>` line each; `~/.local/state/anfs/anfs-temp`, its name before, is moved there when next
read); `ppm remove anfs/agents` removes exactly those, last first (`ppm remove anfs/herdr`, then
`stm remove anfs/system`, which lets go of its claims only: a package someone else asked for
stays), and ppm uninstalls the anfs-agents formula when it brewed it. A reinstall (`ppm install
-r`) removes nothing; `anfs implode` removes the stacks and packages itself.

`ppm install -n anfs/agents` lists what the hook would install (its install_check), changing
nothing.

## Tests

`bats packages/agents/tests/agents.bats </dev/null`: the hook in a temp HOME, stm and ppm stubs
beside a fake prefix's setup file.
