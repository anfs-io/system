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

- [Overview](architecture/overview.md): the main pieces of anfs, what each one is for, how
  they connect, and what is on your machine once it is installed.
- [Signals, events and work](architecture/signals-events-work.md): how anfs notices that
  something happened on your machines, tells the people and agents who care, and turns a
  problem into a piece of work someone picks up.
- [How the parts talk](architecture/communication.md): the few ways the tools, anfsd, the
  dashboard and your agents pass word to each other, one name for each, and one flow from start
  to finish.
- [What anfs owns, wraps and plugs](architecture/own-wrap-plug.md): whether you can bring your
  own password manager, agent, bus or container engine, and how anfs meets each piece of software
  it stands on.
- [The document layers](architecture/document-layers.md): what to call when you build a page, a
  script or a tool on your document store, and what each part knows of your records.
- [Security](architecture/security.md): what your AI agents may and may not do on your machines,
  how far each safeguard holds, and what is not protected yet.

## Concepts

The few ideas that every anfs tool shares. Learn them once and the tools all make sense.

- [Sources and the catalog](concepts/sources-and-the-catalog.md): where everything anfs
  installs comes from, and how to add your own without forking anyone else's.
- [Resources](concepts/resources.md): how each thing you can install is written down, how
  to change one that ships or build on it, and how a change reaches everywhere it is used.
- [Spaces](concepts/spaces.md): how a piece of work gets a directory of its own, with its
  repositories, notes and agents' skills, and what a space passes on to the spaces inside it.
- [Events](concepts/events.md): how everything the tools do is written down, in which space and
  by whom, and how to read it or wait for something to happen.
- [Who asked for it](concepts/who-asked.md): how anfs knows what it may take away when you
  remove something, so that nothing another part of your setup still needs goes with it.
- [Files and settings](concepts/files-and-settings.md): where everything anfs puts on your
  machine lives, and how to see and change how each of its tools behaves.
- [Glossary](concepts/glossary.md): the words anfs uses, one for each idea, what each one
  means, and the words it avoids; and how your organisation keeps its own.
- [Space blocks](concepts/space-sections.md): how a new space's space.yml is filled in, each
  tool asking for its own part, and how to set the defaults for the spaces you make.

## Guides

Step-by-step help for getting something done. Pick the one that matches what you are trying to
do.

- [A new machine, from nothing to yours](guides/new-machine.md): you have a new Mac or Linux
  machine and want it set up the way you work, your settings winning over the shared ones, and
  the next machine one command away.
- [Just the package manager, for your own machines](guides/core-alone.md): you want anfs's
  package manager and your own config on your machines, and none of the agents or the fleet:
  `install.sh --core`, and what to add later if you change your mind.
- [A home lab, or a cluster you have](https://github.com/rws-io/anfs-extensions/blob/main/docs/home-lab.md) (rws's guide, with cim): you have a few machines, or one big
  one, and want to run your own private cloud on them: your applications on your own hardware,
  set up from a blank machine to a working site, all of it written down so you can rebuild it.
- [Run services on your machine](guides/services.md): your app needs a database and a cache,
  or you want a ready-made program running, each started the same way, given its own database,
  reached at a name you can type, and upgraded without losing its data.
- [An image of your own, and machines from it](guides/images-and-machines.md): you want
  virtual machines that start with your software already in them, the same on your laptop and on
  your server, and thrown away and back in a minute.
- [Ship your organisation's setup as one repo](guides/source-for-an-organization.md): you
  look after a team's tools and want its settings, services, agents' skills and workspaces in one
  repository that anyone adds with one command, built on what anfs ships rather than a copy.
- [Keep your host up to date](guides/upgrades.md): you want to be told when a new anfs, your
  sources' changes or newer software is ready, and to upgrade only when you say: now, or tonight.
- [Keep your organisation's secrets in its own repo](guides/secrets.md): you want your agents and
  tools to read your organisation's keys and tokens on every host that works for it, with no
  password manager asking and nothing readable in git.
- [Keep your work in a document store](guides/dsm.md): you want your project's plans, tasks and
  decisions written down where you and your AI agents both find them, with the questions agents
  ask you beside the work, and all of it on the dashboard.
- [Reorganise your spaces](guides/reorganise-spaces.md): your organisation's work has
  outgrown one space and you want to split it, moving each repository where it belongs with
  everything in progress in it kept as it is.
- [Set up your agents to follow your work](guides/agents.md): you want your AI agents to follow that work
  the way a team would: nothing changed on your main code without a plan behind it, and a brief
  for every session.
- [Get reports of what your space did](guides/reports.md): you want to be told what actually got
  done, the plans checked against the code, every week or for the space above.
- [Release a set of repos together](guides/releases.md): you want your repositories released as
  one version, each tagged in order with the notes checked against the work, and a release that
  stops halfway to pick up where it stopped.
- [Put the dashboard in your Dock and on your phone](guides/dashboard-app.md): you want the
  dashboard as an app of its own on your Mac, your Debian desktop or your iPhone, the count of
  what waits on you on its icon, and a notification when a message or an approval waits.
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
