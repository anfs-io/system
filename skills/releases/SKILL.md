---
name: releases
description: "How to write and run a release with vrm. A release resource is releases/<name>/release.yml in a source, listing its parts (repos) in order, where each releases to and what it pins, the notes and the gate. A release runs cut, gate, freeze and record, and between releases the X.Y.0-dev.N pre-release is bumped on push. Use when asked to define a release, cut, gate, freeze or record one, resume a stopped freeze, see what a release would do (vrm cut -n), or fix a pre-push \"bumped: push again\"; not for writing the notes' report resource (rsm)."
---

# Releases: vrm

A **release** freezes a reconciled state. Its parts (repos) are versioned and tagged together,
in order. vrm is the tool, and its README and `vrm help releases|artifacts|freeze` are the full
manual. Use `vrm --help` and `vrm <command> -h` for the options.

## The resource

`releases/<name>/release.yml` in a source. It is data only and holds no code. It is found by
source priority like every resource (`vrm list`, `vrm show <name>`) and read where it is.

```yaml
version: 0.51.0-dev.3          # the release's; never hand-bump it (vrm bump, vrm freeze)
parts:                         # in order; a later part may pin what an earlier releases
  - {name: spec, repo: acme/spec}
  - {name: daemon, repo: acme/daemon, releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
  - {name: main, repo: acme/main, pins: [packages/acmed/pins.yml]}
notes: {report: release-notes, publish: docs/releases/}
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

## Running one

```bash
vrm cut <release> -n        # the window and every step freeze would take; touches nothing
vrm cut <release>           # starts it (--version X.Y.Z; -f replaces one not yet frozen)
vrm gate <release>          # rsm reconciles the window; blocking findings stop here
vrm freeze <release>        # per part: versions, pins, notes, tag, push, artifacts
vrm status <release>        # every step so far and its outcome
vrm record <release>        # the record in the docs store (releases/<release>-<version>.md)
```

- **A stopped freeze** says the part and the step. Fix the cause, then run `vrm freeze` again,
  and it resumes there. Never retag or force-push by hand: what was pushed stays.
- **A part with `releases_to`** waits for its `releases_to.sums` URL to appear (`vrm help
  releases-to`). If it does not appear in `VRM_WAIT_TIMEOUT`, the freeze stops at that part and
  says so; freeze again waits again.
- **perf** (`perf:` in the resource): the gate times the benchmark set of the part holding the
  resource (lib/anfs/bench.sh; minutes) against the last release's rows of this host
  (`releases/<name>/perf.tsv`, `vrm perf <release> --last`). Over `fail` stops it; only the
  person releases past it, with the reason: `vrm gate <release> --perf-why "..."`. Never pass
  `--perf-why` on your own. A gate again reuses the cut's timings (`--perf-again` times again).
  `vrm perf <release> --now [package]` runs the set by hand and writes nothing.
- **Pushing, tagging and releasing reach real remotes.** Run `cut -n` and show it to the person
  before a real freeze, unless they asked for the freeze.

## Between releases

On push, the pre-push piece of a part's repo runs `vrm bump`. It commits `versions: ...` and
refuses the push with `bumped: push again`. Push once more and it goes. That refusal is not a
failure.

A repo is wired to the hook runner by `anfs hook install <repo>`, and `git config vrm.bump off`
turns the piece off.
