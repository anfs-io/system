---
name: orient
description: Learn a space or project you have never seen before you work in it - its document store and the stores above it, what each unit is for, what is open, what waits on the person, what was decided - with dsm, then search it for what you need instead of reading it whole. Use at the start of work in an unfamiliar space or repo, when asked "what is this project", "where are we", "get up to speed", "what is going on here", or before planning in a space whose items you have not read; not for a directory no space's document store covers (dsm store show says so there).
---

# Orienting in a space

You never hold a store whole: years of items and documents are retrieval, not reading. Learn the
shape, then ask. Information flows down the tree: what a space's parent spaces' docs say holds in
it too, so read your store, then the stores above it, nearest first. The `dsm` skill is how to
read and write them, their items and units too; load it with this one.

Run each step in the directory you will work in; add `--json` where you read the output with a
program.

## 0. What is in force

0. `dsm notice list --in-force`: the register's notices in force for this space (what the
   organisation expects everyone to know: final, not superseded or expired, addressed to it), the
   oldest first. Read each one's summary (`dsm notice show <id>`); ROLE and STATUS say what this
   space owes (a Consulted space responds with `dsm notice respond <id>`, a Responsible one acts
   through an item whose `refs:` names the notice). A notice outranks anything older below it.
   Nothing printed: nothing is in force; go on.

## 1. Where you are

1. `dsm store list`: the stores this machine finds (`STORE SPACE KIND SOURCE REPOS`). `dsm store
   show --space <space>` is the one your space reads (its own, or the nearest above it): its id,
   settings, the repos whose commits count for its items, what each priority means, and `Above:`
   (each store above, its space and source id: the `--store` to read it by). No store for your
   directory: no space's docs cover it; stop here.

## 2. What it is for

2. `dsm document list --kind unit`: each unit's objective and state, the store's map. For a store above:
   `dsm document list --kind unit --store <its source id>`.
3. `dsm document list --kind decision` (the units' decisions, newest first), `dsm decision list` (the
   ADRs) and `dsm document list --kind adr,standard,guide`: what was settled and how things are done. Read a decision before you work against it.
4. The latest report or digest, when the store keeps them (`dsm document list --kind report`,
   the last row; `dsm show <id>`): what happened recently, in a page.

## 3. What is open

5. `dsm item list --up --state ready,draft`: the open items here and above (STORE says whose), the
   most urgent with `--sort=priority`. `--needs person` is what waits on the person; `dsm
   question list` what was asked of them and not answered.
6. `dsm item list --up --unit <unit>` for the unit you will touch; `dsm item show <id>` for an item (an id
   with the prefix of a store above is read from that store; `dsm show <ref> --up` finds any
   record or document above too).

## 4. Then ask

7. `dsm search <words>`: items, units, documents, questions, commit subjects and events, in your
   store and every store above it, the work first and the best matches first, what matched marked
   « ». Narrow it: `--type item,doc`, `--kind bug`, `--store <store>`, `--since 30d`, `--here`
   (your store only). A word is matched as written (`anfs-7k3q` is a phrase), `word*` is a prefix,
   `OR` and `NOT` in capitals are operators. Search before you conclude something is not written
   down.

## What to leave out

- Done and dropped items are history: read them when the question is how something came to be.
- An item or document marked superseded points at what replaced it: read that one.
- The register's whole history (`dsm notice list`, without `--in-force`): withdrawn, superseded
  and expired notices are history, as done items are.

## Then

Say in one or two lines what you found (the store, what is above, the units that matter, what is
open for your task) and carry on with the `dsm` skill: the item for your work, its trailer, its
findings. Where the space has a workflow of its own over the store (a brief at the session's
start, a guard on its branches), its skill says the rest.
