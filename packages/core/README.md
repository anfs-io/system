# core — anfs's own package (anfs/core)

What of anfs goes in your home. The `anfs` command, `ppm` and the library every tool sources are
the installed anfs's (core's `distro/`, which the `anfs-core` formula installs: `<prefix>/bin/{anfs,ppm}`,
`<prefix>/lib/{anfs,ppm}`; `ANFS_LIB` names another library, for every tool and, from
`anfs.local.env`, the services):

Its name before anfs-mku3m was `anfs/anfs` (anfs is the umbrella's name: the brand, the
organisation, the `anfs` command). That name stays in kernel as a stub (`meta.renamed: core`) for
the transition, and `ppm upgrade` folds an installed `anfs/anfs` into this one, its record and
links, no hook (ppm's `lib/ppm/rename.sh`). A person's layer of it (`<you>/anfs`, your
`anfs.env`) is renamed in its own repo: `git mv packages/anfs packages/core`. What it links keeps
its paths (`~/.config/anfs/anfs.env`, the git hook piece `~/.local/lib/anfs.d/anfs`, so `git config
anfs.hook.anfs off` still skips it).

| Where | What |
| --- | --- |
| `anfs` (the installed anfs's) | `anfs setup` (clones the sources and installs the base, anfs/ppm, anfs/core, anfs/linger, anfs/updater and anfs/updates, whatever the door: install.sh's last step), `anfs organization`, `anfs source` (and `anfs source install <source>`; `anfs source path|cd [source]` a source's clone, `cd` through the `anfs` shell function; `anfs source push [source...\|--all] [-n]` pushes the current branch of each source ahead of its upstream, plain `git push`, one row each), the stacks (`stm list|show|install|remove|path`), `anfs implode`, `anfs iso` (the `iso` tool below) |
| `lib/anfs/` (the installed anfs's) | the libraries every tool sources: `platform.sh` (`platform`, `os`), `link.sh`, `manifest.sh` and `files.sh` (how packages and spaces are placed: links, `links:`/`files:`/`platforms:`, copies), `paths.sh` (where everything lives, and every tool's settings: `anfs_load_conf`), `sources.sh` (the organisations and their sources), `rename.sh` (moving a source: a checkout's new place through every record and link), `repo.sh` (one clone at one path: clone, state, pull, ssh, push; and the `push` command `anfs source` and `wsm repo` share), `resolve.sh` (the one lookup library: finding resources in a tool's local origin and the sources, ordering them by dependency), `stacks.sh` (stacks: the manifest, install and remove, the record), `iso.sh` (the ISO store, its catalog and the `iso` commands) |
| `~/.config/anfs/machine.yml` | this machine's organisations, written by `anfs organization` and `anfs source` only (below, "Organisations and sources"); `~/.config/anfs/organizations/<org>.yml`, their organization.yml files, links `anfs source pull` makes; the tool's own list is `lib/anfs/machine.yml` (the installed anfs's, read-only) |
| `~/.config/anfs/anfs.env` | anfs's own settings (`ANFS_*`, shared by the tools) and Homebrew's, each documented with its default; each tool ships its own `~/.config/anfs/tools/<tool>/<tool>.env` |
| `lib/anfs/git-hooks/` | the git hook runner: the repo's own `.git/hooks/<hook>`, then each tool's `git check <hook>` (pre-commit: the tools whose kinds the index changes, their validate --staged), then each package's piece, `~/.local/lib/anfs.d/<package>/hooks/<hook>` (`git config anfs.hook.<package> off` skips one); anfs/core's is pre-commit (bands, the layering check where a repo has `.layering-allow`, the ownership check where it has `.ownership-allow`; a manifest is its tool's check, `ppm git check pre-commit`); no pre-push piece (versions are set at a release: anfs-0iq1y) |
| `~/.config/sh/10-lib/anfs.sh` | the shell wrapper that reloads the shell after `anfs source install` and `update` (stm's is anfs/stm's) |
| `lib/anfs/shell.sh` | the shell loader, `anfs_shell_load <root> <shell> [band...]`: a root's `{sh,<shell>}/<band>/` snippets band by band (the one place the band order is written); `anfs shell init <zsh\|bash>` prints the line an rc evals to run it over `~/.config`, with Homebrew's environment and `~/.local/bin`. install.sh puts that line in the login shell's rc (a marked block; `anfs implode --all` takes it out); anfs's commands write into no rc |

`anfs notification send "<title>" "<message>"` is the toolkit's one notifier: an OS notification to you at
this machine, through `ANFS_NOTIFY_CMD` when it is set (run by `sh`, the text in `ANFS_NOTIFY_TITLE`
and `ANFS_NOTIFY_MESSAGE`, never on its command line), else terminal-notifier when it is on PATH
(preferred: osascript exits 0 even when macOS hides its notification) or osascript on macOS, and
notify-send with your session bus on Linux. `ANFS_NOTIFY=off` drops them on this machine. Each one
sent, dropped or failed is a line of the log with the reason (`anfs logs anfs`); `-n` says which
channels it would use. anfsd runs it for the bus's events a space turns on in its `anfsd.routes`
(`- {on: run.failed, notify: person}`): none is on until a space does (anfs/anfsd's README).

It also pushes to each browser that asked for one (Web Push: the ui's Notify me here, on the Mac,
Debian or the phone's Home Screen app), carrying only the title and `--link` (a page of the ui,
default `/`), encrypted for that browser, through its push service (`ANFS_NOTIFY_PUSH_HOSTS`).
`anfs subscription list|create|remove` are those browsers, this host's state
(`~/.local/state/anfs/notify/subscriptions/`); `anfs notification show` the channels and the VAPID
public key a browser subscribes with. The VAPID key pair is read by name,
`ANFS_NOTIFY_VAPID_PUBLIC_KEY` and `ANFS_NOTIFY_VAPID_PRIVATE_KEY` (base64url, raw), from the
environment, else `$ANFS_SECRETS_CMD get <name>` (your secrets manager's command): never a file of
anfs's. A subscription its push service says is gone is removed, and logged.

`anfs secret` is the secrets contract, every tool's one way to a secret (`lib/anfs/secrets.sh`;
the guide: `docs/guides/secrets.md`): `get <org>/<name>` (the value alone on stdout), `exec
<name>... -- <cmd>` (each in a variable, its name upper-cased with `-` as `_`, or `VAR=<name>`),
`set` (the value from stdin or a hidden prompt, never an argument), `export <name>...` (the
active organisation's values of several names in one call, `NAME=value` and a NUL each, the names
it does not hold left out; 1 when none is here: what a command's wrapper asks before it starts)
and `reader list|add|remove <org>`. `<org>/<name>` is an organisation's secret, a bare name the
person's own. Core names no secrets manager: the answer comes from `ANFS_SECRETS_CMD` (anfs.env), else the one package that
ships `~/.local/lib/anfs.d/<package>/secret` (anfs/vsm's: age-in-git, each organisation's
`secrets/secrets.toml` in its `.anfs`). Exits 0, 1 not found, 64 usage, 69 unavailable, 77 locked;
it never asks (stdin closed) and never hangs (`ANFS_SECRETS_TIMEOUT`, 20 s: the adapter and what it
started are stopped, 77). The toolkit API never runs it (`--grant terminal`). A tool reads one with
`anfs_secret_get <name>` (REPLY; the adapter's stderr never relayed).

`anfs rpc [--grant read|write]` is the toolkit as an API, for a program (the dashboard) rather
than a person: JSON-RPC 2.0, a request per line on stdin, a response per line on stdout
(`{"jsonrpc":"2.0","id":1,"method":"ppm.list"}`; `"streaming":true` makes a streaming call, each line as it comes,
`"yes":true` answers yes). Each tool's commands are its methods, with params by name; `rpc.discover`
lists them all (an OpenRPC document, each with its grant, its tool, package and source, its
result, and whether it is `stable` or `experimental`, `cli_cmd --stable` saying so; each tool's
summary). Every method is experimental for now: it may change in any release. A stable one
breaks only with a release note before 1.0, and only in a major release from 1.0. It runs only the toolkit's tools, and
the tools of a package that opens them (`meta: {rpc: true}`), never a shell; a write needs `--grant
write`, and which commands are reads each tool declares (`cli_cmd --grant read`); one that needs a person
at a terminal (`cli_cmd --grant terminal`: signing in) is never run, and is error 77 with the command to
run. `anfs.call.create` responds at
once and runs its calls after the connection is gone, in order, each only when the one before
succeeded (the dashboard's Restart stops the very container that asked); `anfs.call.show` says how
they went (`running`, `ok`, `failed` with the error); `anfs.version.show` the installed versions, and
`version`, the API's, which an SDK checks. Its socket, socket-activated
(launchd, systemd), puts it in reach of a container whose `container.yml` asks for it (`toolkit:
read` or `toolkit: write`). `anfs help rpc`; core AGENTS.md, "The toolkit API", has every rule.

It depends on `ppm` (what `anfs source install` and the stacks run) and nothing else. The rest of
the toolkit — `pcm`, `psm`, `wsm` and the `podman`, `varlock` and `node` they run on — is the stack
`anfs/system`: `stm install system` installs it (install.sh does), `anfs implode` removes it.

**Customizing it.** Your own repo's `anfs` package (`<you>/anfs`, which `anfs setup` creates; `<you>` is its
name, never `user`) is
a layer of this one: an `anfs.env` there would replace this one whole. Your sources are never in a
package: they are `~/.config/anfs/machine.yml`, written by `anfs organization` and `anfs source`. This machine's values go in `~/.config/anfs/anfs.local.env` (each tool's in
`~/.config/anfs/tools/<tool>/<tool>.local.env`). The environment wins over both files. `anfs config list`
shows anfs's settings and where each is from, `anfs config list --all` every installed tool's, and
`<tool> config set NAME=value` writes that tool's local file. `ANFS_COMMIT=auto` there makes every command that
writes into a source commit what it wrote, as `--commit` does (`--no-commit` for one run);
`ANFS_COMMIT_TRAILERS` the trailers those commits carry (docs/reference, "What every tool takes").

**Organisations and sources.** Three layers, merged lowest first (`lib/anfs/sources.sh`): the
tool's own list (`lib/anfs/machine.yml`: anfs-io's organisation `anfs`, read-only, a release
changes it), each organisation's `organization.yml` (at the top of its `.anfs` repo, linked as
`~/.config/anfs/organizations/<name>.yml` by `anfs source pull`), and this machine's
`~/.config/anfs/machine.yml`, written only by `anfs organization` and `anfs source`:

```yaml
organizations:
  rjayroach: {resolve: auto, priority: 1}
  lgat: {origin: lgat-io, priority: 2}
  anfs:
    sources:
      kernel: {ref: v0.50.0}        # an override of the tool's own source
```

An organisation's `organization.yml` names it and lists its sources, complete:

```yaml
name: anfs
sources:
  anfs: {origin: .anfs}
  kernel: {origin: system}
  extensions: {origin: anfs-extensions}
```

Keys of an organisation: `origin` (its GitHub owner; default its name), `resolve` (`auto`: a bare
name may reach it; `explicit`, the default: only a full name, `lgat/solana`), `priority` (lower
wins; none: after every numbered one, the tool's own last), `ui` (`true`: the ui shows it). Keys of
a source: `origin` (its repository at the owner, default its label; with a `:` or `/`, a URL or a
directory), `ref` (a tag or a branch `anfs source pull` checks out), `clone` (`false`: declared,
not cloned here). Every organisation has its default source `<org>/anfs` (its `.anfs`, at
`sources/<org>/anfs`); the others are `<org>/<label>` at `sources/<org>/<label>`. An organisation
is known by its own name everywhere (`name:` in its `organization.yml`, else its GitHub owner):
`anfs source pull` refuses one this machine lists under another. `anfs organization show` is the
merged view, each value's layer in a comment (`--json` without); `anfs organization list` and
`anfs source list` (`--json`: layer, organization, origin, clone, ui, resolve, priority) the rest.

Commands: `anfs organization create <name> [<origin>] [--resolve auto] [--priority n]` (clones its
`.anfs` and what it declares; a checkout already at `sources/<name>/anfs` is used as it is),
`remove`, `list`, `show`, `set <name> origin|resolve|priority|ui <value>`, `migrate`; `anfs source
add <org>/<label> [<origin>]`, `remove` (a declared one: `clone: false`), `list`, `show`, `set
<org>/<label> origin|ref|clone <value>`, `update`, `push`, `ssh`, `install`. An empty value takes a
key off. Each change is an event: `organization.created|removed|updated`,
`source.created|removed|updated|pulled`.

**Following a tag or a branch.** `anfs source update anfs/kernel ref=v0.50.0`: `anfs source pull`
then fetches the tags (those the remote deleted pruned) and checks the tag out detached, or a
branch tracking origin's. With no ref a source is on its default branch (one left detached goes
back). A detached source with commits no branch or tag has is not moved: they are named, with how
to keep them. This is how a host follows anfs's stable release while another stays on main.

Jobs (`agm job`: worktrees under `<work>/<job>/`, on one branch) are agm's since anfs-x11ls
(anfs/agm's README, "Jobs: agm job"); `ANFS_JOB=<job> <tool>` (a job's copy of a tool) stays
core's (`lib/anfs/job.sh`).

`tests/` holds the bats suites for `lib/anfs` (see AGENTS.md, Testing); the end-to-end round
trips are in the anfs-dev source.

**Events** (`lib/anfs/events.sh`): `anfs_event_log` appends one CloudEvent per line to
`~/.local/state/anfs/events/<space id>/<YYYY-MM>.jsonl` (`host/` outside any space); `anfs organization` and `anfs source` `organization.created|removed|updated` and `source.created|removed|updated|pulled` (the merged view, last seen in `$XDG_STATE_HOME/anfs/sources.view`), ppm `package.*`. `anfs event ls [SPEC...] [--all]` reads every space and
the machine scope (SPECs resolved by wsm), with `--type`, `--subject`, `--since`, `--by`, the page
by id (`--limit`, `--after` a page's `next_cursor`), `--json`, and `-f [--once]` to follow or wait. `ANFS_EVENT_LOG=off` turns it off. AGENTS.md "Events".
