# Set up chorus for your work

So your space keeps its work in a docs store ([Keep your work in a docs store](dsm.md)), and you
want your AI agents to follow it the way a good team would: nothing changed on your main branch
without a plan behind it, every session told where it is and how to work there, and a report of
what got done. chorus is that workflow, on top of the docs store.

**At the end** every agent session in the space starts with a short brief on what it is working
in and how; an agent's edit on a main branch of the space's repos is stopped (or warned about),
so the work happens on a branch; and you can have reports of what was done, for you or for others.

**What you need first:**

- A space with a docs store, set up as [Keep your work in a docs store](dsm.md) says.
- An agent harness chorus works with: Claude Code, OpenCode or Pi.

The full reference is chorus's [README](https://github.com/anfs-io/stack/blob/main/packages/chorus/README.md).

```mermaid
flowchart LR
  SP["space.yml<br/>repositories, stores, guard"] -->|"stores: docs"| DOCS["the docs store<br/>(dsm)"]
  SP -->|"the other repositories<br/>(guard)"| CODE
  subgraph CODE["governed repos"]
    C1["app"]
    C2["infra"]
  end
  AGENT["agent session"] -->|"brief at start,<br/>check at each edit"| CH["chorus"]
  CH -->|"reads the store<br/>through dsm"| DOCS
  C1 -->|"commits carry<br/>Dsm-Item: ID"| DOCS
```

## 1. Install it

| Command | Brings |
| --- | --- |
| `ppm install chorus` | the `chorus` command and its harness adapters |
| `anfs install chorus` | the `chorus` stack: the above, plus the bus (NATS, anfsd) for several machines or agents, the dashboard running, and the skills |

Installing writes chorus's adapter into each harness you have installed. `chorus hooks status`
says how each one is; after you install a harness later, run `chorus hooks install`.

With the package alone, add the skills: `psm install stack/chorus core/dsm core/orient` (how to
work in a space chorus manages, how to read and write its docs store, and how to learn one you
have never seen).

## 2. The guard

Every repo of the space other than the docs store is **governed**: chorus guards its default
branch. Say how in the space's `space.yml`:

```yaml
stores:
  docs: myapp-docs
guard:
  level: block              # block (the default) | warn | off
  except: [scratch]         # a repo of the space the guard leaves alone, by name
  also: [you/shared-lib]    # a repo outside the space it guards too
```

`level: block` refuses an agent's edit on a governed repo's default branch, so work happens on a
branch or in a worktree; `warn` lets it through and tells the agent. Every worktree of a governed
clone is governed too. A space.yml written with `role: docs` and `policy:` (the old shape) still
works; `wsm migrate` rewrites it. Check it:

```sh
chorus store list                    # STORE SPACE LEVEL SOURCE REPOS: what each store's guard covers
chorus check ~/spaces/you/myapp/myapp/README.md   # may this path be changed now, and why
chorus lint                          # dsm lint, and the guard's settings
```

## 3. What an agent sees

| When | What |
| --- | --- |
| a session starts in the space or a governed repo | `chorus brief`: the space, its store, where the session is, what is expected of it |
| the agent edits a file | `chorus check <path>`: allowed on a branch; on the default branch, warned or blocked by the guard |
| a block is in the way | you, not the agent, run `chorus skip "<reason>"` to let changes through for a while (default an hour); an agent's skip is refused |

```sh
chorus brief ~/spaces/you/myapp      # what an agent starting there is told
chorus skip "hotfix" --for 30m       # yours to run, recorded
chorus skip list                     # the live skips and the last 20
chorus skip end                      # end the live one now
```

The `chorus` skill tells the agent the rest, and sends it to the `dsm` skill for the records:
find the item before changing code, file what it finds as new items, and put `Dsm-Item: <id>` on
every commit for an item.

## 4. Reports

chorus writes what was done over a period, from the governed repos' commits and the store's
changes, for three readers:

| Kind | For | Says |
| --- | --- | --- |
| `tech` | you: internals welcome | commits, versions, plans, what waits on you |
| `summary` | a project or product manager | the same facts, as outcomes, in plain words |
| `direction` | whoever sets the direction, weekly or per milestone | progress against the milestones |

```sh
chorus report tech --since 1w        # the first of a kind needs --since; the next starts where it ended
chorus report list                   # the reports written
chorus timer install                 # write them daily, as a user timer
```

A report is a document in the store (`reports/`), so it shows on the dashboard's Documents page
with the rest.

## 5. In the dashboard

chorus adds the guard to a space's page in the dashboard: its level, where it comes from, and the
repos it covers. The work itself (items, questions, documents, the register) is dsm's pages: see
[Keep your work in a docs store](dsm.md#7-in-the-dashboard).
