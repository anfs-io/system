# Events

Something changed on your machine and you want to know what, when and who did it: which package
was upgraded last night, which agent cloned that repository, why a space looks different from
yesterday. Every anfs tool writes down what it does as an **event**, in one log you can read and
search, filed under the space it happened in. This page is what an event is, where the log is,
and how to read it.

## One line for each thing that happened

An event is one line of JSON: a CloudEvent, the open standard for describing that something
happened. Each says what happened (its **type**), to what (its **subject**), when, where (the
space, and the host) and who did it (the **actor**: you at a shell, or an agent session):

```json
{"specversion":"1.0","id":"01a16d0d-0f99-7559-8a79-6592cd9b080b","source":"/anfs/machine",
 "type":"io.anfs.package.installed","subject":"anfs/git","time":"2026-12-20T08:35:34.937Z",
 "actor":"shell:you","host":"laptop","severity":"info","anfsv":1,
 "data":{"package":"git","version":"0.7.0","from":"0.6.0"}}
```

A type is a noun and a verb: `package.installed`, `source.pulled`, `space.completed`,
`question.answered`. Its **severity** is `debug`, `info`, `warn` or `error`; a type whose verb is
`failed`, `refused` or `denied` is an error unless the tool says otherwise.

The format is a specification of its own, [anfs-io/events](https://github.com/anfs-io/events),
so a program in any language can write and read the same events. Each organisation's tools write
under its own name: anfs's tools `io.anfs.*`, a tool from cnfs's packages `io.cnfs.*`, from the
organisation of the source the tool's package comes from (`anfs organization list` names them).
All of them go to the same log, and the readers take them; `--type` takes the short type
(`package.installed` for anfs's, `cnfs.release.made` for cnfs's).

## What is an event

A tool writes one event for each change it completed that someone else may act on: a package
installed, a record filed, a release made, once per thing. Never for a read, a dry run (`-n`), a
poll, or what the toolkit's service already writes (containers starting and stopping, runs,
approvals). That keeps the log a list of facts worth reacting to.

## Where the log is

```text
~/.local/state/anfs/events/
  <space id>/2026-12.jsonl     one file a month (UTC), for each space
  machine/2026-12.jsonl        what happened on the machine, in no space
```

An event goes to the space it happened in: the space whose directory the tool ran in (the
nearest `space.yml` at or above it), or the one `ANFS_SPACE` names. Anything else, an install
in your home directory, is the machine's. The files are the record: lines are only ever added,
never rewritten, so `grep` reads them as well as any tool. Writing an event never makes a
command fail; `ANFS_EVENT_LOG=off` turns the log off for a command.

## Reading it

```sh
anfs event ls                              # every space and the machine, oldest first
anfs event ls acme/web --since 2d          # one space, the last two days
anfs event ls acme/ --type 'package.*'     # a space and every space under it, one kind
anfs event ls --severity warn+ --since 1d  # what went wrong today
wsm event ls                               # the active space
```

Each row is `EVENT SUBJECT SPACE BY`: the time and type, what it was about, the space and who
did it. The list flags filter any column (`--subject`, `--by`, `--host`, `--source`); `--json`
gives the lines as stored; `--limit` and `--offset` page through a long log.

To wait for something, follow the log: `anfs event ls -f` prints each event as it is written,
and `-f --once --type <type> --subject <subject>` waits for one match and exits, which is how a
script waits for another tool to finish. `--cursor FILE` remembers where you stopped, so the
next read takes up exactly there.

## Who acted

The actor is who ran the command: `shell:<your user>` at your own shell, or the harness and its
agent session (`claude:2e9431a0`) when an AI agent ran it. `ANFS_ACTOR` names one yourself, for
a script of your own. So the same log answers "what did I do" and "what did my agents do", each
filtered with `--by`.

## Beyond this machine

Nothing else is needed for the log to work: it is files on your disk. When you add the bus, it
carries every space's events to the other hosts you join and to your agents, and the dashboard
shows them; see [How the parts talk](../architecture/communication.md) and [Signals, events and
work](../architecture/signals-events-work.md).
