---
name: anfs-bug-report
description: Report a bug in an anfs tool (anfs, ppm, pcm, pmm, psm, wsm, or a stack tool such as ovm or cim) with `anfs report`, then follow it until the fix is on this machine. Use when one of those tools does something wrong — a wrong result, a crash, a misleading message — not for a bug in the code you are writing with them. Invoked with no bug in hand (`/anfs-bug-report check`, or just to try it), it runs `anfs report check`.
---

# Reporting a bug in an anfs tool

Triggers when an anfs tool (core or stack) misbehaves; not for bugs in your own project.

`anfs report` builds the issue (your fields plus the diagnostics it gathers: versions, each
source's commit and state, installed packages, the log's recent failures) and files it where this
machine's `ANFS_REPORT_TO` says: GitHub or a file. **You never choose the destination, never call
`gh`, and never write the issue anywhere yourself.**

## Check mode

Invoked with no bug in hand (`/anfs-bug-report check`, or to test the skill): run
`anfs report check` and relay its rows as printed (`CHECK STATUS DETAIL`, `ok` or `fail` each:
where reports go and from which settings file, gh and its login or the file, the origins of
anfs's sources holding packages (anfs/kernel, anfs/extensions), this skill's install). Exit 1 means a row failed; its DETAIL says what to do.

## Reporting

1. **Reproduce it minimally.** The smallest command line that shows it; in a temp `HOME` when it
   can be (never against real state you are not sure of). Note the exact output and exit code.
2. **Run `anfs report`** with the fields:

   ```bash
   anfs report --package anfs/pcm --title "pcm up hangs when the network is missing" \
     --expected "an error naming the network" \
     --actual "hangs; ^C after 60 s; exit 130" \
     --steps "pcm up x  (x's compose.yml names network y, which does not exist)"
   ```

   `--package` is the package (`<org>/<name>`, or an installed name); its source owns the report
   (none: core). Long text: `--body-file F`, or `--body-file -` with it on stdin. `-n` shows the
   report and where it would go without creating it.
3. **Exit 77** (GitHub asks before creating it, and you have no terminal): show the person what it
   printed (the repo, any possible duplicates) and rerun with `-y` only when they say so. If a
   duplicate is the same bug, say so and do not create it.
4. **Keep the id it prints** (`r-20261022-1`, or `owner/repo#42`) and name it in later messages,
   plans and commits about this bug. `anfs report show <id>` prints the report (a file report's
   record; a GitHub issue), so whoever fixes it reads it there, not in the file.

A file report's record is its own file in the toolkit's state, one per report; the file
`ANFS_REPORT_TO` names (a `BACKLOG.md`) shows them and is written by the toolkit: never edit a
report's section there yourself. A report created in a space with dispatch rules may start an
agent on it (`anfs agent ls`); under a rule with `land:` its fix waits in that person's `anfs
inbox`, and anfsd lands it and closes the report once they approve. **Do not message anyone to
say you created it**: the report and its events are the message; wait for it (below).

## Waiting for the fix

Run `anfs report wait <id> [--timeout SECS]` as a **background command**, so your harness tells
you when it exits: 0 means the fix is in this machine's checkout of the source (`anfs report status
<id>` says `available`), 1 a timeout. It waits on events, not on a timer: it looks again when the
report is closed (`report.closed`) and when a source is updated (`source.updated`, from `anfs source
update`), so it costs nothing while it waits. Meanwhile carry on with other work, or
hand the blocked part to someone else; when it exits 0, resume what the bug blocked.

The event way, for the closing itself rather than its arrival here: `wsm event ls -f --once
--type report.closed --subject <id>` (in the space the report is created in; `anfs event ls` for a
GitHub report, which goes to the machine scope), also as a background command: it prints the
`report.closed` event and exits 0 when whoever merges the fix runs `close`, at once if that
already happened.

`anfs report status <id>`: `open`, `fixed` (closed, not yet in this checkout: `anfs source update`
brings it), or `available`; exit 0 only for `available`, 2 for an unknown id.

## Closing

Whoever merges the fix runs `anfs report close <id> --commit <sha> [--source <org>/<label>]`. It
records the commit on the report (the record's `Status:` line, then the file's; a GitHub comment,
then the issue closed), which is what `status` and `wait` read. A dispatched agent never closes:
it ends with a summary. Under a rule with `land:`, anfsd closes it after the install (or the
merge, when nothing installed changed) that the person approved in `anfs inbox`; otherwise the
person (or the session acting for them) merges and closes.
