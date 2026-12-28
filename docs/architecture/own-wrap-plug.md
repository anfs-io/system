# What anfs owns, wraps and plugs

So you want to know whether anfs works with what you already use: your password manager, the
agent you prefer, the message bus your company runs, Docker rather than Podman. anfs stands on a
good deal of other people's software, and it meets each piece in one of a few ways. Knowing which
tells you what you can swap for your own, what is only a setting, and what is anfs's own and
stays as it is.

By the end of this page you will know, for each thing anfs stands on, whether you can bring your
own and how. You need nothing installed to read it; the [overview](overview.md) introduces the
tools named here.

## Four ways anfs meets what is under it

- **Own**: anfs is the thing itself, with no one else's software under it. That covers what anfs
  is for (spaces, agents' sessions and jobs, each space's coordinator and dispatch, the document
  store) and the agreements every tool keeps: the command grammar, the events, the toolkit API,
  the lists of kinds and paths (`anfs kind list`, `anfs path list`), and a space's `space.yml`.
- **Wrap**: anfs puts a thin layer of its own opinions over one program, chosen on purpose, and
  passes that program's own commands through. pcm, which runs your containers, wraps Podman; the
  bus wraps NATS JetStream; tsm, which puts your machines on a private network, wraps Tailscale.
  The program could be replaced one day, but there is never a choice of several.
- **Plug**: one anfs tool sets out a contract (what any implementation must do, said in anfs's own
  words), and each implementation is an adapter: a package of its own, which you install. anfs
  finds the adapters that are installed and never names one. vsm's secrets backends (1Password,
  Bitwarden) work this way, and so do agm's harnesses (Claude Code, OpenCode, Pi, bosun) and its
  session host.
- **Plug by protocol**: the contract is an open standard, so anything that speaks it works with no
  adapter at all: OTLP for telemetry, CloudEvents for events, JSON-RPC and OpenRPC for the toolkit
  API, Web Push for notifications, MCP for agents' tools, git and Markdown for the document store,
  compose files for containers. anfs prefers a standard to a contract of its own wherever one
  exists.

At the edge there is one more: a **bridge**. Where something outside anfs runs its own copy of a
thing anfs wraps (your organisation's own bus: Kafka, AMQP, a cloud's queue), anfs keeps its own
inside and a bridge package carries events across. None ships yet.

## How anfs chooses which

A thing is plugged only when all five of these hold; otherwise it is wrapped, or it is anfs's own.

1. **A second implementation is real**: someone will use it, and can be named: a project, an
   organisation, a partner, or a direction anfs has set itself. "Someday" is not enough.
2. **The implementations differ in code, not settings.** A Headscale server, to Tailscale's
   client, is another login server: a setting of the wrap. Approving a machine through
   Headscale's API is different code: a second adapter.
3. **The contract can be said in anfs's words**, not one program's. When the only honest contract
   would be one program's list of features (NATS JetStream's watched key-value buckets and durable
   consumers; Podman's machines and compose), it is a wrap.
4. **One anfs tool fronts it**, and everything else asks that tool, never an adapter: vsm for
   secrets, agm for harnesses and session hosts.
5. **It can be tested without the real program**: a fake adapter, and a conformance suite every
   adapter passes.

A contract has a cost, which is why anfs keeps wrapping wherever these fail:

- it is written with its first adapter and settled once a second exists;
- it holds everything any implementation can do, each adapter saying which of it it has; what an
  implementation lacks, the fronting tool keeps once in anfs's own records, and what none can do
  is reported as unsupported, never imitated;
- every new feature is decided once per implementation, and each adapter follows its program's
  releases.

A wrap still keeps one seam: the program is reached from one place in its tool, and its types stay
out of anfs's own interfaces, so that if a second implementation ever becomes real, the change is
in one place.

## What an adapter's package says

An adapter's package says what it is in its `package.yml`, under the tool that fronts the contract
and the contract's name:

```yaml
meta:
  vsm:                   # the tool that fronts the contract
    backend:             # the contract: here, a secrets backend
      name: bitwarden    # the name your records use (an account's type:)
      title: Bitwarden
      wraps: {command: bw, versions: ">=2025.1 <2026"}   # the program, and the versions it is tested on
      speaks: {1: [item_move, vault_stamp]}              # the contract's versions, and the capabilities it has
      priority: 10       # chosen when nothing names one
```

- **The adapter is a program** at `~/.local/lib/anfs/tools/<tool>/<contract>/<package>`, run with
  a verb (`--json` for its output); it exits 69 for a verb it does not do. It can be written in any
  language, and a test replaces it with a fake.
- **Which one runs** is in your own record: an account's type in vsm, a space's coordinator
  harness in agm. Where nothing names one, the installed adapter with the highest priority runs;
  a machine's setting overrides both.
- `ppm list --meta <tool>.<contract>` lists the installed adapters of a contract.

Today's packages do not all have this shape yet: their adapters are under
`~/.local/lib/<tool>.d/<package>/`, agm's are declared as `meta.harness` and `meta.session_host`,
and vsm's secrets backends are shell files vsm loads rather than programs. They move to the shape
above, all at once.

## The bus, and yours

Inside anfs the bus is NATS JetStream, a wrap: what anfs needs of it (buckets it watches, consumers
that remember where they were, one sender's permissions) is that program's own list of features,
and a contract over several buses would be the little they share. Your organisation's own bus is
met at the edge by a bridge, one package per kind of bus, through CloudEvents' own bindings for
Kafka, AMQP, MQTT and HTTP:

- **Events cross; state never does.** What anfsd keeps in the bus's buckets (the pause, what it
  has worked out from your files) stays on your hosts' NATS.
- **The bridge vouches for what it brings in**: it sends as a sender of its own, allowed only its
  layer's events, and says who acted.
- **Your tools and agents never talk to the bus.** They log their events, and anfsd ships them;
  so a bridge, or a change of bus one day, touches anfsd, the dashboard's reader and `anfs bus`
  only.

## Agent orchestrators

The agent orchestrator layer is anfs's own: agm, each space's coordinator, and dispatch. Swapping
in another agent orchestrator, such as FirstMate, Paperclip or Orca, would mean two coordinating
layers in one space; a space has one. Another orchestrator meets anfs instead:

- **below**, as a harness that can hold a space's coordinator (bosun is one);
- **above**, as a front end over the command line and the toolkit API, as the dashboard is;
- **beside**, in a project of its own, using anfs's packages, skills and documents.

## The whole picture

```mermaid
flowchart TB
  classDef own fill:#dfe9f7,stroke:#3b6db3,color:#111
  classDef wrap fill:#fdf0d5,stroke:#b5832a,color:#111
  classDef plug fill:#e3f3e1,stroke:#3d8b3d,color:#111
  classDef ext fill:#f2f2f2,stroke:#888,color:#111,stroke-dasharray:4 3

  subgraph CLIENTS["Clients: commands only, never files"]
    person["you: the command line"]
    ui["the dashboard<br/>plugins from packages"]
    front["other front ends<br/>beside, over the toolkit API"]
  end

  subgraph CONTRACTS["anfs's own agreements"]
    grammar["the command grammar"]
    rpc["the toolkit API: anfs rpc, OpenRPC, the SDK"]
    events["events: CloudEvents, the event log"]
    regs["the lists of kinds and paths"]
    conv["how a tool is written, the bash floor"]
  end

  subgraph CORE["core"]
    anfs["anfs, ppm, stm"]
    ppmmgr["brew, mise, apt, dnf<br/>(inside ppm)"]
  end

  subgraph AGENTS["agents"]
    wsm["wsm: spaces"]
    agm["agm: agent sessions, jobs, the coordinator, the guard"]
    anfsd["anfsd: dispatch, approvals, landing"]
    dsm["dsm: the document store"]
    wim["wim: items, units"]
    psm["psm, cxm, rsm, hrm, vrm"]
    nats["the bus<br/>NATS JetStream"]
  end

  subgraph COMMON["common"]
    pcm["pcm"]
    pmm["pmm"]
  end

  subgraph FLEET["fleet"]
    fleet["fleet, dvm"]
    tsm["tsm"]
  end

  subgraph EXT["extensions: adapters, found, never named"]
    harn["harnesses: Claude Code, Pi, OpenCode, bosun"]
    herdr["herdr: session host"]
    sec["1Password, Bitwarden<br/>secrets backends"]
    vsm["vsm"]
    cim["cim: OpenTofu, Ansible"]
    tel["telemetry: OTLP collector, Grafana"]
  end

  podman["Podman"]
  qemu["QEMU, tart"]
  tailscale["Tailscale"]
  orgbus["your organisation's bus<br/>Kafka, AMQP, a cloud's queue"]

  person --> rpc
  ui --> rpc
  front --> rpc
  rpc --> anfs
  rpc --> AGENTS
  anfs --> ppmmgr
  agm --> harn
  agm --> herdr
  wim --> dsm
  vsm --> sec
  pcm --> podman
  pmm --> qemu
  tsm --> tailscale
  fleet -->|"tailnet adapter"| tsm
  agm -. "events: the event log" .-> anfsd
  anfsd --> nats
  ui -. "reads" .-> nats
  nats -. "a bridge (none yet)" .-> orgbus
  anfsd -. "OTLP" .-> tel

  class grammar,rpc,events,regs,conv,anfs,wsm,agm,anfsd,dsm,wim,psm,ppmmgr own
  class nats,pcm,pmm,tsm,cim,tel wrap
  class harn,herdr,sec,vsm,ui plug
  class front,orgbus ext
```

Blue is anfs's own, amber a wrap over one program, green a contract with adapters, dashed outside
anfs. It shows what stands on what, not who calls whom: agm logs its events and anfsd ships them,
and nothing in agm talks to the bus.

## Every piece, as it is today

| What anfs stands on | Today | How anfs meets it | Bringing your own |
| --- | --- | --- | --- |
| Spaces, jobs, paths, kinds, the command grammar | wsm, agm, anfs | own | no: they are the agreements |
| The agent orchestrator (each space's coordinator, dispatch) | agm, anfsd | own | beside it, or as a harness |
| Documents | dsm: git and Markdown | own, by protocol | any editor reads and writes them |
| A document store's kinds of record | packages declare them (wim's items and units) | plug | a package of your own |
| Harnesses | Claude Code, OpenCode, Pi, bosun | plug | an adapter package |
| Session host | herdr | plug | an adapter package |
| Secrets backends | vsm: 1Password, Bitwarden | plug | an adapter package |
| Events | CloudEvents, in anfs's own profile | own, by protocol | anything that reads CloudEvents |
| The toolkit API | `anfs rpc`: JSON-RPC described by OpenRPC; the Ruby SDK | own, by protocol | any JSON-RPC client |
| Telemetry | OTLP into the telemetry service (Grafana and the stores under it) | by protocol, over a wrapped set of services | any OTLP backend, no adapter |
| Notifications | your desktop, Web Push, a command of your own (`ANFS_NOTIFY_CMD`) | by protocol, and a command | a setting |
| The bus | NATS JetStream | wrap | a bridge to yours (none ships yet) |
| Containers | pcm over Podman | wrap | no: compose files are the open format, and Podman speaks Docker's API |
| Virtual machines | pmm over QEMU and tart | wrap: two programs, one tool | no |
| An image's build steps | pmm runs a step by its file; installers are declared by packages | plug | a package of your own |
| The tailnet's client | tsm over Tailscale | wrap | no |
| The tailnet's control (approving machines) | dvm's tailnet adapter, over Tailscale's API | plug | an adapter package |
| Software and its package managers | ppm: brew, mise, apt, dnf | own | no |
| Infrastructure | cim over OpenTofu and Ansible | wrap (OpenTofu's providers are its plug) | an OpenTofu provider |
| Agents' skills | psm over the skills command; each harness a target | wrap; the targets plug | a harness brings its target |
| Dashboard pages | packages ship ui plugins | plug | a package of your own |
| The language floor | bash, Ruby for apps, Go for anfsd | own | no |
| git | stood on directly | own, as a choice | no |
