# anfs documentation

anfs is a set of tools for running your own software on your own machines, with AI agents
doing much of the work beside you. Start with a guide if you have something to get done; read
the architecture when you want to know how it fits together. These pages describe anfs as it
is today. Each tool's full command reference is in its own README, and
[Reference](reference/README.md) lists them all.

## What's new

- [What's new in 0.50](releases/0-50.md): what this release changes for you, from following a
  stable release to choosing which notifications you get.

## Architecture

How anfs is put together, for when you want the big picture before you dive in, or need to know
why something works the way it does.

- [Overview](architecture/overview.md): the main pieces of anfs, what each one is for, and how
  they connect.
- [Signals, events and work](architecture/signals-events-work.md): how anfs notices that
  something happened on your machines, tells the people and agents who care, and turns a
  problem into a piece of work someone picks up.
- [How the parts talk](architecture/communication.md): the few ways the tools, anfsd, the
  dashboard and your agents pass word to each other, one name for each, and one flow from start
  to finish.
- [Security](architecture/security.md): what your AI agents may and may not do on your machines,
  how far each safeguard holds, and what is not protected yet.

## Concepts

The few ideas that every anfs tool shares. Learn them once and the tools all make sense.

- [Sources and the catalog](concepts/sources-and-the-catalog.md): where everything anfs
  installs comes from, and how to add your own without forking anyone else's.
- [Resources](concepts/resources.md): how each thing you can install is written down, how
  to change one that ships or build on it, and how a change reaches everywhere it is used.
- [Glossary](concepts/glossary.md): the words anfs uses, one for each idea, what each one
  means, and the words it avoids; and how your organisation keeps its own.
- [Space sections](concepts/space-sections.md): how a new space's space.yml is filled in, each
  tool asking for its own part, and how to set the defaults for the spaces you make.

## Guides

Step-by-step help for getting something done. Pick the one that matches what you are trying to
do.

- [Just the package manager, for your own machines](guides/core-alone.md): you want anfs's
  package manager and your own config on your machines, and none of the agents or the fleet:
  `install.sh --core`, and what to add later if you change your mind.
- [A home lab, or a cluster you have](guides/home-lab.md): you have a few machines, or one big
  one, and want to run your own private cloud on them: your applications on your own hardware,
  set up from a blank machine to a working site, all of it written down so you can rebuild it.
- [Keep your machine up to date](guides/upgrades.md): you want to be told when a new anfs, your
  sources' changes or newer software is ready, and to upgrade only when you say: now, or tonight.
- [Keep your work in a docs store](guides/dsm.md): you want your project's plans, tasks and
  decisions written down where you and your AI agents both find them, with the questions agents
  ask you beside the work, and all of it on the dashboard.
- [Reorganise your spaces](guides/reorganise-spaces.md): your organisation's work has
  outgrown one space and you want to split it, moving each repository where it belongs with
  everything in progress in it kept as it is.
- [Move your spaces and jobs to where anfs keeps them](guides/move-your-spaces.md): your machine
  was set up when your spaces were in `~/spaces` and your jobs in `~/work`, and you want them
  moved out of your home directory with every branch, change and worktree working as before.
- [Set up your agents to follow your work](guides/agents.md): you want your AI agents to follow that work
  the way a team would: nothing changed on your main code without a plan behind it, and a brief
  for every session.
- [Get reports of what your space did](guides/reports.md): you want to be told what actually got
  done, the plans checked against the code, every week or for the space above.
- [Release a set of repos together](guides/releases.md): you want your repositories released as
  one version, each tagged in order with the notes checked against the work, and a release that
  stops halfway to pick up where it stopped.
- [See what your dashboard is doing](guides/dashboard-telemetry.md): you want to know why a
  dashboard page was slow or failed: a trace of every page, a log line that leads to it, and
  every error grouped with the line of code it came from, all on your own machine.
- [Grafana on your tailnet](guides/grafana-on-the-tailnet.md): you want to see charts of how your
  machines are doing from your phone or laptop, anywhere, signed in automatically by your
  Tailscale account, with no extra passwords.

## Reference

- [Reference](reference/README.md): every tool's full README, and the specifications.

## Elsewhere

- [anfs.io/architecture](https://anfs.io/architecture/): the public overview of the Agent Native
  Full Stack.
- [anfs-io/docs](https://github.com/anfs-io/docs): for people who build anfs: its conventions and
  standards, how it got here, plans, decisions, the work in progress.
