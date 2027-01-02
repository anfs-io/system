# The document layers

So you keep your work in a document store, your plans, tasks, decisions and questions, and you
want to know which part of anfs does what with it: perhaps you are writing a page for the
dashboard, a script that reads your items, or a tool of your own for a kind of document. The
answer is the same each time: what you call, and what you never reach past.

By the end of this page you will know the four layers a document store's records pass through,
what each one knows and what it leaves to the others, and which one you talk to. You need nothing
installed to read it; the [glossary](../concepts/glossary.md) has the words, and
[Keep your work in a document store](../guides/dsm.md) the everyday use.

## Four layers, each calling the one below

1. **Clients**: you and your agents at the command line, the dashboard and its pages, agm and
   anfsd. A client knows a tool's commands and their `--json`, nothing else: no file, no path, and
   no field's meaning beyond what the command gives it. The list of an item's workflow states, for
   example, comes from wim's commands, never from a list of its own.
2. **Tools**: wim for items and units; dsm's own commands across every kind of record (`dsm show`,
   `list`, `search`, `ask`, `validate`, the register's notices) and for the plain documents
   (`dsm doc`: guides, standards, research, reviews, notes), a report's and a context's facts
   (`dsm fact`, `dsm context`); vrm for releases. A tool reads your request, checks what you may do, and applies Quire.
3. **Quire**: anfs's standard document types, what records mean. An item's fields and the values
   each may take, its kinds, its workflow and the category of each state, its name and its log; a
   report's window, counts, findings and the items it names;
   how records relate to one another (references, attachments, questions on any record, the
   order of items). Quire says what a record means, never where it is kept or how its bytes are
   written. Its rules (which states close an item, a loop in `blocked_by_ids:` refused) run once, in the
   tool that serves its records.
4. **The store engine**: dsm's record layer over git and Markdown. It places a record, gives it
   its id and resolves it, writes its front matter and its body, keeps the index and search, and
   commits each change with its trailers. It knows that a record has an id, a kind, a place and
   fields, and may check that a value is one of those declared, but it never knows what a field
   means.

Each layer calls only the one below it, never around it and never up. The line between Quire and
the store engine is meaning against encoding: Quire says what an item's `state` is and which of
its values close it; the store engine keeps only how it is written (YAML front matter in a
Markdown file under `items/`, the questions file beside it, the order of the keys).

```mermaid
flowchart TB
  classDef client fill:#eef2f7,stroke:#5a6b85,color:#111
  classDef tool fill:#dfe9f7,stroke:#3b6db3,color:#111
  classDef quire fill:#e3f3e1,stroke:#3d8b3d,color:#111
  classDef store fill:#fbeccf,stroke:#b07a1c,color:#111
  classDef later fill:#f2f2f2,stroke:#888,color:#111,stroke-dasharray:4 3
  subgraph L1["1. Clients: they know commands and their JSON"]
    direction LR
    cli["you, your agents: the CLI"]
    ui["the dashboard: its pages, through the toolkit API"]
    agm["agm, anfsd"]
  end
  subgraph L2["2. Tools: the commands"]
    direction LR
    dsmx["dsm across every kind: show, list, search, ask, validate, notice"]
    wim["wim: items, units"]
    dsmdoc["dsm doc: the plain documents"]
    fam["dsm fact, dsm context, vrm: reports, context, releases"]
  end
  subgraph L3["3. Quire: the document types, what records mean"]
    direction LR
    qi["items: fields, workflow states and categories, name, blocked_by_ids, log"]
    qr["how records relate: refs, attachments, questions on any record"]
    qrep["reports: a snapshot, its window, counts, findings and items"]
    qo["other kinds' document types, later"]
  end
  subgraph L4["4. The store engine: dsm record, the index, git"]
    eng["records by their kinds' declarations: place, id and its grammar, front matter as text, a plain check of declared values, the index, atomic writes, commits with trailers, migrate"]
  end
  files[("git and Markdown")]
  L1 --> L2
  dsmx -- "a kind's records, through its tool" --> wim
  dsmx -- "through its tool" --> fam
  wim --> qi
  wim --> qr
  dsmdoc --> qr
  fam --> qo
  L3 --> L4
  eng --> files
  dsmx -. "today: the engine's own reading of items" .-> eng
  eng -. "today: knows state, name, active" .-> qi
  ui -. "today: states, priorities, the id's pattern" .-> qi
  class cli,ui,agm client
  class dsmx,wim,dsmdoc,fam tool
  class qi,qr quire
  class qo later
  class eng store
```

The solid arrows are calls, each one layer down. The dashed ones are where anfs does not hold to
the layers yet: dsm's commands still read items through the store engine's own parse of their
files rather than asking wim, the store engine still knows what an item's state and name mean,
and the dashboard still holds its own list of states and priorities and the shape of an id. Each
is being moved into its layer; until then, build on the solid arrows, never the dashed ones.

## What this means when you build on it

- **A page, a script or another tool is a client**: call the tool's command (or its method on
  the toolkit API) and read its `--json`. Never open a record's file to read it, and never keep
  your own copy of a list the tool gives you, such as its workflow states: a document store may
  differ from the standard one, and the command says how.
- **A tool of your own for a kind of document** sits in the second layer: it applies its kind's
  document types and writes through the store engine's commands, never its files and never
  another tool's library.
- **Editing by hand** is still yours: a record's prose is edited in your editor (the store engine
  hands out its path for that); its fields change through its tool.

## How this differs from which package may use which

anfs has a second rule about layers, on another axis: which package may depend on which, fixed
when a package is written (core never names the tools above it). The document layers are a rule
about calls, inside the document store, at run time: dsm and wim sit at the same place in the
package rule, and both hold. Against [what anfs owns, wraps and plugs](own-wrap-plug.md): Quire is
anfs's own, and the store engine is too, meeting your editor and git by protocol (git and
Markdown).
