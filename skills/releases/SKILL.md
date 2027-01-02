---
name: releases
description: "How to write and run a release with vrm. A release resource is releases/<name>/release.yml in a source, listing its parts (repos) in order, where each releases to and what it pins, the notes and the gate. A release runs cut, gate, freeze and record; versions are set at the freeze only, never on a push. Use when asked to define a release, cut, gate, freeze or record one, resume a stopped freeze, or see what a release would do (vrm cut -n); not for writing the notes themselves (the release-notes skill)."
---

# Releases: vrm

A **release** freezes a reconciled state. Its parts (repos) are versioned and tagged together,
in order. vrm is the tool, and its README and `vrm help releases|artifacts|freeze` are the full
manual. Use `vrm --help` and `vrm <command> -h` for the options.

## The resource

`releases/<name>/release.yml` in a source. It is data only and holds no code. It is found by
source priority like every resource (`vrm release definition list`, `vrm release definition show <name>`) and read where it is.

```yaml
version: 0.50.0                # the release's: vrm freeze sets it; cut takes the next minor
parts:                         # in order; a later part may pin what an earlier releases
  - {name: spec, repo: acme/spec}
  - {name: daemon, repo: acme/daemon, releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
  - {name: main, repo: acme/main, pins: [packages/acmed/pins.yml],
     check: "make test", ci: required}   # the gate runs check: in its checkout; no CI run found stops the freeze
notes: {report: release-notes, publish: docs/releases/, items: all}   # items: public (default) or all
gate: {waits: blocking}        # none | blocking | all
perf: {}                       # the gate times the benchmark set: warn +20%, fail +100% (warn:, fail:, floor: ms)
steps: {}                      # plugins: not yet; naming one stops its stage
```

When you write one:

- Name each `repo:` as `owner/name`, the address of the part's remote. vrm finds the checkout by
  that address and never by its path.
- Put policy in the resource, never in vrm.env: the tags' form (`tag:`), the notes and the
  gate.
- Order the parts so that a part that pins comes after the one it pins.
- A release's items are its parts' (their commits' `Dsm-Item:` trailers, or an item's
  `repo_names`), never the whole store's: the reconcile judges those, the notes list those.
- Notes published in a public repo hold only items tagged `public` (`notes.items: public`, the
  default: the gate stops on any other, naming it); `items: all` only for a store whose every
  title may be read there. Leave `notes.publish` out to keep the notes in the store.
- The gate writes no notes: it names the report of `notes.report`'s entry the store holds for
  the window, and freeze publishes it. Write them before the gate with the `release-notes` skill
  (`dsm fact list --entry release-notes --since <the cut's start> --until <its end>`), or after
  the record with `agm routine run release-notes --input release='<name> <version>'`.
- A repo's own checks (tests, lint) are its part's `check:`; `ci: required` when a release must
  never go out without a CI run at its commit.
- The release.yml may live outside its parts' repos: freeze sets its `version:` there and commits
  it (not pushed: push its source).

## Running one

```bash
vrm cut <release> -n        # the window and every step freeze would take; touches nothing
vrm cut <release>           # starts it (--version X.Y.Z; -f replaces one not yet frozen)
vrm gate <release>          # the family on each part at the cut, then the facts' reconcile (dsm fact list); a fail stops here
vrm gate <release> -n --json  # its rows, one table (THING RULE STATUS DETAIL); writes nothing
vrm freeze <release>        # per part: versions, pins, notes, tag, push, artifacts
vrm status <release>        # every step so far and its outcome
vrm record <release>        # the record in the document store (releases/<release>-<version>.md)
```

The record is the release schema's: `type: document, kind: release` (`dsm schema show
anfs/release`), checked before it is written. A store with records written at the schema's 1.0.0
(`frozen:`, a part's `name:`) stops the cut: `vrm migrate -n`, then `vrm migrate --item <id>` (one commit) in that store;
`vrm release definition validate <release>` checks the store's records.

- **A stopped freeze** says the part and the step. Fix the cause, then run `vrm freeze` again,
  and it resumes there. Never retag or force-push by hand: what was pushed stays.
- **A part with `releases_to`** waits for its `releases_to.sums` URL to appear (`vrm help
  releases-to`). If it does not appear in `ANFS_VRM_WAIT_TIMEOUT`, the freeze stops at that part and
  says so; freeze again waits again.
- **perf** (`perf:` in the resource): the gate times the benchmark set of the part holding the
  resource (lib/anfs/bench.sh; minutes) against the last release's rows of this host
  (`releases/<name>/perf.tsv`, `vrm perf list <release> --last`). Over `fail` stops it; only the
  person releases past it, with the reason: `vrm gate <release> --perf-why "..."`. Never pass
  `--perf-why` on your own. A gate again reuses the cut's timings (`--perf-again` times again).
  `vrm perf list <release> --now [package]` runs the set by hand and writes nothing.
- **Pushing, tagging and releasing reach real remotes.** Run `cut -n` and show it to the person
  before a real freeze, unless they asked for the freeze.

## Between releases

Nothing bumps a version between releases: the freeze sets them all, once (anfs-0iq1y). The gate
needs every part's repo to run the git hooks: a source is wired to the hook runner by `anfs
source pull`, any other repo by `git -C <repo> config core.hooksPath ~/.local/lib/anfs-git-hooks`.
