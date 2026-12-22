# agm

agm, the agent manager: the agents a source defines, the harnesses that run them, what each
harness gets, a space's long-running agents, and the runs dispatch starts (anfs-io/docs
anfs-1msga; core's AGENTS.md, "agm: agents, harnesses, session hosts").

```bash
agm ls                       # AGENT STATUS HARNESS RUN DESCRIPTION (the catalog kind agents/)
agm show <agent>             # one definition: its spec and instructions
agm harness ls|show          # the harness packages (meta.harness) and their adapters
agm host ls                  # the session hosts (meta.session_host), the one in use
agm sync [-n]                # every harness gets the instructions, skills, MCP servers, hooks
agm check                    # the drift, one row a harness and part; exit 1 when not ok
agm up|down|status [space]   # a space's run: always agents, which anfsd keeps running
agm attach <space>/<role>    # join the running session (the session host's attach)
agm guard ls|show|check      # the guard: a space's policy on its repos' default branches
agm skip <reason>|ls|end     # the person's way past it, at a terminal (never an agent's)
agm run ls|show|logs|stop    # dispatch's runs (was anfs agent)
agm rules|match|unhandled|redispatch|pause|resume|paused
agm help agents|harnesses|hosts|guard
```

- A definition: `agents/<name>/agent.yml` in a source, checked against
  `~/.local/share/agm/agent.schema.yml` (`agm help agents`).
- A harness or session host is a package with an adapter in `~/.local/lib/agm.d/<package>/`
  (`adapter`, `session-host`); agm names none of them.
- The guard (`agm help guard`): space.yml's `guard: {level, except}`, cascading from the
  organisation's root space; the harnesses' adapters enforce it (`adapter guard check`).
- Settings: `~/.config/agm/agm.env` (`AGM_INSTRUCTIONS`, `AGM_SESSION_HOST`, `AGM_POLL`,
  `AGM_RETRY`, `AGM_GUARD_LEVEL`); this machine's values in `agm.local.env`.
- Tests: `bats tests/agm.bats tests/runs.bats tests/guard.bats </dev/null` (a temp HOME, stub ppm, psm, wsm,
  harness adapter and session host).
- `anfs tool check agm`.
