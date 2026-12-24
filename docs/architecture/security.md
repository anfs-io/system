# Security: how anfs keeps agents in bounds

So you are letting AI agents work on your machines: fixing bugs, writing code, running your
tools. You want them to get on with it, and you want to know what stops them doing things behind
your back: pushing your work, installing software, acting as you on GitHub. This page says what
anfs does about that today, how far each part holds, and what it does not do yet.

> This page is a first draft. It describes only what is true in this release; where something is
> planned but not built, it says so.

## The short version

| What | Today |
| --- | --- |
| What a dispatched agent may not run | a fixed list anfsd hands each agent, as far as that kind of agent can be held to it (below); a guard against mistakes, not a wall |
| What it may not read or write | Claude Code: enforced by its sandbox; the other kinds: little or nothing (below) |
| Your default branches | agm's guard (a space's before-edit hook), if you use agm, and your git host's branch protection |
| Programs calling your tools | the toolkit API's grants: read, write, and commands only you at a terminal may run |
| Secrets | resolved when a command runs (fnox, from the extensions), never written into your files |
| The dashboard | on this machine only (`127.0.0.1`), or on your tailnet, never the open internet |

## What a dispatched agent may not run

When anfsd starts an agent for you (a rule's run), the agent may not run `git push`, `gh`,
`sudo`, `launchctl`, `systemctl` or the toolkit's API, nor any command of the toolkit that
changes something (installing or removing packages, stacks and spaces, changing the
organisations and sources, the bus, the agents, answering your messages) unless the rule
that started it names that command. The list is read from the commands themselves, so a new or
renamed command is denied until a rule names it. Reading is allowed. Merging, installing and pushing what an agent made are yours: anfsd waits
for your answer (`agm message ls --to person`), or lands it by itself only where a space's `anfsd.approvals` say
`auto`.

The list is matched on a command's first words, so treat it as a guard against an agent's
mistakes, not as a security boundary: the same thing done another way (through `bash -c`, an
interpreter, another tool that pushes or fetches) is not on the list. What actually holds an
agent is what its harness confines: its sandbox, the files it may read and write, the network it
may reach. That part differs by agent.

## What each kind of agent can be held to

anfsd starts agents in several harnesses, which do not all offer the same controls. anfs
hands each one what it can take:

| Agent | Commands it may not run | Files it may not read or write |
| --- | --- | --- |
| Claude Code | **enforced**: its permission rules deny each one, and its sandbox has no network, so a push or a `gh` call fails anyway | **enforced** by its sandbox: no credentials (SSH keys, GitHub and git tokens, netrc), no writing outside its job or into `~/.config/anfs` |
| OpenCode | denied by its permission settings, which OpenCode itself calls advisory | one permission for outside the project; credentials stay readable |
| Antigravity | not denied: the list is only in what the agent is told | its own sandbox and directories, no read/write split |
| Pi | not denied: the list is only in what the agent is told | nothing |

That is why the spaces that matter most run Claude Code. For the others, the list of what an
agent may not do is still in what it is told, and a well-behaved agent follows it; a misbehaving
one is not stopped.

## Your default branches: the guard

agm's guard (see [Set up your agents](../guides/agents.md)) covers the default branches of a
space's repositories: at `block` an agent's edit there is refused, so work
happens on a branch; at `warn` it goes through with a warning. Protect the default branch on your
git host too: that holds whatever command pushed, and however.

## Programs calling your tools: the toolkit API

The dashboard, and any program you write with the SDK, reach your tools through the toolkit API
(`anfs rpc`). Each call needs a grant: **read** for commands that only look, **write** for
anything that changes something. A few commands need you at a terminal (they sign in, or open a
browser): the API never runs those, whatever the grant.

## Secrets

anfs keeps secrets out of your files. With the extensions' fnox, a command that needs a secret
gets it from your vault as it runs, and nothing is written to disk. Claude Code agents started by
anfsd cannot read your SSH keys or your GitHub and git tokens; the other agents can (above).

## The dashboard

The dashboard listens on this machine only (`127.0.0.1`) unless you say otherwise. To reach it
from your phone or laptop, serve it on your tailnet with tsm: tsm serves to the tailnet only (it
never runs Tailscale's funnel, and warns when a port it serves is on it).

## What anfs does not protect yet

- **Agents run as you.** A dispatched agent runs under your own account: whatever its harness
  does not confine, it can do as you can. Real containment comes from isolation (an agent in a VM or a sandbox of
  its own, with only its job mounted), which is being worked out; until then, the harness's own
  sandbox is the boundary, and only Claude Code's is enforced.
- **What agents may run cannot be set per machine, organisation or space yet.** The list above
  is anfsd's, the same everywhere.
- **Installing a package runs its install script as you.** Install only from sources you trust.
- **anfs's own tools run as you.** Nothing yet separates a small trusted core, under its own
  identity, from the rest; a package's code can do anything you can.
