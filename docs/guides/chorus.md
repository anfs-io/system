# Set up chorus for a project

chorus is an agent-first project manager. A project's work is written down in its **source**,
a docs repo of its own: one file per piece of work. chorus tells each agent session which project
it is in, and stops (or warns about) a change on a governed repo's default branch. The code repos
hold no chorus file.

Reference: [stack/chorus's README](https://github.com/anfs-io/stack/blob/main/packages/chorus/README.md)
(the commands) and [FORMAT.md](https://github.com/anfs-io/stack/blob/main/packages/chorus/FORMAT.md)
(the format's rules).

```mermaid
flowchart LR
  subgraph DOCS["the project's source (docs repo)"]
    Y["chorus.yml<br/>prefix"]
    U["units/UNIT.md"]
    I["items/ID-SLUG.md"]
  end
  SP["space.yml<br/>role: docs, policy"] -->|its tree, policy.governs| CODE
  subgraph CODE["governed repos"]
    C1["app"]
    C2["infra"]
  end
  AGENT["agent session"] -->|"brief at start,<br/>check at each edit"| CH["chorus"]
  CH --> SP
  C1 -->|"commits carry<br/>Chorus-Item: ID"| I
```

## 1. Install it

| Command | Brings |
| --- | --- |
| `ppm install chorus` | the `chorus` command, its harness adapters and its ui pages; no bus |
| `anfs install chorus` | the `chorus` stack: the above, plus the bus (NATS, anfsd), the dashboard running, and chorus's skill |

Installing the package writes chorus's adapters into each installed harness (Claude Code, OpenCode,
Pi). `chorus hooks status` says how each is; `chorus hooks install` writes them again.

With the package alone, add the skill agents read for the method: `psm install stack/chorus`.

## 2. Make the project's source

The source is a **docs store**: the repository of a space whose `space.yml` gives it `role:
docs`. chorus finds stores through wsm (`wsm repo list`, `wsm role list`), never by path. The
space clones the docs repo and the code repos side by side; the store governs the space's code
repos (and a child space's, when it has no docs of its own).

```yaml
# spaces/myapp/space.yml in your source (alias you): the space you/myapp
id: k3m9q2x7ab            # wsm id --new writes one
repositories:
  - {url: git@github.com:me/myapp-docs, path: docs, role: docs}
  - {url: git@github.com:me/myapp}          # role: code, the default: governed
policy:
  guard: block            # block | warn | off
```

```sh
wsm install you/myapp     # links it into ~/spaces/you/myapp and clones its repositories
wsm repo list             # the repositories' ids: you/myapp/docs, you/myapp/myapp
```

The docs repo's layout:

```
README.md           what the project is, and a line of its own: chorus-format: 2
chorus.yml          the store's settings: its prefix (step 3)
.anfs/id            the store's id (step 3)
units/<unit>.md     a unit: an area of work, its objective and decisions
items/<id>-<slug>.md  one piece of work: a plan, bug, idea or task
```

A unit is a file with front matter:

```markdown
---
type: unit
id: billing
objective: "Customers can pay by card and see their invoices"
state: active
---

# billing
```

## 3. Declare the store

```sh
wsm repo id --new you/myapp/docs          # writes docs/.anfs/id: the store's id
printf 'prefix: myapp\n' > ~/spaces/you/myapp/docs/chorus.yml   # item ids: myapp-7k3q
```

Commit `.anfs/id` and `chorus.yml` in the docs repo, and `space.yml` in your source. A code repo
outside the space's tree is governed by naming it in the policy: `governs: [<id>]`, a source's
alias or a wsm repository id (as `wsm repo list` prints it).

`guard: block` refuses an agent's edit on a governed repo's default branch; work happens on a
branch or in a job's worktree. `chorus store list` shows every store found on this host. On
another machine the store is there after a `git pull`: nothing is registered per machine.

## 4. Work

```sh
chorus new item --kind task --unit billing "Invoices as PDF"   # a fresh id; prints the commit to make
chorus list --unit billing                                     # ID KIND STATE PROGRESS UNIT TITLE
chorus show myapp-7k3q
chorus state myapp-7k3q ready
chorus units sync                                              # the units' generated item lists
chorus lint                                                    # the format's rules
```

- Every commit for an item, in any repo, carries the trailer `Chorus-Item: <id>`. That is how
  chorus knows an item's progress (active, merged): it is read from git, never written by hand.
- Commit in the source with `git commit --only -- <paths>`.
- An item waiting on a person has `needs: person` in its front matter, and the step under the
  line `**Needs the person:**`.

## 5. What an agent sees

| When | What |
| --- | --- |
| the session starts in the project's space or a governed repo | `chorus brief`: the project, its source, where the session is, what is expected |
| the agent edits a file | `chorus check <path>`: allowed on a branch; on the default branch, warn or block by the level |
| a block is in the way | the person, not the agent, runs `chorus skip "<reason>"` for a while (an agent's skip is refused) |

The `chorus` skill tells the agent the rest: find the item before changing code, file findings as
new items, carry the trailer.

## 6. The items in the dashboard

With the dashboard running (`anfs install chorus`, or `pcm up ui`), the Items pages are at
http://localhost:9292/items: the list, a board, each item's page, and "Waiting on you" (every
project's `needs: person` items). Changes from the page run `chorus state` and `chorus set` as
jobs, and only for a viewer on the same machine.

## 7. What else goes in the source

chorus, the tool and format, holds more than work. Everything the project writes down that is not
a piece of work is a **document**: a decision, a rule, a review, research. A source that says
`chorus-format: 2.1` in its README types each in its front matter, so chorus finds it wherever it
lives and links it both ways (an item lists its research; a document lists what links to it).

| Type | What | Where |
| --- | --- | --- |
| `adr` | a decision record, frozen once accepted | `adr/` |
| `standard` | a rule builders follow, owned by a unit | `standards/` |
| `guide` | how to do or understand something | `guides/`, or anywhere |
| `research`, `review`, `findings` | what an evaluation, a review or a gathering found, as of its date | beside its item: `items/<id>-<slug>.research.md` |
| `report`, `log`, `transcript` | records: what happened | `reports/`, beside their item |
| `note` | anything else | `notes/` |

```sh
chorus new doc --type adr "Invoices are immutable"          # adr/myapp-001-invoices-are-immutable.md, status proposed
chorus new item --attach research myapp-7k3q "PDFKit fits"  # the item's research; its description is the conclusion
chorus docs --type research                                 # PATH TYPE DATE STATUS UNIT TITLE
chorus decisions                                            # every ADR and every unit's decision, newest first
chorus show standards/api.md                                # a document, and what refers to it
chorus migrate --to 2.1                                     # a source in format 2: front matter written in place
```

In the dashboard: **Documents** (http://localhost:9292/docs, filtered by type, status, unit, tag
and date), **Decisions** (`/docs/decisions`), a page per document, and a unit's page
(`/units/<unit>`: its items, its feature catalog, its documents). The rules (the types, the
fields, what `chorus lint` checks) are FORMAT.md's
[§2.9](https://github.com/anfs-io/stack/blob/main/packages/chorus/FORMAT.md#29-documents-format-21).
