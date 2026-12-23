# iso — the ISO catalog and the store

`iso` keeps the ISOs and cloud images every tool shares: the catalog (each source's
`isos/isos.yml` and your `~/.config/anfs/isos.yml`) and the store (`$ANFS_ISO_HOME`), each file
pinned by its sha256. pmm (a machine's install media, an image's cloud image) and ventoy (a USB
stick's ISOs) use the same files, through core's `lib/anfs/iso.sh`, and depend on this package.

| Command | What |
| --- | --- |
| `iso ls`, `iso show <id>` | the catalog's ISOs and what the store has of each |
| `iso pull <id>...`, `iso rm`, `iso prune` | download into the store (checked against the sha256), remove, prune old versions |
| `iso path <id>` | the file in the store |
| `iso add`, `iso update` | an entry in your catalog, a newer release pinned |
| `iso catalog ls\|rm\|sources`, `iso src path\|cd` | the catalogs and where they are |

`anfs iso ...` is `iso ...`. `ISO_ARCH` (amd64, arm64) picks the architecture an id means.
Tests: `bats packages/iso/tests </dev/null`.
