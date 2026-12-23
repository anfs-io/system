#!/usr/bin/env bats
# agm: the definitions (agents/<name>/agent.yml in a test source), the harnesses and session hosts
# (packages a stub ppm says are one), sync and check, a space's long-running agents (up, down,
# status: the files anfsd reads and writes) and agm __exec (what anfsd runs: the lease, the
# session on a stub session host, each batch delivered; headless, each batch a turn), run as a
# person runs them, in a temp HOME with every XDG directory inside it. ppm, psm and wsm are stubs
# printing what a test wrote; the harness and the session host are stub adapters: no harness is
# ever found or run, no token spent.
#   bats packages/agm/tests/agm.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL AGM_AGENT_DIR

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  PKG="$REPO/packages/agm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # nothing of the caller's: its settings, its directories, its colour, an agent harness's
  unset $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!AGM_@}" "${!ANFSD_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_SCOPE
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$REPO/distro/lib/anfs" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 ANFS_TABLE=tsv FX="$T/fx"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/agm" "$HOME/.config/anfs" "$FX" "$T/bin" \
    "$HOME/.local/share/anfs/sources/mine" "$HOME/mine/agents"
  ln -s "$PKG/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$PKG/home/.local/lib/agm" "$HOME/.local/lib/agm"
  mkdir -p "$HOME/.local/share/agm" && ln -s "$PKG/home/.local/share/agm/agent.schema.yml" "$HOME/.local/share/agm/agent.schema.yml"
  ln -s "$PKG/home/.config/agm/agm.env" "$HOME/.config/agm/agm.env"
  # the sources: one organisation, mine, its source ~/mine
  printf 'organizations: {}\n' > "$HOME/default-machine.yml"
  export ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  printf 'organizations:\n  mine: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/mine/anfs"
  # agm's kind, agents/, as the kinds register has it when the package is installed (its cache)
  mkdir -p "$XDG_STATE_HOME/anfs/kinds"
  echo "agents resource agent agm agent.yml package=anfs/agm" > "$XDG_STATE_HOME/anfs/kinds/declared"
  # the stubs: each prints the fixture file its arguments name (fx/<tool>-<words>.json), else []
  local t
  for t in ppm psm wsm; do
    cat > "$T/bin/$t" <<STUB
#!/usr/bin/env bash
printf '%s\n' "$t \$*" >> "$FX/calls"
case "\$*" in
  "lease claim"*) echo claim-1; exit 0 ;;
  "lease renew"*|"lease release"*) exit 0 ;;
  "wait "*) n=\$(cat "$FX/waits" 2>/dev/null || echo 0); echo \$((n + 1)) > "$FX/waits"
            if [[ -f "$FX/batch-\$((n + 1))" ]]; then cat "$FX/batch-\$((n + 1))"; exit 0; fi
            [[ -f "$FX/batch-\$((n + 1)).rc" ]] && exit \$(cat "$FX/batch-\$((n + 1)).rc"); exit 1 ;;
esac
k="\${*//--json/}"; k="\${k//--all/}"; k=\$(printf '%s' "\$k" | sed 's/--*\([a-z]\)/\1/g' | tr -s ' ' | sed 's/^ //;s/ \$//;s/ /-/g')
f="$FX/$t-\$k.json"
if [[ -f "\$f" ]]; then cat "\$f"; elif [[ "\$*" == *--json* ]]; then echo '[]'; fi
STUB
    chmod +x "$T/bin/$t"
  done
  export PATH="$T/bin:$PATH"
  STATE="$HOME/.local/state/anfsd"
}

teardown() {
  [[ -z "${SLEEPER:-}" ]] || kill "$SLEEPER" 2>/dev/null || true
}

agm() { run --separate-stderr "$HOME/.local/bin/agm" "$@" </dev/null; }
jq_() { yq -p json -o json -I0 "$2" <<< "$1"; }
jr() { yq -p json -r "$2" <<< "$1"; }

# An agent definition <name> in ~/mine/agents with <agent.yml text> (\n-escaped), and instructions.md
def() {
  mkdir -p "$HOME/mine/agents/$1"
  printf '%b' "$2" > "$HOME/mine/agents/$1/agent.yml"
  printf '# %s\nYou coordinate.\n' "$1" > "$HOME/mine/agents/$1/instructions.md"
}

coordinator() {
  def coordinator 'description: The coordinator\ninstructions: instructions.md\nharness: h1\nmodel: big\nskills: [mine/dsm]\nmcp: [grafana]\nwake: [report.created, "run.*"]\nrun: always\nbudget_usd: 5\n'
}

# Two harness packages (h1 with an adapter and its command, h2 with neither) and their skills folders
harnesses() {
  cat > "$FX/ppm-list-meta-harness.json" <<JSON
[{"package":"mine/h1","status":"installed","version":"1.0.0","value":"{\"name\":\"h1\",\"title\":\"Harness One\",\"command\":\"h1cmd\",\"instructions\":{\"user\":\"~/.h1/AGENTS.md\",\"project\":\"AGENTS.md\"},\"mcp\":{\"project\":\".h1.json\"}}"},
 {"package":"mine/h2","status":"installed","version":"2.0.0","value":"{\"name\":\"h2\",\"command\":\"h2cmd\",\"instructions\":{\"user\":\"~/.h2/RULES.md\"}}"},
 {"package":"mine/h3","status":null,"version":"0.1.0","value":"{\"name\":\"h3\"}"}]
JSON
  cat > "$FX/ppm-list-meta-skills.json" <<JSON
[{"package":"mine/h1","status":"installed","value":"{\"user\":\"~/.h1/skills\",\"project\":\".h1/skills\"}"}]
JSON
  printf '#!/bin/sh\n' > "$T/bin/h1cmd"; chmod +x "$T/bin/h1cmd"
  mkdir -p "$HOME/.local/lib/agm.d/h1"
  cat > "$HOME/.local/lib/agm.d/h1/adapter" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  hooks) [[ "$2" == check ]] && { [[ -f "$HOME/.h1/hooks" ]] && echo "in ~/.h1/settings" || { echo "not in ~/.h1/settings"; exit 1; }; }
         [[ "$2" == sync ]] && { mkdir -p "$HOME/.h1"; touch "$HOME/.h1/hooks"; echo "hooks written"; } ;;
  mcp) [[ -f "$2/.h1.json" ]] && cat "$2/.h1.json"; exit 0 ;;
  interactive) printf '%s\n' h1cmd --session "$AGM_AGENT_DIR/session" ;;
  attach) printf '%s\n' h1cmd --resume x ;;
  turn) cat >> "$AGM_AGENT_DIR/turns"; echo '---' >> "$AGM_AGENT_DIR/turns"
        printf '{"time":"2026-12-23T00:00:00Z","usd":0.25}\n' >> "$AGM_AGENT_DIR/spend.jsonl"; echo answered ;;
  *) exit 69 ;;
esac
STUB
  chmod +x "$HOME/.local/lib/agm.d/h1/adapter"
}

# A session host package (sh1) and its adapter: sessions are files in $FX/sessions/<name with / as %>
host() {
  cat > "$FX/ppm-list-meta-session_host.json" <<JSON
[{"package":"mine/sh1","status":"installed","version":"1.0.0","value":"{\"name\":\"sh1\",\"title\":\"Session host one\"}"}]
JSON
  mkdir -p "$HOME/.local/lib/agm.d/sh1" "$FX/sessions"
  cat > "$HOME/.local/lib/agm.d/sh1/session-host" <<STUB
#!/usr/bin/env bash
s="$FX/sessions/\${2//\//%}"
case "\$1" in
  start) shift 2; while [[ "\$1" != -- ]]; do shift; done; shift; printf '%s\n' "\$*" > "\$s" ;;
  status) [[ -f "\$s" ]] || { echo exited; exit 1; }; if [[ -f "\$s.blocked" ]]; then echo blocked; cat "\$s.blocked"; else echo idle; fi ;;
  deliver) if [[ -f "\$s.busy" ]]; then rm -f "\$s.busy"; exit 75; fi; cat >> "\$s.input" ;;
  stop) rm -f "\$s" ;;
  logs) echo "logs of \$2 \${3:-}" ;;
  attach) echo "attached \$2" ;;
  list) ls "$FX/sessions" | tr % / ;;
  *) exit 69 ;;
esac
STUB
  chmod +x "$HOME/.local/lib/agm.d/sh1/session-host"
}

# An installed space <path> (id <sid>) at ~/spaces/<path> whose space.yml is <text> (\n-escaped)
space() {
  mkdir -p "$HOME/spaces/$1"
  printf '%b' "id: $2\n$3" > "$HOME/spaces/$1/space.yml"
  local f="$FX/wsm-ls.json" cur='[]'
  [[ ! -f "$f" ]] || cur=$(cat "$f")
  P="$1" I="$2" D="$HOME/spaces/$1" yq -p json -o json -I0 '. + [{"space": strenv(P), "status": "ok", "dir": strenv(D), "id": strenv(I), "file": (strenv(D) + "/space.yml")}]' <<< "$cur" > "$f"
}

# --- the definitions ------------------------------------------------------------------------------

@test "help: bare, -h and --help within their sizes and 80 columns; the topics" {
  agm
  [ "$status" -eq 0 ]
  [[ "$output" == *"the agent manager"* ]]
  (( ${#lines[@]} <= 15 ))
  agm --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  local l; for l in "${lines[@]}"; do (( ${#l} <= 80 )); done
  agm help agents
  [[ "$output" == *"agents/<name>/agent.yml"* && "$output" == *"session: interactive"* ]]
  agm help harnesses
  [[ "$output" == *"meta:"* && "$output" == *"adapter turn <agent.json>"* ]]
  agm help hosts
  [[ "$output" == *"deliver <id>"* && "$output" == *"attach <id>"* && "$output" == *"unknown"* ]]
}

@test "ls: the sources' agents, ok or invalid (the schema; an instructions file missing); --json the spec" {
  coordinator
  def broken 'description: Broken\nharness: h1\nrun: sometimes\ncolour: red\n'
  def lost 'description: No instructions\nharness: h1\ninstructions: gone.md\n'
  rm "$HOME/mine/agents/lost/gone.md" 2>/dev/null || true
  agm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1-4 <<< "$output")" = $'mine/broken\tinvalid\th1\tsometimes\nmine/coordinator\tok\th1\talways\nmine/lost\tinvalid\th1\tevent' ]
  ANFS_TABLE= agm --json ls
  [ "$(jq_ "$output" '[.[] | select(.name == "coordinator") | (.spec.model, .budget_usd, .role)][]')" = '"big"
5
"coordinator"' ]
  [[ "$(jr "$output" '.[] | select(.name == "broken") | .error')" == *"has no key colour"* ]]
  [[ "$(jr "$output" '.[] | select(.name == "lost") | .error')" == *"no file gone.md beside agent.yml"* ]]
}

@test "anfs catalog list agents lists them like blueprints and targets" {
  coordinator
  run --separate-stderr "$REPO/distro/bin/anfs" catalog list agents </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "agents	mine/coordinator	ok	mine/anfs	The coordinator"* ]]
}

@test "show: the definition, what it gets, the spaces that run it, its findings; a bare name; none is 1" {
  coordinator
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n  maintainer: {harness: h1}\n'
  agm show coordinator
  [ "$status" -eq 0 ]
  [[ "$output" == "Name: mine/coordinator"$'\n'"Status: ok"* ]]
  [[ "$output" == *$'\nHarness: h1\n'* && "$output" == *$'\nBudget usd: 5 (in any 24 h)\n'* ]]
  [[ "$output" == *$'Skills:\n  - mine/dsm'* && "$output" == *$'Spaces:\n  - acme/coordinator'* ]]
  [[ "$output" == *"Instructions: ~/.local/share/anfs/sources/mine/anfs/agents/coordinator/instructions.md"* ]]
  ANFS_TABLE= agm --json show mine/coordinator
  [ "$(jq_ "$output" '[.wake, .spaces]')" = '[["report.created","run.*"],["acme/coordinator"]]' ]
  def broken 'description: Broken\nharness: h1\nrun: sometimes\n'
  agm show broken
  [[ "$output" == *$'Findings:\n  - agent.run: '* ]]
  agm show nothing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no agent nothing in the sources"* ]]
}

@test "ls follows the directory (ANFS_SCOPE=directory): another organisation's agents left out" {
  coordinator
  mkdir -p "$HOME/theirs/agents/writer" "$HOME/.local/share/anfs/sources/theirs"
  printf 'description: Writes\nharness: h1\n' > "$HOME/theirs/agents/writer/agent.yml"
  printf 'organizations:\n  mine: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n  theirs: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" "$HOME/theirs" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$HOME/theirs" "$HOME/.local/share/anfs/sources/theirs/anfs"
  agm ls
  [ "${#lines[@]}" -eq 2 ]
  cd "$HOME/theirs/agents"
  ANFS_SCOPE=directory agm ls
  [ "$(cut -f1 <<< "$output")" = theirs/writer ]
  [[ "$stderr" == *"theirs (from the current directory); --all for every organisation"* ]]
  ANFS_SCOPE=directory agm ls --all
  [ "${#lines[@]}" -eq 2 ]
}

# --- the harnesses and session hosts --------------------------------------------------------------

@test "harness ls: ok (adapter and command), no-adapter, missing; --all the available; show" {
  harnesses
  agm harness ls
  [ "$status" -eq 0 ]
  [ "$output" = $'h1\tok\tmine/h1\t1.0.0\nh2\tmissing\tmine/h2\t2.0.0' ]
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  agm harness ls --all
  [ "$output" = $'h1\tok\tmine/h1\t1.0.0\nh2\tno-adapter\tmine/h2\t2.0.0\nh3\tavailable\tmine/h3\t0.1.0' ]
  coordinator
  agm harness show h1
  [ "$status" -eq 0 ]
  [[ "$output" == *"Title: Harness One"* && "$output" == *"Adapter: ~/.local/lib/agm.d/h1/adapter"* ]]
  [[ "$output" == *$'Agents:\n  - mine/coordinator'* ]]
  ANFS_TABLE= agm --json harness show h1
  [ "$(jq_ "$output" '[.skills.user, .instructions.user, .mcp.project]')" = '["~/.h1/skills","~/.h1/AGENTS.md",".h1.json"]' ]
  agm harness show nope
  [ "$status" -eq 1 ]
}

@test "host ls: the session hosts; the highest priority is used, AGM_SESSION_HOST over it, a tie needs it" {
  host
  agm host ls
  [ "$output" = $'sh1\tok\tmine/sh1\ttrue' ]
  mkdir -p "$HOME/.local/lib/agm.d/sh2"; cp "$HOME/.local/lib/agm.d/sh1/session-host" "$HOME/.local/lib/agm.d/sh2/"
  cat > "$FX/ppm-list-meta-session_host.json" <<'JSON'
[{"package":"mine/sh1","status":"installed","value":"{\"name\":\"sh1\",\"priority\":10}"},
 {"package":"mine/sh2","status":"installed","value":"{\"name\":\"sh2\",\"priority\":50}"},
 {"package":"mine/sh3","status":"available","value":"{\"name\":\"sh3\",\"priority\":90}"}]
JSON
  agm host ls
  [ "$output" = $'sh1\tok\tmine/sh1\tfalse\nsh2\tok\tmine/sh2\ttrue' ]
  AGM_SESSION_HOST=sh1 ANFS_TABLE= agm --json host ls
  [ "$(jq_ "$output" '[.[] | [.host, .current, .priority]]')" = '[["sh1",true,10],["sh2",false,50]]' ]
  sed -i.bak 's/:50/:10/' "$FX/ppm-list-meta-session_host.json"
  agm host ls
  [ "$output" = $'sh1\tok\tmine/sh1\tfalse\nsh2\tok\tmine/sh2\tfalse' ]
}

# --- sync and check -------------------------------------------------------------------------------

@test "check: instructions missing, replaced or imported; hooks; skills (psm, wsm); a space's MCP servers; exit 1" {
  harnesses
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  printf '[{"skill":"mine/a","status":"ok"},{"skill":"mine/b","status":"partial"}]\n' > "$FX/psm-ls.json"
  printf '[{"skill":"acme/x","status":"ok","space":"acme"}]\n' > "$FX/wsm-skill-ls.json"
  mkdir -p "$HOME/spaces/acme"
  printf '[{"server":"acme/grafana","space":"acme","kind":"stdio","name":"grafana","dir":"%s","entry":{"name":"grafana","command":["g"]}}]\n' "$HOME/spaces/acme" > "$FX/wsm-mcp-list.json"
  ANFS_RPC=1 agm check
  [ "$status" -eq 0 ]
  agm check
  [ "$status" -eq 1 ]
  [[ "$output" == *$'h1\tinstructions\tuser\tmissing\t~/.h1/AGENTS.md → ~/.config/agents/AGENTS.md'* ]]
  [[ "$output" == *$'h2\tinstructions\tuser\treplaced\t~/.h2/RULES.md is a file of its own: left as it is'* ]]
  [[ "$output" == *$'h1\thooks\tuser\tmissing\tnot in ~/.h1/settings'* ]]
  [[ "$output" == *$'h2\thooks\tuser\tskipped\tno adapter'* ]]
  [[ "$output" == *$'*\tskills\tuser\tpartial\t1 ok, 1 partial (psm ls)'* ]]
  [[ "$output" == *$'*\tskills\tacme\tok\t1 ok (wsm skill ls acme)'* ]]
  [[ "$output" == *$'h1\tmcp\tacme\tmissing\tnot there: grafana (wsm mcp sync)'* ]]
  # an import counts as given
  echo "@~/.config/agents/AGENTS.md" > "$HOME/.h2/RULES.md"
  agm check
  [[ "$output" == *$'h2\tinstructions\tuser\tok\t~/.h2/RULES.md imports it'* ]]
}

@test "sync: links the instructions, writes the hooks, runs psm sync, wsm skill install, wsm mcp sync; -n is check's rows" {
  harnesses
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  agm sync -n
  [ "$status" -eq 0 ]
  [[ "$output" == *$'h1\tinstructions\tuser\tmissing'* ]]
  [ ! -e "$HOME/.h1/AGENTS.md" ]
  agm sync
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.h1/AGENTS.md")" = "$HOME/.config/agents/AGENTS.md" ]
  [ "$(cat "$HOME/.h2/RULES.md")" = "my own rules" ]
  [ -f "$HOME/.h1/hooks" ]
  grep -qx "psm sync" "$FX/calls"
  grep -qx "wsm skill install" "$FX/calls"
  grep -qx "wsm mcp sync" "$FX/calls"
  [[ "$output" == *"Synced every harness"* ]]
  agm check --status=^ok,skipped
  [[ "$output" != *$'h1\tinstructions'* ]]
  # a link to nothing (an old package's) is replaced
  rm "$HOME/.h1/AGENTS.md"; ln -s "$HOME/gone" "$HOME/.h1/AGENTS.md"
  agm check
  [[ "$output" == *$'h1\tinstructions\tuser\tmissing\ta link to nothing'* ]]
  agm sync
  [ "$(readlink "$HOME/.h1/AGENTS.md")" = "$HOME/.config/agents/AGENTS.md" ]
}

# --- a space's long-running agents ----------------------------------------------------------------

@test "up, down: the wishes anfsd reads (up, down markers) and SIGHUP to anfsd; status before anfsd saw them" {
  coordinator
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n  maintainer: {harness: h1}\n'
  sleep 300 & SLEEPER=$!
  mkdir -p "$STATE"; echo "$SLEEPER" > "$STATE/anfsd.pid"
  agm up acme
  [ "$status" -eq 0 ]
  [ -f "$STATE/agents/abcde23456/coordinator/up" ]
  [[ "$output" == *"acme/coordinator"*up* ]]
  [[ "$stderr$output" == *"anfsd (pid $SLEEPER) acts on it now"* ]]
  [ ! -e "$STATE/agents/abcde23456/maintainer" ]
  agm status acme
  [ "$output" = $'acme/coordinator\tnot started\th1\t- of 5.00\t-' ]
  agm down acme
  [ "$status" -eq 77 ]
  agm down acme -y
  [ "$status" -eq 0 ]
  [ -f "$STATE/agents/abcde23456/coordinator/down" ] && [ ! -f "$STATE/agents/abcde23456/coordinator/up" ]
  agm status
  [[ "$output" == $'acme/coordinator\tnot started (down asked)'* ]]
  # a space with none; an agent it does not have; refused inside a run
  space bare zzzzz23456 ''
  agm up bare
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"bare declares no long-running agent"* ]]
  agm up acme --agent nope
  [ "$status" -eq 1 ]
  ANFS_RUN=x agm up acme
  [ "$status" -eq 1 ]
}

@test "status: anfsd's record (running, its spend of its budget, since); paused is said; --json" {
  coordinator
  space acme abcde23456 'agents:\n  coordinator: {agent: coordinator, run: always, budget_usd: 2}\n  writer: {harness: h1, run: always, session: headless}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  printf '{"state":"running","pid":4242,"restarts":1,"spent_usd":0.731,"since":"2026-12-23T01:00:00Z","updated":"2026-12-23T01:05:00Z"}\n' > "$d/state.json"
  agm status acme
  [ "$output" = $'acme/coordinator\trunning\th1\t0.73 of 2.00\t2026-12-23T01:00:00Z\nacme/writer\tnot started\th1\t-\t-' ]
  ANFS_TABLE= agm --json status
  [ "$(jq_ "$output" '[.[0].pid, .[0].restarts, .[0].spent_usd, .[0].budget_usd, .[0].session, .[1].session]')" = '["4242","1","0.731","2","interactive","headless"]' ]
  echo "since 2026-12-16T00:00:00Z by shell:p: paused by hand" > "$STATE/paused"
  agm status acme
  [[ "$stderr" == *"dispatch is paused: since 2026-12-16"* ]]
  agm up acme
  [[ "$stderr" == *"dispatch is paused"* ]]
}

# --- agm __exec: what anfsd runs -------------------------------------------------------------------

@test "__exec, interactive: agent.json, the lease, a session on the host, each batch delivered; gone ends it" {
  coordinator; harnesses; host
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always, model: small}\nmcp:\n  - {name: grafana, command: [g]}\n  - {name: other, url: "http://x"}\n'
  printf '[{"server":"acme/grafana","space":"acme","kind":"stdio","name":"grafana","dir":"x","entry":{"name":"grafana","command":["g"]}},{"server":"acme/other","space":"acme","kind":"http","name":"other","dir":"x","entry":{"name":"other","url":"http://x"}}]\n' > "$FX/wsm-mcp-list-acme.json"
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  printf 'event one\n' > "$FX/batch-1"
  echo 3 > "$FX/batch-2.rc"            # --max passed: nothing yet, the session still there
  printf 'event two\n' > "$FX/batch-3"
  # the fourth wait: the session is gone (the stub's 4th wait removes it, then has nothing)
  printf '#!/bin/sh\nrm -f "%s/sessions/acme%%coordinator"; exit 3\n' "$FX" > "$FX/rm-session"; chmod +x "$FX/rm-session"
  echo 3 > "$FX/batch-4.rc"
  # make the 4th wait remove the session first
  sed -i.bak 's|"wait "\*) n=|"wait "*) [[ "$(cat "'"$FX"'/waits" 2>/dev/null)" == 3 ]] \&\& "'"$FX"'/rm-session" \&\& { echo 4 > "'"$FX"'/waits"; exit 3; }; n=|' "$T/bin/wsm"
  AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/coordinator: its session on sh1 is gone"* ]]
  # agent.json: the definition, the entry's model over it, the instructions absolute, the servers it names
  [ "$(yq -p json -o json -I0 '[.space, .space_id, .role, .definition, .harness, .model, .session, .budget_usd, .instructions, .mcp_servers]' "$d/agent.json")" = \
    "[\"acme\",\"abcde23456\",\"coordinator\",\"mine/coordinator\",\"h1\",\"small\",\"interactive\",5,\"$HOME/.local/share/anfs/sources/mine/anfs/agents/coordinator/instructions.md\",[{\"name\":\"grafana\",\"command\":[\"g\"]}]]" ]
  grep -q "^wsm lease claim --kind h1 --pid [0-9]* --session agm:abcde23456:coordinator coordinator$" "$FX/calls"
  grep -q "^wsm wait --claim claim-1 --max 30s --type=report.created --type=run.\* coordinator$" "$FX/calls"
  grep -q "^wsm lease release --claim claim-1 coordinator$" "$FX/calls"
  # the session: started with the adapter's interactive command, given the start, then the two batches
  [ "$(cat "$FX/sessions/acme%coordinator.input")" = "You are acme/coordinator, started by anfsd. Say in one line that you are up; then wait for events.
event one
event two" ]
  [ "$(grep -c '^AGM_AGENT_DIR=' "$d/session.env")" = 1 ] && grep -q '^PATH=' "$d/session.env" && grep -q '^ANFS_AS=acme/coordinator$' "$d/session.env"
}

@test "__exec, interactive: a session that is there is taken over (an anfsd restart), not started again" {
  coordinator; harnesses; host
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  echo "h1cmd --old" > "$FX/sessions/acme%coordinator"
  printf 'event one\n' > "$FX/batch-1"
  touch "$FX/sessions/acme%coordinator.busy"   # busy: not taken the first time, delivered the next
  AGM_RETRY=0 AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"wsm wait ended (1)"* ]]
  [ "$(cat "$FX/sessions/acme%coordinator")" = "h1cmd --old" ]
  [ "$(cat "$FX/sessions/acme%coordinator.input")" = "event one" ]
}

@test "__exec: the session's status kept in session.json (blocked, and why) for anfsd; status says waiting on the person" {
  coordinator; harnesses; host
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  echo "h1cmd" > "$FX/sessions/acme%coordinator"
  echo permission > "$FX/sessions/acme%coordinator.blocked"
  printf 'event one\n' > "$FX/batch-1"
  touch "$FX/sessions/acme%coordinator.busy"
  AGM_RETRY=0 AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [ "$(yq -p json -o json -I0 '[.status, .reason, (.time | test("^[0-9-]+T[0-9:]+Z$"))]' "$d/session.json")" = '["blocked","permission",true]' ]
  # anfsd's record of it (state.json's session and waiting): agm status says so
  printf '{"state":"running","pid":4242,"restarts":0,"spent_usd":0,"session":"blocked","waiting":"permission","since":"2026-12-23T01:00:00Z"}\n' > "$d/state.json"
  agm status acme
  [ "$output" = $'acme/coordinator\trunning (waiting on the person: permission)\th1\t0.00 of 5.00\t2026-12-23T01:00:00Z' ] || { echo "$output"; false; }
  printf '{"state":"running","pid":4242,"session":"idle","since":"2026-12-23T01:00:00Z"}\n' > "$d/state.json"
  agm status acme
  [[ "$output" == $'acme/coordinator\trunning\t'* ]]
}

@test "__exec, headless: each batch one turn of the harness, its spend appended; no session host needed" {
  coordinator; harnesses
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always, session: headless}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  printf 'event one\n' > "$FX/batch-1"
  AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [ "$(grep -c '^---$' "$d/turns")" = 2 ]
  [[ "$(cat "$d/turns")" == "You are acme/coordinator"*$'\n---\nevent one\n---' ]]
  [ "$(wc -l < "$d/spend.jsonl" | tr -d ' ')" = 2 ]
}

@test "__exec: refused without AGM_AGENT_DIR, for an agent the space does not run, a harness with no adapter" {
  coordinator; harnesses; host
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n  other: {harness: h2, run: always}\n'
  agm __exec acme/coordinator
  [ "$status" -eq 64 ]
  local d="$STATE/agents/abcde23456/x"; mkdir -p "$d"
  AGM_AGENT_DIR="$d" agm __exec acme/nope
  [ "$status" -eq 1 ]
  AGM_AGENT_DIR="$d" agm __exec acme/other
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"harness h2 has no adapter"* ]]
}

@test "attach and run logs: an interactive agent's session through its host" {
  coordinator; harnesses; host
  space acme abcde23456 'agents:\n  coordinator: {agent: mine/coordinator, run: always}\n'
  agm attach acme/coordinator
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/coordinator is not running on sh1"* ]]
  echo x > "$FX/sessions/acme%coordinator"
  agm attach acme/coordinator
  [ "$status" -eq 0 ]
  [ "$output" = "attached acme/coordinator" ]
  agm run logs acme/coordinator
  [ "$output" = "logs of acme/coordinator " ]
  agm run logs acme/coordinator -f
  [ "$output" = "logs of acme/coordinator --follow" ]
}
