# anfs-temp

The anfs door from the fleet one (anfs-k61py). anfs and fleet are two front doors over core: each
has a formula (`anfs-io/tap/anfs`, `anfs-io/tap/fleet`, both on `anfs-core`) and an install
script path (`install.sh`, `install.sh --fleet`). Whichever came first, the other is a package,
so either order ends with the same machine:

```bash
install.sh --fleet              # Homebrew, the fleet formula, anfs setup: the base and anfs/fleet
ppm install anfs/anfs-temp      # the anfs formula, then the anfs layer: anfs/system and anfs/herdr

install.sh                      # Homebrew, the anfs formula, anfs setup: the base, anfs/system, herdr
ppm install anfs/fleet          # the fleet formula (its brew:) and the fleet tool
```

The name is the person's, temporary until the rename after the cutover.

## What it does

- `brew: [anfs-io/tap/anfs]`: the anfs formula, which puts the anfs layer's setup file in
  `<prefix>/share/anfs/setup.d/anfs.yml`. Brewed only where anfs is Homebrew's; on a machine that
  runs anfs from a checkout (`anfs setup --dev`) ppm leaves it out and says so, and the checkout's
  own `distro/share/anfs/setup.d/anfs.yml` is read.
- Its post_install runs what that file names, as `anfs setup` does: `stm install anfs/system -y`,
  then `ppm install -y anfs/herdr`. One there already is left alone.

## Undone

What the install added is recorded in `~/.local/state/anfs/anfs-temp` (one `stack <id>` or
`package <id>` line each); `ppm remove anfs/anfs-temp` removes exactly those, last first (`ppm
remove anfs/herdr`, then `stm remove anfs/system`, which lets go of its claims only: a package
someone else asked for stays), and ppm uninstalls the anfs formula when it brewed it. A reinstall
(`ppm install -r`) removes nothing; `anfs implode` removes the stacks and packages itself.

`ppm install -n anfs/anfs-temp` shows the package only: ppm's plan runs no hook, so the stack and
herdr it would install are this README's, and the install's note says what it did.

## Tests

`bats packages/anfs-temp/tests/anfs-temp.bats </dev/null`: the hook in a temp HOME, stm and ppm
stubs beside a fake prefix's setup file.
