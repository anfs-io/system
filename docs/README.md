# anfs documentation

For people who use anfs: how it works, what you are looking at, and how to get it working. These pages describe anfs as
it is now. Each tool's command reference stays in its package's README; [Reference](reference/README.md)
indexes them.

## Architecture

How the pieces fit.

- [Overview](architecture/overview.md): sources, kinds and their tools, stacks, spaces, the event
  log and the bus, the toolkit API, agents.
- [Signals, events and work](architecture/signals-events-work.md): telemetry, the bus and chorus
  items, and how a failure becomes one piece of work.

## Concepts

The ideas the tools share.

- [Sources and the catalog](concepts/sources-and-the-catalog.md): the source lists, priority,
  finding a name, layering, your own repo, stacks.

## Guides

What to do for a goal.

- [A home lab, or a cluster you have](guides/home-lab.md): pmm, pcm and cim, from an empty host
  to a converged site.
- [Set up chorus for a project](guides/chorus.md): a docs store (a space's `role: docs`), items, and what
  agents see.
- [Grafana on your tailnet](guides/grafana-on-the-tailnet.md): telemetry's Grafana at `/grafana`
  beside the ui, signed in by your tailnet identity.

## Reference

- [Reference](reference/README.md): every tool's README across core and stack, and the specs.

## Elsewhere

- [anfs.io/architecture](https://anfs.io/architecture/): the public overview of the Agent Native
  Full Stack.
- [anfs-io/docs](https://github.com/anfs-io/docs): for people who build anfs: its conventions and
  standards, how it got here, plans, decisions, the work in progress.
