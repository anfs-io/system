# How the parts talk

anfs is many small programs: the tools you run (`anfs`, `ppm`, `wsm`, `dsm` and the rest),
anfsd running in the background, the dashboard, and the agents working beside you. They pass
word to each other in a handful of ways, and each way has one name. When this documentation, a
tool's help or the code says one of these words, it means that channel and no other.

| Channel | What it is | We say | Where |
| --- | --- | --- | --- |
| **Callbacks** | a tool runs the handlers other tools registered with it; at once, on this machine | a tool *invokes callbacks*; a listener *registers a handler* | `anfs callback list` lists them; the library's `anfs_callback_*` |
| **The event log** | a record of something that happened, appended to a space's log or this machine's | a tool *logs an event* | `~/.local/state/anfs/events/`; `anfs event ls` |
| **The bus** | NATS JetStream, stream `ANFS`: the event log shared across processes and hosts | anfsd *publishes* events to the bus; a program *subscribes* | `anfs bus status` |
| **The toolkit API** | JSON-RPC 2.0, described by an OpenRPC document | a client *calls a method* and gets a result or an error | `anfs rpc`; the SDK; the dashboard |
| **Signals** | logs, metrics and traces, over OTLP | a service *emits signals* | the telemetry service, in Grafana |
| **Hooks** | a script a program runs at a fixed point of its own lifecycle | a program *runs a hook* | pcm's bind and upgrade hooks; a harness's hooks |
| **Notifications** | a word on your desktop that something happened: an OS notification on this host, or your own command's | a tool or anfsd *notifies the person*; a space's rule says which events *notify the person* | `anfs notification send`; a space's `rules:` (`notify: person`); `anfs bus test` |

A few words follow from the table:

- **Publish** is the bus's word only. A tool logs an event; anfsd publishes it.
- **Emit** is the word for signals only: events are logged and callbacks invoked, never emitted.
- A callback and an event can share a name, `package.installed` say, because they tell the same
  moment two ways: one runs the listeners now, the other keeps the record. A callback is never
  sent anywhere.
- On the toolkit API, a call is a *request* with *params*; the *response* carries a *result* or
  an *error*; a long call is a *streaming call*, its output arriving line by line while it runs
  (as JSON-RPC's notifications, which are the protocol's and never a notification to you).
  *Read* and *write* are grants: what a client may call. On the dashboard, a *task* tracks one
  streaming call: its output as it grows, and how it ended. (A *job* is something else: the
  workspace `agm job` makes for a piece of work.)
- **Notify** is for the person only: a notification tells you; a program learns of an event by
  subscribing.
- A **message** is not a channel of its own: it is something sent to a space's coordinator or
  to you that may ask for an answer (an approval to give, work nobody handled, a report, a note
  from another space). It is logged as an event and carried by the bus; `agm message ls` lists
  them, and the flow is [below](#a-message-start-to-finish).
- Every command ends in its verb, the same verb in every tool: a **standard method** (`list`,
  `show`, `create`, `update`, `remove`, typed `ls`, `new`, `set`, `rm` too) or an **action**
  (`install`, `apply`, `up`, `validate`, ...). The verb says whether the command is a read or a
  write, so the same words name it on the command line, in the toolkit API (`ppm list` is
  `ppm.package.list`) and in its event (`package.installed`).
- The records you keep in a document store have verbs of their own: you *create* an item, a question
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
   grant. anfsd runs exactly one process for it, `anfs organization create` with the arguments the
   params stand for; it keeps no logic of its own, and the client may keep its connection and
   send other requests while this one runs. Asked as a streaming call, each line the command prints
   comes back while it runs; the response at the end carries the result, or an error with the
   exit code. On the dashboard, a task follows the call and shows its output as it grows.
2. **The tool does its work.** `anfs organization create` writes the organisation into
   `~/.config/anfs/machine.yml`, clones its `.anfs` repository and links its `organization.yml`.
3. **Events are logged.** Comparing the organisations and sources before and after, anfs logs
   one event for each change: `organization.created`, and `source.created` for each of its sources.
   They are appended to this machine's event log, since an organisation belongs to the machine,
   not to a space.
4. **anfsd publishes them to the bus.** anfsd watches the event log and publishes each new line
   to the stream `ANFS`, where every subscriber on this host, and on a hub this host joined for
   the space, can read it (below).
5. **Subscribers react.** The dashboard subscribes to the bus; when `organization.created` arrives
   it reads the sources again, and the new organisation appears without a refresh. anfsd's own
   rules subscribe too, and an agent waiting on an event (`anfs event ls -f --once`) wakes.

Callbacks come in when a tool's work touches other tools. When `ppm install` installs a package,
ppm invokes its `package.installed` callbacks once the run is done: psm and wsm registered
handlers with ppm, and use them to link the new package's skills for your agents. Then ppm logs
a `package.installed` event for each package, and from there the flow is the same as above.

## A message, start to finish

Here is what happens when something asks for an answer: anfsd's lander asking you to approve a
step of landing a run's work, a rule's event that no run took, or one space's coordinator
sending another a note or a report. The space is the message's address; the coordinator or you
read it; the bus only carries it.

1. **A command asks.** anfsd's lander records an approval to give (merge, install, push, or a
   change to a space's `approvals:`) when a run ends with commits; anfsd keeps the event a rule
   matched that no run took, or a run whose `verify:` failed again or that needs your decision,
   as work nobody handled; `agm message send --to <space> <text>` (`--kind report` for a report,
   `-` to read the text from stdin) sends a note to that space's coordinator, and `agm message
   send --to person --ask merge --job <job>` asks you for a step of a job worked in by hand.
2. **The message is logged and carried.** The approval is `approval.requested` in the space's
   event log; a note or a report is `message.sent` (its subject the message's id, its data the
   kind, the sender and its first line), in the recipient space's log. anfsd publishes both to the
   bus like any other event.
3. **Its reader hears of it.** `message.sent` and `approval.requested` are in the coordinator's
   default wake set, so a space's coordinator waiting for its events wakes. You see what waits on
   you in an agent session's prompt (from `agm message count`), in a notification when a
   space's routes say so (`notify: person`), and with `agm message ls --to person`.
4. **It is read.** `agm message ls` lists the messages of the active space (the current directory's, or `agm message
   ls <space>`): the notes and reports for its coordinator, and what of it waits on you; KIND says
   which (approval, unhandled, report, note), FOR who answers (person or coordinator). `agm message
   show <id>` shows one: an approval's commits, diffstat and the exact commands it runs, a note's
   sender and text.
5. **It is answered.** `agm message answer <id>` with the verb its kind takes: `approve` or
   `refuse` an approval, `redispatch` or `dismiss` work nobody handled, `done` for a note or a
   report (logged as `message.answered`). A run never answers an approval: that is yours.
6. **The command that asked performs the step.** anfsd performs an approved step with the
   commands the approval lists (the answer reaches it on the bus: `message.answered`, which anfsd
   takes only from its host's lines that no run wrote), logs `approval.given`, then `approval.done` or `approval.failed`, and `agm message answer`
   says what happened; a redispatch asks anfsd for a run of the event after all.

## Several hosts, one bus

Each host that has the bus runs its own anfsd and its own stream. A host is alone until it joins
another: then it is a *leaf* of that host, its *hub*, for the spaces the *join* names, and the
events of those spaces reach both.

- **anfsd** is the anfs service, one on each host. It moves events between the event log and the
  bus, both ways (what a tool logs is published; what reached the bus some other way, from
  another host or a program publishing directly, is written into the event log), and wakes the
  agent a space's routes say an event is for.
- **A host** is a computer running anfs. On the bus it is alone (the default), a hub, or a leaf
  of the hubs it joined; it can be a leaf of one hub and the hub of others.
- **A join** is made in three steps: the hub invites (`anfs device invite`), the leaf joins on a
  key of its own (`anfs device join`), and the hub approves it (`anfs device approve`);
  `anfs device revoke` ends it. There is no shared password, and a leaf reaches nothing of the
  hub's but its own spaces' events.
- **The hub** gathers the events of every leaf's shared spaces, and is the one host that tells
  you of them, so nothing comes twice. A leaf that was asleep catches up when it wakes.
- **An agent wakes where its event happened**: its checkouts and its space's routes are on that
  host, so another host's event wakes no one here.

## Where to go next

- [Signals, events and work](signals-events-work.md): how events and signals turn into work
  someone picks up, and how anfsd decides who hears of what.
- [Overview](overview.md): the main pieces of anfs and what each one is for.
