# How the parts talk

anfs is many small programs: the tools you run (`anfs`, `ppm`, `wsm`, `dsm` and the rest),
anfsd running in the background, the dashboard, and the agents working beside you. They pass
word to each other in a handful of ways, and each way has one name. When this documentation, a
tool's help or the code says one of these words, it means that channel and no other.

| Channel | What it is | We say | Where |
| --- | --- | --- | --- |
| **Callbacks** | a tool runs the handlers other tools registered with it; at once, on this machine | a tool *invokes callbacks*; a listener *registers a handler* | `anfs callback list` lists them; the library's `anfs_callback_*` |
| **The event log** | a record of something that happened, appended to a space's log or this machine's | a tool *logs an event* | `~/.local/state/anfs/events/`; `anfs event ls` |
| **The bus** | NATS JetStream, stream `ANFS`: the event log shared across processes and machines | anfsd *publishes* events to the bus; a program *subscribes* | `anfs bus status` |
| **The toolkit API** | JSON-RPC 2.0, described by an OpenRPC document | a client *calls a method* and gets a result or an error | `anfs rpc`; the SDK; the dashboard |
| **Signals** | logs, metrics and traces, over OTLP | a service *emits signals* | the telemetry service, in Grafana |
| **Hooks** | a script a program runs at a fixed point of its own lifecycle | a program *runs a hook* | pcm's bind and upgrade hooks; an agent harness's hooks |

A few words follow from the table:

- **Publish** is the bus's word only. A tool logs an event; anfsd publishes it.
- **Emit** is the word for signals only: events are logged and callbacks invoked, never emitted.
- A callback and an event can share a name, `package.installed` say, because they tell the same
  moment two ways: one runs the listeners now, the other keeps the record. A callback is never
  sent anywhere.
- On the toolkit API, a call is a *request* with *params*; the *response* carries a *result* or
  an *error*; a long call is a *streaming call*, its output arriving as *JSON-RPC notifications* while it
  runs. *Read* and *write* are grants: what a client may call. On the dashboard, a *job* tracks
  one streaming call.
- The records you keep in a docs store have verbs of their own: you *create* an item, a question
  or an interaction candidate, you *ask* and *answer* questions, and a space *posts* a notice to
  its register.

## The picture

```mermaid
flowchart LR
  C["a client<br/>(the dashboard, an SDK program)"] -->|"calls a method<br/>(JSON-RPC)"| API["anfs rpc"]
  API -->|runs| T["a tool<br/>(anfs, ppm, wsm ...)"]
  T -->|"invokes callbacks"| L["listeners<br/>(psm, wsm ...)"]
  T -->|"logs an event"| LOG[("the event log<br/>a space's, or this machine's")]
  LOG -->|"anfsd publishes"| BUS{{"the bus<br/>stream ANFS"}}
  BUS -->|"subscribes"| C
  BUS -->|"subscribes"| D["anfsd's rules,<br/>agents"]
  S["services"] -.->|"emit signals (OTLP)"| TEL[("telemetry")]
```

## One flow, start to finish

Here is what happens when a program adds an organisation to this machine through the toolkit
API, as the dashboard or a script using the SDK would.

1. **A method is called.** The client sends `anfs.organization.add` with its params (the
   organisation's label and its GitHub origin) to the toolkit API's socket, which anfsd serves
   (`anfs rpc` on a pipe answers the same). It is a write method, so the client needs the write
   grant. anfsd runs exactly one process for it, `anfs organization add` with the arguments the
   params stand for; it keeps no logic of its own, and the client may keep its connection and
   send other requests while this one runs. Asked as a streaming call, each line the command prints comes back
   as a JSON-RPC notification while it runs; the response at the end carries the result, or an error with
   the exit code. On the dashboard, a job follows the call and shows its output as it grows.
2. **The tool does its work.** `anfs organization add` writes the organisation into
   `~/.config/anfs/machine.yml`, clones its `.anfs` repository and links its `organization.yml`.
3. **Events are logged.** Comparing the organisations and sources before and after, anfs logs
   one event for each change: `organization.added`, and `source.added` for each of its sources.
   They are appended to this machine's event log, since an organisation belongs to the machine,
   not to a space.
4. **anfsd publishes them to the bus.** anfsd watches the event log and publishes each new line
   to the stream `ANFS`, where every subscriber on this machine, and on any machine joined to it,
   can read it.
5. **Subscribers react.** The dashboard subscribes to the bus; when `organization.added` arrives
   it reads the sources again, and the new organisation appears without a refresh. anfsd's own
   rules subscribe too, and an agent waiting on an event (`anfs event ls -f --once`) wakes.

Callbacks come in when a tool's work touches other tools. When `ppm install` installs a package,
ppm invokes its `package.installed` callbacks once the run is done: psm and wsm registered
handlers with ppm, and use them to link the new package's skills for your agents. Then ppm logs
a `package.installed` event for each package, and from there the flow is the same as above.

## Where to go next

- [Signals, events and work](signals-events-work.md): how events and signals turn into work
  someone picks up, and how anfsd decides who hears of what.
- [Overview](overview.md): the main pieces of anfs and what each one is for.
