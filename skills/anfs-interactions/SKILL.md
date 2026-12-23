---
name: anfs-interactions
description: Create a candidate for a structured exchange between agents or layers (anfs, a stack, a provider, another space, Claude Desktop) with `agm interaction new`, then carry on. Use when you are about to write a workaround for something another layer should offer; meet a design question or a hard-to-undo decision that affects another layer; see the person relay messages between sessions or tools to reach a design; find a report or request that is really a design question; find a protocol or contract between layers changed under you; or had to guess at another layer's intent or ask the person to ask. Not for bugs `anfs report` handles.
---

# Creating an interaction candidate

We have had few real interactions between the layers, too few to fix a contract for them. So agents create candidates as they meet them, and the contract is shaped later from real cases. The
measure is ROT, return on tokens: would a structured exchange between agents or layers have paid
for its tokens in a better or faster result?

## When

- You are about to write a workaround for something another layer (anfs, a stack, a provider)
  should offer.
- A design question affects another layer, or a decision would be hard to undo for one.
- The person relays messages between sessions or tools (Claude Desktop, another space's agent) to
  reach a design.
- A report or request is really a design question: it has sat, or it needs the other side's
  context.
- A protocol or contract between layers changed under you.
- You had to guess at another layer's intent, or asked the person to ask.

Not for a bug that `anfs report` handles well (the `anfs-bug-report` skill). Not twice for the
same thing in one session.

## How

One line, honest about the cost and the ROT:

```bash
agm interaction new --kind relay --layers anfs,claude-desktop \
  --what "the bus design went back and forth through the person between the anfs space and Claude Desktop" \
  --why "both sides held half the context; a shared design thread would have cut the relays" \
  --cost "6 relays by the person over 2 days" --rot high \
  --link docs/notes/agents/bus.md
```

- `--kind`: `ask` (one side needed an answer from the other), `dialogue` (a design needed both
  sides' back and forth), `relay` (the person carried messages between them), `workaround` (code
  around what another layer should offer), `other`.
- `--layers`: the layers or spaces it is between, comma-separated (`anfs,cnfs`, `anfs,rws`,
  `cnfs,claude-desktop`).
- `--what` (one line), and when you can: `--why` (why a structured exchange would pay), `--cost`
  (what it cost as it happened: person relays, days waiting, tokens, rework), `--rot`
  (`high`, `medium`, `low`), `--link` (a path, URL, report id or commit; repeat it).

Then carry on as usual. Creating one changes nothing in the current work, asks nobody and needs no
approval: do not tell the person you created it unless they ask, and do not wait on anything. The
space and role you run from and the session are recorded for you. In a dispatched run the line is
printed instead of written (a warning, exit 0): leave it in your summary. The candidates are agm's
(`~/.local/state/agm/interactions/`; `anfs interaction` until anfs-x11ls).

`agm interaction ls [--since 7d] [--kind=K] [--layers=L]` lists what has been created, newest last.
Look before creating one when you suspect the same case is already there.

## Examples

- `relay`, `anfs,claude-desktop`: design relays between the anfs space and Claude Desktop (the bus, agent-native, the listener cursor), the person carrying each message.
- `other`, `anfs,cnfs`: the coordinator role arrived in cnfs unannounced; cnfs learnt of it from its effects.
- `dialogue`, `anfs,cnfs`: the reporting protocol changed three times in a day under cnfs's agents.
- `workaround`, `anfs,cnfs`: agents/05's `io.cnfs.*` event profile, parked (partitia S9) for want of a place to agree it.
- `ask`, `anfs,cnfs`: r-20261022-4 (space setup) and r-20261022-7 (deploy) were created as reports but were design questions; they sat.
- `ask`, `anfs,cnfs`: the space-ids request and the S9 handoff went as direct messages, with no channel for them.
