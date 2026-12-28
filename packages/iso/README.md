# iso — the ISO catalog and the store

`iso` keeps the ISOs and cloud images every tool shares: the catalog (each source's
`isos/isos.yml` and your `~/.config/anfs/isos.yml`) and the store (`$ANFS_CACHE_ISOS_HOME`), each file
pinned by its sha256. pmm (a machine's install media, an image's cloud image) and ventoy (a USB
stick's ISOs) use the same files, through core's `lib/anfs/iso.sh`, and depend on this package.

| Command | What |
| --- | --- |
| `iso ls`, `iso catalog show <id>` | what the store has, an entry of the catalog |
| `iso pull <id>...`, `iso rm`, `iso prune` | download into the store (checked against the sha256), remove, prune old versions |
| `iso path <id>` | the file in the store |
| `iso catalog create`, `iso catalog pull` | an entry in your catalog, each product's newest release found |
| `iso catalog ls\|rm`, `iso source ls\|path\|cd` | the catalog and the files it comes from |

`anfs iso ...` is `iso ...`. `ANFS_ISO_ARCH` (amd64, arm64) picks the architecture an id means.
Tests: `bats packages/iso/tests </dev/null`.
