# Reference

Each tool's reference is its package's README, kept beside its code. This page indexes them; it
copies nothing. A tool's built-in help is the other reference: `<tool> help`, `<tool> help
<command>`, `<tool> help <topic>`.

## What every tool takes

Every tool reads its command line the same way, so these work everywhere: `-h` and `--help` (and
`<tool> <command> --help`), `--json` (a list as JSON, an action as JSON Lines), `-q` (only errors,
warnings and data), `-v` (the output of what it runs), `-y` (asks nothing), `-i` (asks for what
you left out), `-n` where a command can say what it would do, and `--color=auto|always|never`.

Before the command, `-d` (debug output), `--trace` (every line the tool runs) and `--time`: how
long the command took, in milliseconds, and how long each step it reports took, on stderr (so
`--json` stays clean), and so does every tool it runs:

```
$ agm --time sync
  claude        hooks      claude settings: up to date (~/.claude/settings.json)  702 ms
  skills        synced     the user scope (psm apply)  685 ms
  space skills  synced     every installed space (wsm skill install)  2098 ms
  MCP servers   synced     every installed space (wsm mcp apply)  941 ms
Synced every harness in 5s
next: agm installation validate
agm: time: sync 4689 ms
```

On a terminal a step's time ends its line; piped, it is a line of its own (`agm: time: skills
synced 685 ms`). To keep it on, `anfs config set ANFS_TIME=1` (anfs.local.env); without it,
nothing is added. The summary's "in 4s" is the same either way.

A command that writes into a source (a new resource, a record, a space: `wsm create`, `wsm file adopt`,
`wsm repo move`, `anfs tool new`, `pmm image create --source`, `hrm create`, `hrm seat`, `ppm file adopt`
and `claim`) also takes `--commit`: once it has
succeeded, it commits what it wrote there, and only that, with a message saying what it did
(`hrm create acme/jdoe`). It commits on the source's current branch and never pushes. Without it, the
command says where to commit (`next: commit it in ~/... (--commit does it)`). A source in the
middle of a merge or a rebase, on no branch, or with one of those paths already staged is left as
it is, with a warning.

Settings are each tool's (`<tool> config list`); this machine's values go in
`~/.config/anfs/tools/<tool>/<tool>.local.env` (`<tool> config set NAME=value`), and the environment wins over
both. Two of anfs's apply to every tool that writes into a source:

- `ANFS_COMMIT=auto` makes `--commit` the default; `--no-commit` leaves one command's writes
  uncommitted. The default, `off`, commits only when asked.
- `ANFS_COMMIT_TRAILERS` puts trailers on those commits, `;` between them
  (`anfs config set 'ANFS_COMMIT_TRAILERS=Co-Authored-By: Jane <jane@example.com>'`); none by
  default.

## The toolkit (core)

| Tool or package | Reference | What it is |
| --- | --- | --- |
| `anfs` | [packages/core](../../packages/core/README.md) | the `anfs` command (sources, stacks, events, reports, the toolkit API) and the libraries every tool shares |
| `ppm` | [packages/ppm](../../packages/ppm/README.md) | the package manager: install and link packages from the sources |
| `pcm` | [packages/pcm](../../packages/pcm/README.md) | the container manager: podman compose services with their settings and dependencies |
| `pmm` | [packages/pmm](../../packages/pmm/README.md); `pmm help`, and its topics: `machines`, `projects`, `resource`, `networks`, `images`, `provisioners`, `builds`, `user-data` | the machine manager: VMs built from images, run on qemu or tart |
| `psm` | [packages/psm](../../packages/psm/README.md) | the personal skills manager: agent skills at the user scope, a source's linked live, the rest through the skills CLI |
| `wsm` | [packages/wsm](../../packages/wsm/README.md) | the work space manager: spaces from sources, linked into each organisation's `~/.local/share/anfs/organizations/<org>/spaces` |
| `dsm` | [packages/dsm](../../packages/dsm/README.md), [FORMAT.md](../../packages/dsm/FORMAT.md) | the document store manager: a space's document store, its items, documents, questions and register; their pages in the dashboard |
| `hrm` | [packages/hrm](../../packages/hrm/README.md) | the human resource manager: people's records, their identities and levels, and the seats they fill in a space |
| `dvm` | [packages/dvm](../../packages/dvm/README.md) | a host's record, its public keys and its joins to the hubs it shares spaces through, as their leaf (`anfs device`) |
| `rsm` | [packages/rsm](../../packages/rsm/README.md) | the report suite manager: a space's reports, its records checked against its repos, findings and counted scores |
| `vrm` | [packages/vrm](../../packages/vrm/README.md) | the release manager: a set of repos versioned, tagged and recorded together, and the pre-release between releases |
| `tsm` | [packages/tsm](../../packages/tsm/README.md) | an optional extension (`anfs package install anfs/tsm`): Tailscale, and tsm, which joins this machine to a tailnet from config and serves what a file declares |
| `iso` | `iso help` (anfs/iso; pmm and ventoy depend on it) | the ISO catalog and store that images and machines install from |
| nats | [packages/nats](../../packages/nats/README.md) | NATS with JetStream: the bus |
| `agm` | [packages/agm](../../packages/agm/README.md) | the agent manager: the harnesses agents run in, what each gets (instructions, skills, MCP servers, hooks), agents' sessions and each space's coordinator, the runs dispatch starts, and the messages for a space's coordinator and you (`agm message`) |
| anfsd | [packages/anfsd](../../packages/anfsd/README.md) | the service: ships events, dispatches agents, `anfs bus` |
| podman | [packages/podman](../../packages/podman/README.md) | podman and podman-compose, set up rootless |
| pmm-network | `pmm help networks` | what a Linux host needs for pmm's networks (libvirt, dnsmasq) |
| qemu, node, varlock | their `package.yml` | what pmm, psm and pcm run on |

| Container or image | Reference | What it is |
| --- | --- | --- |
| anfs-ui | [containers/ui](../../containers/ui/README.md) | the dashboard (Roda, Phlex, Puma); its plugins |
| `debian-13` | [images/debian-13](../../images/debian-13/README.md) | Debian 13 from Debian's cloud image |
| `debian-13-netinst` | [images/debian-13-netinst](../../images/debian-13-netinst/README.md) | Debian 13 from the netinst ISO (exports, hardware) |
| `fedora-44` | [images/fedora-44](../../images/fedora-44/README.md) | Fedora 44 from Fedora Cloud Base |
| `fedora-44-netinst` | [images/fedora-44-netinst](../../images/fedora-44-netinst/README.md) | Fedora 44 from the netinst ISO |

The tools' own skills are in [skills/](../../skills): `pcm-containers`, `pmm-images`,
`anfs-interactions`, `anfs-tool`, `dsm` (reading and writing a document store),
`hrm` (writing people's records and a space's seats), `dvm` (joining a host to a hub),
`anfs-ui-page` (a page of the ui), `orient` (learning a space: its store, the stores above it,
then search), `agm` (the hooks, the guard) and `cxm` (a space's context). The `system` stack links `anfs-interactions` and `dsm`;
the `bus` stack links `agm`, `dsm` and `orient` (a space that builds ui pages or reviews
outside projects declares `anfs-ui-page` or `project-eval` in its `space.yml`).
## The extensions source (`anfs/extensions`)

[anfs-io/anfs-extensions](https://github.com/anfs-io/anfs-extensions) groups its packages by category:
[ai](https://github.com/anfs-io/anfs-extensions/blob/main/docs/ai.md),
[pde](https://github.com/anfs-io/anfs-extensions/blob/main/docs/pde.md),
[pdt](https://github.com/anfs-io/anfs-extensions/blob/main/docs/pdt.md),
[utils](https://github.com/anfs-io/anfs-extensions/blob/main/docs/utils.md). `ppm show <package>` explains
any package, README or not. Other organisations publish theirs from their own `<GitHub owner>/anfs-extensions`
(`anfs source create <org>/extensions anfs-extensions`): rws's cim and pikvm, with the cim-lab stack
and the home-lab guide ([rws-io/anfs-extensions](https://github.com/rws-io/anfs-extensions)), Roteoh's gam
([roteoh/anfs-extensions](https://github.com/roteoh/anfs-extensions)), LGAT's solana, txtx, surfpool
and the solana-dev image ([lgat-io/anfs-extensions](https://github.com/lgat-io/anfs-extensions)). The packages
with a README:

| Package | What it is |
| --- | --- |
| [`1password`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/1password/README.md) | 1Password plumbing: the CLI, vsm's plugin, the ssh agent and token forwarding |
| [`bitwarden`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/bitwarden/README.md) | Bitwarden plumbing: the bw CLI, vsm's plugin, unlock and its session agent |
| [`claude`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/claude/README.md) | Claude Code (mise) and anfs's coordinator hooks |
| [`firstmate`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/firstmate/README.md) | Firstmate, a harness that runs and supervises crewmates, on herdr |
| [`fnox`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/fnox/README.md) | fnox, for secrets resolved per directory (1Password and others) |
| [`git`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/git/README.md) | git and gh, your git identity and GitHub account (git-account) |
| [`go`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/go/README.md) | Go and gopls, for building anfsd |
| [`herdr-app`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/herdr-app/README.md) | The Herdr desktop app on herdr-core: installed from its vendor script; it notifies of updates |
| [`herdr-tui`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/herdr-tui/README.md) | herdr's TUI, the terminal workspace with its own server (optional, untried) |
| [`herdr`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/herdr/README.md) | herdr-core (hc), terminals for agents that stay alive |
| [`nvim`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/nvim/README.md) | Neovim, with ripgrep, the tree-sitter CLI (builds parsers) and its plugin config |
| [`obsidian`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/obsidian/README.md) | Obsidian vaults (ovm) and the nvim plugin |
| [`oh-my-bash`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/oh-my-bash/README.md) | oh-my-bash, a theme, plugins and shell shortcuts, on anfs/bash |
| [`oh-my-zsh`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/oh-my-zsh/README.md) | oh-my-zsh, its plugins and the powerlevel10k prompt, on anfs/zsh |
| [`pmm-installers`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/pmm-installers/README.md) | pmm's installer kinds: truenas (TrueNAS installed through its installer's API) |
| [`remotefs`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/remotefs/README.md) | Named mounts of remote directories over ssh (remotefs) |
| [`ssh`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/ssh/README.md) | ssh keys (ssh-key), per-host config in ~/.ssh/config.d, and ssh events |
| [`ventoy`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/ventoy/README.md) | Ventoy USB sticks of bootable ISOs, copied from the ISO store (ventoy) |
| [`vsm`](https://github.com/anfs-io/anfs-extensions/blob/main/packages/vsm/README.md) | Your vaults and secrets for fnox, on any backend, a plugin per backend (vsm) |

| Container | What it is |
| --- | --- |
| [`authentik`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/authentik/README.md) | Self-hosted identity provider (SSO, OAuth2, OIDC, SAML) |
| [`cloudflared`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/cloudflared/README.md) | Cloudflare Tunnel connector, run by the cloudflare-tunnel edge |
| [`dockge`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/dockge/README.md) | Web UI for managing compose stacks |
| [`gitlab`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/gitlab/README.md) | GitLab CE, self-hosted git, merge requests and CI (on the shared postgres and valkey) |
| [`glitchtip`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/glitchtip/README.md) | Self-hosted error tracking (Sentry-compatible) |
| [`n8n`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/n8n/README.md) | Workflow automation |
| [`openbao`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/openbao/README.md) | The machine-secrets store (KV, transit, AppRole, audit); Raft, static seal, self-init, TLS, daily snapshots |
| [`penpot`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/penpot/README.md) | Penpot, the open-source design canvas (self-hosted, with its MCP server) |
| [`postgres`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/postgres/README.md) | The shared pcm postgres; dependents get their own database and login role |
| [`telemetry`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/telemetry/README.md) | Traces, metrics and logs (otel-collector, tempo, victoriametrics, victorialogs, grafana) |
| [`traefik`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/traefik/README.md) | Reverse proxy for pcm ingress |
| [`valkey`](https://github.com/anfs-io/anfs-extensions/blob/main/containers/valkey/README.md) | The shared pcm key-value store (Redis-compatible) |

| Image | What it is |
| --- | --- |
| [`app-host`](https://github.com/anfs-io/anfs-extensions/blob/main/images/app-host/README.md) | debian-13 with Docker Engine (Docker's apt repo), the user in docker; a Kamal target |
| [`proxmox`](https://github.com/anfs-io/anfs-extensions/blob/main/images/proxmox/README.md) | Proxmox VE 9 from Proxmox's ISO (automated installation); a lab node, amd64 |
| [`rails-dev`](https://github.com/anfs-io/anfs-extensions/blob/main/images/rails-dev/README.md) | debian-13 with anfs/ruby, anfs/rails (libpq and psql), anfs/node |
| [`router`](https://github.com/anfs-io/anfs-extensions/blob/main/images/router/README.md) | debian-13 as a router (nftables, keepalived, FRR, dnsmasq, WireGuard), unconfigured |
| [`truenas`](https://github.com/anfs-io/anfs-extensions/blob/main/images/truenas/README.md) | TrueNAS 27 installed through its installer's API; the lab's NAS, amd64 |

Stack's stacks: `telemetry` (Grafana and GlitchTip beside the uis); the lab host's, `cim-lab`, is rws's (`rws/cim-lab`); the agents and the dashboard are core's `agents` and
`ui` stacks. `stm show <stack>` lists what one installs. Stack's skills
are in [skills/](https://github.com/anfs-io/anfs-extensions/tree/main/skills): `bug-fix` (a space's
coordinator fixing a bug report through a subagent in a job), `domain-modeling`, `pim-blueprints`,
`project-eval`, `ruby-ui`, `ux-design`.

## Specs

- [anfs-io/events](https://github.com/anfs-io/events): the event format, types and subjects on
  the bus.
- [dsm's FORMAT.md](../../packages/dsm/FORMAT.md) (format 2.5): how a space's work is written
  down in its document store: units, items, documents, questions, the register's notices.
