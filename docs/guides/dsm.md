# Keep your work in a document store

So you and your AI agents work on a project together, and you want what you decide and what is
left to do written down somewhere you both find it: not in a chat that scrolls away, not in a
tracker only you can open. A **document store** is that place. It is a plain git repo of Markdown
files beside your code, and **dsm**, the document store manager, reads and writes it for you and
your agents alike. The work in it, its items and units, is **wim**'s, the work item manager: it
keeps their fields and dsm keeps their files.

**At the end** your project has a docs repo with one file per piece of work and one per decision,
the questions your agents asked you sit beside the work they are about, and you can see all of
it, what can start next and what is waiting on you, from the command line or the anfs dashboard,
on your phone too.

**What you need first:**

- anfs installed (dsm and wim come with it), and a source of your own: the git repo that holds your
  settings, where the project's space is defined ([Sources and the catalog](../concepts/sources-and-the-catalog.md)).
- A new, empty git repo for the project's docs.

The full reference is dsm's [README](../../packages/dsm/README.md) (the store's commands), wim's
[README](../../packages/wim/README.md) (the work's) and
[FORMAT.md](../../packages/dsm/FORMAT.md) (the rules of the files). `dsm help <command>`, `dsm
help <topic>` (`stores`, `documents`, `notices`) and `wim help <command>` say the same at the
prompt.

```mermaid
flowchart LR
  SP["space.yml<br/>repositories, stores"] -->|"stores: docs"| DOCS
  subgraph DOCS["the document store (your docs repo)"]
    Y[".anfs/store.yml<br/>prefix"]
    U["units/UNIT.md"]
    I["items/ID-SLUG.md"]
    Q["items/ID.qa.yml"]
  end
  SP -->|"the other repositories"| CODE
  subgraph CODE["the space's code"]
    C1["app"]
    C2["infra"]
  end
  C1 -->|"commits carry<br/>Dsm-Item: ID"| I
  DSM["dsm"] -->|"finds stores<br/>through wsm"| SP
```

## 1. A space with a document store

A space is defined in your source by a `space.yml` and installed into its organisation's spaces (`~/.local/share/anfs/organizations/<org>/spaces`) by wsm. The repo
its `dsm: {stores: {docs:}}` names is the space's document store:

```sh
wsm create you/myapp           # spaces/myapp/space.yml in your organisation's default source, with a new id
```

```yaml
id: k3m9q2x7ab              # wsm create wrote it
repositories:
  - {url: git@github.com:me/myapp-docs, path: docs}   # its name: myapp-docs (the URL's last part)
  - {url: git@github.com:me/myapp}

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores:
    docs: myapp-docs        # the document store, by name
```

```sh
wsm install you/myapp       # ~/.local/share/anfs/organizations/you/spaces/myapp, with docs/ and myapp/ cloned in it
```

Then, in its `docs` (`wsm cd you/myapp`, then `cd docs`), give the store its id and its settings:

```sh
wsm repo show --new you/myapp/docs                         # .anfs/id: the store's id
printf 'format: 2.1\nprefix: myapp\n' > .anfs/store.yml  # item ids: myapp-7k3q
```

Add a `README.md` that says what the project is, and commit. Nothing is registered per machine:
dsm finds every store through wsm, so on another machine the store is there after a `git pull`
and `wsm install`. Check it:

```sh
dsm store list              # STORE SPACE KIND SOURCE REPOS: myapp, and the repos it counts
dsm validate                # the files against the format's rules: what is not ok
```

## 2. Units and items

Work is grouped in **units**, the lasting parts of your project, one file each, and each piece
of work is an **item**. An **epic**, an outcome that takes work in several units, is the other way
of grouping items; wim does not keep epics yet. Items and units are wim's: you create, change
and list them with `wim` (`dsm show` and `dsm search` still read them, as they read any record):

```markdown
---
type: document
kind: unit
id: billing
objective: "Customers can pay by card and see their invoices"
state: active
---

# billing
```

```
.anfs/id                the store's id
.anfs/store.yml         its settings: its prefix
units/<unit>.md         a unit: a part of the project, its objective and decisions
items/<id>-<slug>.md    one piece of work: a plan, bug, idea or task
```

Your daily loop:

```sh
wim create --kind task --unit billing "Invoices as PDF"   # a fresh id and a name, its link in the dashboard
wim list --unit billing                                     # ITEM NAME KIND STATE PROGRESS UNIT TITLE
wim show myapp-7k3q                                         # or by its name: wim show falcon
wim update myapp-7k3q state=ready                           # draft, ready, done, dropped; one commit
wim list --unblocked                                        # what can start now, the most useful first
```

- Every open item has a **name**, one plain word (`falcon`) dsm gives it, to say instead of its
  id; it works wherever the id does (`wim show falcon`, `wim update falcon state=done`, `dsm show
  falcon`), and is given to another item once this one is done.
- An item's **state** is what you intend (draft, ready, done, dropped). Whether it is being worked
  on or merged is its **progress**, and nobody writes that down: put the trailer `Dsm-Item: <id>`
  on every commit for it, in any repo of the space, and dsm reads it from git for wim.
- An item that must wait for another is **blocked by** it, and says so with `blocked_by_ids:`
  (`wim update <id> blocked_by_ids=<id>`, or `create --blocked-by`); the other item **blocks** it.
  wim works out what is blocked; `wim list --unblocked` lists only what is ready and waits on
  nothing, `wim list --blocked-by <id>` what an item blocks, and `wim graph show` shows the order.
  A wait on something that is not an item (a person's answer, a vendor's release) is a line
  `**Waiting on:**` in the item, in words.
- An item waiting on you has `needs: person` (`create --needs person`) and the step under the
  line `**Needs the person:**`. `wim list --needs person` is your list.
- After adding or closing items, `wim render` rewrites each unit's list of its items, and
  `wim validate` checks the work (the items, units, catalogs, `blocked_by_ids:`) as `dsm validate` checks
  the store.
- Commit in the docs repo with `git commit --only -- <paths>`, so you commit only your files.

## 3. Documents

Everything the project writes down that is not a piece of work is a **document**, typed in its
front matter, so dsm finds it wherever it lives and links it both ways (an item lists its
research; a document lists what links to it).

| Type | What | Where |
| --- | --- | --- |
| `adr` | a decision record, frozen once accepted | `adr/` |
| `standard` | a rule developers follow | `standards/` |
| `guide` | how to do or understand something | `guides/`, or anywhere |
| `research`, `review`, `findings` | what an evaluation, a review or a gathering found | beside its item: `items/<id>-<slug>.research.md` |
| `note` | anything else | `notes/` |

```sh
dsm doc create --kind adr "Invoices are immutable"          # adr/myapp-001-invoices-are-immutable.md
dsm doc create --attach research myapp-7k3q "PDFKit fits"  # the item's research; its description is the conclusion
dsm doc list --kind research                                 # DOCUMENT KIND DATE STATUS UNIT TITLE
dsm decision list                                            # every ADR, newest first
wim list --kind decision                                            # every unit's decision (D<n>), newest first
```

## 4. Questions for you

When an agent needs your call on something, it asks beside the item rather than in a chat you
may never scroll back to:

```sh
dsm ask myapp-7k3q --question "Paginate invoices?" --type bool
dsm question list                  # every open question of the store: QUESTION ITEM STATE TYPE ANSWER PROMPT
dsm answer myapp-7k3q Q1 yes  # or answer on the item's page in the dashboard
```

The questions live in `items/<id>.qa.yml`, and the agent waits for your answer (`dsm wait <id>`)
while it carries on with other work. Mark one `discuss` in the dashboard when you would rather
talk it over.

## 5. Notices: what everyone must know

Some things hold for every space of an organisation: a rule, a deadline, a change everyone must
make. They go to the **register** as a **notice**, not into each store. The register is a store
too: by default the top space's docs, or whatever a space's `dsm: {stores: {register:}}` names.

```sh
dsm notice post "Rotate the deploy keys" --summary "By Friday, every space." --responsible myapp
dsm notice list --in-force    # what is in force for the active space: read it first
dsm notice show myapp-9f2k
dsm notice respond myapp-9f2k --comment "Done here"   # a space named Consulted answers
```

A space named **Responsible** acts on it through an item whose `refs:` names the notice; one named
**Consulted** responds; **Informed** is just told.

## 6. Search, and the stores above

Spaces nest (`wsm create you/myapp/mobile`). A space with no docs of its own uses the nearest store
above it; give it its own docs repo when it wants its own records. Each store also reads the
stores above it:

```sh
dsm search invoice pdf        # items, units, documents, questions, commits and events, here and above
dsm search --type item --kind bug --since 30d invoice
wim list --up                 # this store's items and those of every store above
```

An item can name an item of another store by its id (its prefix says which store). A word is
matched as written, `word*` is a prefix, and `OR` and `NOT` in capitals are operators.

## 7. In the dashboard

With the dashboard running (`anfs ui status`), wim's and dsm's pages are in each organisation, under
Work: for the organisation `myorg`, http://localhost:9292/myorg/items is the list of its stores'
items with its filters, a board, search, each item's page with its progress and dependencies,
**Questions** (what agents have asked you) and **Waiting on you** (every `needs: person` item);
**Documents** (`/myorg/docs`) and **Decisions** (`/myorg/docs/decisions`); the **Register**
(`/myorg/register`) with its notices. The same pages over every organisation's stores together are
in Admin: `/admin/items`, `/admin/docs` and `/admin/register`, each record linked to its own space's
page. A space's own pages are at its path: `/myorg/mobile/items` is the items of the store
`myorg/mobile` reads (its own, or the nearest one above it it uses); the page knows the store from
the path, so no link names one (there is no `?repo=`). With `ANFS_DSM_UI_URL` set, dsm's links to the
dashboard go to the record's space (`/myorg/items/<id>`, `/myorg/mobile/items/<id>`). A space's page
shows its document store, its open items and the notices in force. Changes made from a page (a state, a
priority, an answer, a response) run wim or dsm for you, and only for a viewer on the same machine.

`wim create`, `dsm doc create` and `dsm show <id> --url` print a record's page when the machine
knows the dashboard's address: `dsm config set ANFS_DSM_UI_URL=<its URL>`.

## 8. Agents

Give your agents the `dsm` and `wim` skills (`psm install anfs/dsm`, `psm install anfs/wim`, and
`anfs/orient` for learning a space they have never seen): they tell them to find the item before
changing code, to file what they find as new items, to ask you questions beside the item, and to put
`Dsm-Item: <id>` on their commits. Hooks that guard your branches and give each session the space's
context are a layer on top: see [Set up your agents](agents.md).
