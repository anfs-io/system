# dsmd

dsmd, the store engine kept resident (anfs-io/runtime; anfs-klmu0, anfs-sujq3): a service of yours
that keeps the document stores' indexes open and answers the store engine's reads on a socket.
Which reads is dsm's to say: its package.yml's `meta.served_by` names dsmd, its socket file
(`dsmd.sock`) and the methods (`dsm.record.list`, `record.show`, `record.resolve`,
`store.list`, `store.show`, `question.list`). `anfs __rpctable` gives anfsd each method's server and
the server's socket; anfsd forwards the method there and runs dsm, as without dsmd, when dsmd
refuses it or is down, so the answer is the same either way. `dsm.record.list {view: "wim"}` runs
the view wim declares (`dsm view list`) over dsmd's snapshot, as `dsm record list --view wim`
runs it over the index. dsmd has no write method.

How it works inside (the layers, a read's three paths and a write's, the index in memory and how
it stays true, anfsd's forward and version cache, the budgets and the numbers): anfs-io/docs
[`notes/dsmd-for-developers.md`](https://github.com/anfs-io/docs/blob/main/notes/dsmd-for-developers.md).

```bash
ppm install -n anfs/dsmd                 # the program, the service's file, how it is loaded, the scope
ppm install anfs/dsmd                    # the bus stack has it beside anfsd: stm install bus
anfs bus status dsmd                     # its service and whether its socket is up
ppm remove anfs/dsmd                     # the service, its state, its cache and the socket gone
```

## The program

No release of dsmd is pinned yet (a `pins.yml` here once there is one, as anfs/anfsd's). Until then
the install runs one built from a runtime checkout, named in
`~/.config/anfs/tools/dsmd/dsmd.local.env`:

```bash
ANFS_DSMD_BIN=~/.local/share/anfs/tools/dsmd/dev/dsmd
```

then `ppm install -r anfs/dsmd`. With neither, the install writes no service and says so: the
reads run the tools, and `stm install bus` still installs.

## The service and its socket

`io.anfs.dsmd` (launchd, macOS: KeepAlive, ThrottleInterval 10; its log
`~/.local/state/anfs/tools/dsmd/dsmd.log`) or `dsmd.service` (a systemd user unit, Linux:
Restart=on-failure, RestartSec=5; the journal), written by `lib/anfs/service.sh`, running
`<dsmd> serve --socket <path>` (runtime's `dsmd serve`, which reads the scope from machine.yml
itself). The path is the paths register's `socket` activity (`anfs path show socket
dsmd.sock`): `$XDG_RUNTIME_DIR/anfs/sockets/dsmd.sock` on Linux, the state base's
`~/.local/state/anfs/sockets/dsmd.sock` on macOS (it has no runtime directory). dsmd makes the
socket (0600) and its directory (0700) itself. Its own default is the same path (runtime
edbc7c3), so `dsmd call <method>` reaches the service with no `--socket`.

## The scope

One dsmd per user per host (one socket). What a read may see across stores is `machine.yml`'s
`dsmd.scope`: `host` (every store of the machine), `organisation` (the default: the stores of the
named store's organisation; another organisation's references read as unresolved) or `space` (the
store alone). No tool writes it; set it yourself:

```bash
yq -i '.dsmd.scope = "host"' ~/.config/anfs/machine.yml
ppm install -r anfs/dsmd
```

## Tests

`bats packages/dsmd/tests </dev/null`: the hooks in a temp HOME, launchctl and systemctl stubbed
(never this machine's), the bus status row from anfs/anfsd's anfs-bus.
