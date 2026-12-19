---
name: orient
description: Learn a space or project you have never seen before you work in it - its docs store and the stores above it, what each unit is for, what is open, what waits on the person, what was decided - with chorus, then search it for what you need instead of reading it whole. Use at the start of work in an unfamiliar space or repo, when asked "what is this project", "where are we", "get up to speed", "what is going on here", or before planning in a space whose items you have not read; not for a project chorus does not manage (chorus brief prints nothing there).
---

# Orienting in a space

You never hold a store whole: years of items and documents are retrieval, not reading. Learn the
shape, then ask. Information flows down the tree: what a space's parent spaces' docs say holds in
it too, so read your store, then the stores above it, nearest first.

Run each step in the directory you will work in; add `--json` where you read the output with a
program.

## 0. What is in force

0. `chorus notice list --in-force`: the register's notices in force for this space (what the
   organisation expects everyone to know: final, not superseded or expired, addressed to it), the
   oldest first. Read each one's summary (`chorus notice show <id>`); ROLE and STATUS say what
   this space owes (a Consulted space responds with `chorus notice respond <id>`, a Responsible
   one acts through an item whose `refs:` names the notice). A notice outranks anything older
   below it. Nothing printed: nothing is in force; go on.

## 1. Where you are

1. `chorus brief`: the store (a space's repository of role docs), its space, its level, the repos
   it governs, and the stores above it ("Above it, and read with it"). Nothing printed: chorus does
   not manage this directory; stop here.
2. `chorus store show <store>`: its id, settings, what each priority means, and `Above:` (each
   store above, its space and source id: the `--repo` to read it by).

## 2. What it is for

3. `chorus units`: each unit's objective and state, the store's map. For a store above:
   `chorus units --repo <its source id>`.
4. `chorus decisions` (newest first) and `chorus docs --type adr,standard,guide`: what was settled
   and how things are done. Read a decision before you work against it.
5. The latest report or digest, when the store keeps them (`chorus report list`; `chorus docs
   --type report --sort=-date`): what happened recently, in a page.

## 3. What is open

6. `chorus list --up --state ready,draft`: the open items here and above (STORE says whose), the
   most urgent with `--sort=priority`. `--needs person` is what waits on the person; `chorus
   questions` what was asked of them and not answered.
7. `chorus list --up --unit <unit>` for the unit you will touch; `chorus show <id>` for an item
   (an id with the prefix of a store above is read from that store; `chorus show <ref> --up` finds
   a unit or document above too).

## 4. Then ask

8. `chorus search <words>`: items, units, documents, questions, commit subjects and events, in
   your store and every store above it, the work first and the best matches first, what matched
   marked « ». Narrow it: `--type item,doc`, `--kind bug`, `--store <store>`, `--since 30d`,
   `--here` (your store only). A word is matched as written (`anfs-7k3q` is a phrase), `word*` is a
   prefix, `OR` and `NOT` in capitals are operators. Search before you conclude something is not
   written down.

## What to leave out

- Done and dropped items are history: read them when the question is how something came to be.
- An item or document marked superseded points at what replaced it: read that one.
- The register's whole history (`chorus notice list`, without `--in-force`): withdrawn,
  superseded and expired notices are history, as done items are.

## Then

Say in one or two lines what you found (the store, what is above, the units that matter, what is
open for your task) and carry on with the chorus skill: the item for your work, its trailer, its
findings.
