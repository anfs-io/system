# Set up chorus for your work

So you work on your code with AI agents, and you want them to keep track of the work the way a
good team would: every piece of work written down before anyone starts on it, decisions recorded
where the next agent will find them, and nothing changed on your main branch without a plan
behind it. chorus does that for you, and keeps all of it as plain Markdown files in git.

**At the end** your project's work lives in a docs repo beside your code: one file per piece of
work, one per decision. Every agent session starts with a short brief on what it is working in
and how; an agent's edit on your main branch is stopped (or warned about); and you can see the
work, what can start next and what is waiting on you, from the command line or the anfs
dashboard.

**What you need first:**

- anfs installed, and a source of your own: the git repo that holds your settings, where the
  project's space will be defined ([Sources and the catalog](../concepts/sources-and-the-catalog.md)).
- Your code in one or more git repos, and a new, empty git repo for the project's docs.
- An agent harness chorus works with: Claude Code, OpenCode or Pi.

**The tools you'll use:** **chorus**, which keeps the work and guards your main branch; **wsm**,
which sets up a *space*, one directory per project under `~/spaces` with its repos cloned side by
side; and **psm**, which installs *skills*, the instructions your agents read for how to work.

The full reference is chorus's [README](https://github.com/anfs-io/stack/blob/main/packages/chorus/README.md)
(the commands) and [FORMAT.md](https://github.com/anfs-io/stack/blob/main/packages/chorus/FORMAT.md)
(the rules of the files).

```mermaid
flowchart LR
  SP["space.yml<br/>repositories, stores, guard"] -->|"stores: docs"| DOCS
  subgraph DOCS["the docs store (your docs repo)"]
    Y["chorus.yml<br/>prefix"]
    U["units/UNIT.md"]
    I["items/ID-SLUG.md"]
  end
  SP -->|"the other repositories<br/>(guard)"| CODE
  subgraph CODE["governed repos"]
    C1["app"]
    C2["infra"]
  end
  AGENT["agent session"] -->|"brief at start,<br/>check at each edit"| CH["chorus"]
  CH -->|"finds stores<br/>through wsm"| SP
  C1 -->|"commits carry<br/>Chorus-Item: ID"| I
```

## 1. Install it

| Command | Brings |
| --- | --- |
| `ppm install chorus` | the `chorus` command, its harness adapters and its pages in the dashboard |
| `anfs install chorus` | the `chorus` stack: the above, plus the bus (NATS, anfsd) for several machines or agents, the dashboard running, and the skills |

Installing writes chorus's adapter into each harness you have installed. `chorus hooks status`
says how each one is; after you install a harness later, run `chorus hooks install`.

With the package alone, add the skills: `psm install stack/chorus core/orient` (how to work in a
project chorus manages, and how to learn one you have never seen).

## 2. A space for the project

A space is defined in your source, by a `space.yml`, and installed into `~/spaces`. The repo its
`stores: {docs:}` names is the project's **docs store**, the place chorus keeps the work. Every
other repo of the space is in the store's tree: its commits count for the store's items, and
chorus guards its main branch (`guard:`).

```sh
wsm new you/myapp           # spaces/myapp/space.yml in your source (alias you), with a new id
```

Then edit that `space.yml`:

```yaml
id: k3m9q2x7ab              # wsm new wrote it
repositories:
  - {url: git@github.com:me/myapp-docs, path: docs}   # its name: myapp-docs (the URL's last part)
  - {url: git@github.com:me/myapp}                    # in the tree: guarded
stores:
  docs: myapp-docs          # the docs store, by name
guard:
  level: block              # block (the default) | warn | off
```

```sh
wsm install you/myapp       # ~/spaces/you/myapp, with docs/ and myapp/ cloned in it
wsm repo list you/myapp     # their ids: you/myapp/docs, you/myapp/myapp
```

`level: block` refuses an agent's edit on a guarded repo's default branch, so work happens on a
branch or in a worktree; `warn` lets it through and tells the agent. A repo of the space the guard
should leave alone is named in `except: [<name>]`; a repo outside the space is guarded by naming
it in `also: [<id>]` (a source's alias or an id from `wsm repo list`), both under `guard:`. A
space.yml written with `role: docs` and `policy:` (the old shape) still works; `wsm migrate`
rewrites it.

## 3. Make the docs repo a store

In `~/spaces/you/myapp/docs`:

```sh
wsm repo id --new you/myapp/docs          # writes .anfs/id: the store's id
printf 'prefix: myapp\n' > chorus.yml      # item ids: myapp-7k3q
```

and a `README.md` that says what the project is, with the line `chorus-format: 2.1` on its own.
Work is grouped in **units**, areas of work, one file each:

```markdown
---
type: unit
id: billing
objective: "Customers can pay by card and see their invoices"
state: active
---

# billing
```

```
README.md               what the project is; chorus-format: 2.1
chorus.yml              the store's settings: its prefix
.anfs/id                the store's id
units/<unit>.md         a unit: an area of work, its objective and decisions
items/<id>-<slug>.md    one piece of work: a plan, bug, idea or task
```

Commit these in the docs repo, and `space.yml` in your source. Nothing is registered per machine:
chorus finds every store through wsm, so on another machine the project is there after a `git
pull` and `wsm install`. Check it:

```sh
chorus store list                    # STORE SPACE LEVEL SOURCE REPOS: myapp, and what it governs
chorus brief ~/spaces/you/myapp      # what an agent starting there is told
chorus lint                          # the files against the format's rules
```

## 4. What an agent sees

| When | What |
| --- | --- |
| a session starts in the space or a governed repo | `chorus brief`: the project, its store, where the session is, what is expected of it |
| the agent edits a file | `chorus check <path>`: allowed on a branch; on the default branch, warned or blocked by the guard |
| a block is in the way | you, not the agent, run `chorus skip "<reason>"` to let changes through for a while (default an hour); an agent's skip is refused |

The `chorus` skill tells the agent the rest: find the item before changing code, file what it
finds as new items, and put the trailer `Chorus-Item: <id>` on every commit for an item, in any
repo. That trailer is how chorus knows an item is active or merged: progress is read from git,
never written by hand.

## 5. The daily loop

```sh
chorus new item --kind task --unit billing "Invoices as PDF"   # a fresh id; prints the commit to make
chorus ls --unit billing                                       # ID KIND STATE PROGRESS UNIT TITLE
chorus show myapp-7k3q
chorus state myapp-7k3q ready                                  # draft, ready, done, dropped; one commit
chorus next                                                    # what can start now, the most useful first
chorus search invoice pdf                                      # items, documents, commits, events
```

- An item that must wait for another says so with `after:` (`chorus set <id> after <id>`, or `new
  item --after`). chorus works out what is blocked; `chorus next` lists only what is ready and
  waits on nothing, and `chorus graph` shows the order.
- An item waiting on you has `needs: person` (`new item --needs person`) and the step under the
  line `**Needs the person:**`. An agent with questions for you asks them beside the item, and you
  answer them in the dashboard.
- Commit in the docs repo with `git commit --only -- <paths>`, so you commit only your files.

## 6. In the dashboard

With the dashboard running (`anfs install chorus`, or `pcm up ui`), chorus's pages are under Work
at http://localhost:9292/items: the list with its filters, a board, search, each item's page with
its dependencies, **Questions** (what agents have asked you) and **Waiting on you** (every
`needs: person` item). Changes
made from a page (a state, a priority, an answer) run chorus for you, and only for a viewer on the
same machine.

## 7. What else goes in the store

Everything the project writes down that is not a piece of work is a **document**, typed in its
front matter, so chorus finds it wherever it lives and links it both ways (an item lists its
research; a document lists what links to it).

| Type | What | Where |
| --- | --- | --- |
| `adr` | a decision record, frozen once accepted | `adr/` |
| `standard` | a rule builders follow | `standards/` |
| `guide` | how to do or understand something | `guides/`, or anywhere |
| `research`, `review`, `findings` | what an evaluation, a review or a gathering found | beside its item: `items/<id>-<slug>.research.md` |
| `note` | anything else | `notes/` |

```sh
chorus new doc --type adr "Invoices are immutable"          # adr/myapp-001-invoices-are-immutable.md
chorus new item --attach research myapp-7k3q "PDFKit fits"  # the item's research; its description is the conclusion
chorus docs --type research                                 # PATH TYPE DATE STATUS UNIT TITLE
chorus decisions                                            # every ADR and unit decision, newest first
```

In the dashboard: **Documents** (http://localhost:9292/docs) and **Decisions** (`/docs/decisions`).

## 8. More than one project

Spaces nest (`wsm new you/myapp/mobile`). A space with no docs of its own uses the nearest store
above it, which governs its code too; give it its own docs repo when it wants its own records.
Each store also reads the stores above it: `chorus search` and `chorus ls --up` see them, and an
item can name one in another store by its id (its prefix says which store).

What everyone must know goes to the **register** (by default the top store) as a notice:
`chorus notice list --in-force` is what a newcomer reads first, and the dashboard's Register page
has them. The README's "The stores above" and "An organisation's documents" have the rest.
