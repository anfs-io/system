# Set up your agents to follow your work

So your space keeps its work in a document store ([Keep your work in a document store](dsm.md)), and you
want your AI agents to follow it the way a good team would: nothing changed on your main branch
without a plan behind it, and every session told where it is and what is going on there. agm does
that with a space's lifecycle hooks, declared in its `space.yml`.

**At the end:**

- Every agent session in the space starts with the space's context: its `CONTEXT.md`, and what
  `dsm context show` says (kept current by the space's context routine, `anfs/context`).
- An agent's edit on a main branch of the space's repositories is stopped (or warned about), so
  the work happens on a branch.

Reports of what got done: [Get reports of what your space did](reports.md).

**What you need first:**

- A space with a document store, set up as [Keep your work in a document store](dsm.md) says.
- A harness agm works with: Claude Code, OpenCode or Pi.

The full reference is `agm help hooks` and `agm help guard`.

```mermaid
flowchart LR
  SP["space.yml<br/>agm.hooks"] -->|"start: read"| CTX["CONTEXT.md, dsm context show"]
  SP -->|"before-edit: guard"| CODE
  subgraph CODE["guarded repos"]
    C1["app"]
    C2["infra"]
  end
  AGENT["agent session"] -->|"at start,<br/>at each edit"| AGM["agm hook run"]
  AGM --> CTX
  AGM --> CODE
  C1 -->|"commits carry<br/>Dsm-Item: ID"| DOCS["the document store<br/>(dsm)"]
```

## 1. Install it

| Command | Brings |
| --- | --- |
| `stm install bus` | the `bus` stack: agm, the bus (NATS, anfsd) for several machines or agents, and the skills (`agm`, `dsm`, `orient`) |
| `stm install ui` | the `ui` stack: the dashboard, running, on the bus stack |

Then `agm apply` puts agm's hooks into each harness you have installed. `agm installation validate`
says how each one is; after you install a harness later, run `agm apply` again.

## 2. The hooks

A space says what runs at each point of a session in its `space.yml`:

```yaml
# agm: the agents that work in the space, what their sessions get, the hooks around them
agm:
  hooks:
    start: {read: [CONTEXT.md, {run: dsm item list --state ready}], limit: 8k}
    before-edit: {guard: block}
```

- `start` is when a session starts: what it reads is added to the session.
- `before-edit` is before an agent changes a file: the guard.
- `idle`, `waiting` and `stop` are the other points of a session.

A `run` is only a read command of an anfs tool; anything that would change something is refused.
agm ships a default for every space: `start` reads the space's context. The organisation's root
space sets what its spaces inherit, a space says otherwise for itself, and this machine can turn
hooks off. `agm hook show <space>` says what is in force and where each part comes from.

## 3. The guard

`before-edit: {guard: block}` refuses an agent's edit on the default branch of the space's
repositories (and every worktree of them), but its document stores. `warn` lets the edit through and
tells the agent; `off` turns it off. To leave a repository out:

```yaml
agm:
  hooks:
    before-edit:
      guard: {level: block, except: [events]}
```

- `agm guard ls` lists each space's level and the repositories it covers.
- `agm guard check <path>` says whether a path may be changed now, and why.
- When you need an agent to change a main branch for a while, run `agm skip "<why>"` at your
  terminal (an hour by default; `--for 30m`, at most a day). It is yours: agm refuses it from an
  agent's shell. `agm skip remove` ends it early; `agm skip ls` lists them.

A `space.yml` in the old shape (a top-level `guard:`, or `agents: {hooks: ...}`) is moved by
`wsm migrate`.

## 4. Check it

- In a session, ask the agent to change a file on the main branch of a guarded repository: the
  edit is refused, with the reason.
- `agm guard check <path>` says `block` and exits 1.
- `agm installation validate -a` shows a `guard` row ok for each guarded space and each harness.
