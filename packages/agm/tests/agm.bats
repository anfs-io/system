#!/usr/bin/env bats
# agm: the definitions (agents/<name>/agent.yml in a test source), the harnesses and session hosts
# (packages a stub ppm says are one), sync and check, a space's long-running agents (up, down,
# status: through anfsd's library, on the files it keeps) and agm __exec (what anfsd runs: the
# lease, the session on a stub session host, each batch delivered; headless, each batch a turn), run as a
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
  # nothing of the caller's: its settings, its directories, its colour, a harness's
  unset $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!AGM_@}" "${!ANFSD_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_SCOPE
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$REPO/distro/lib/anfs" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 ANFS_TABLE=tsv FX="$T/fx"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/agm" "$HOME/.config/anfs" "$FX" "$T/bin" \
    "$HOME/.local/share/anfs/sources/mine" "$HOME/mine/agents"
  ln -s "$PKG/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$PKG/home/.local/lib/agm" "$HOME/.local/lib/agm"
  # anfsd's library (anfs/anfsd's ~/.local/lib/anfsd): agm's way to its state (anfs-72pd1)
  ln -s "$REPO/packages/anfsd/home/.local/lib/anfsd" "$HOME/.local/lib/anfsd"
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
# wsm ls --json: each space's sections read from its space.yml at the call, as wsm gives them
# (a spec given, its rows are the same file's: the tests' spaces are one organisation's)
if [[ "$t \$k" == "wsm ls" || "$t \$k" == "wsm ls-"* ]]; then "$BATS_TEST_DIRNAME/ls-sections" "$FX/wsm-ls.json"
elif [[ -f "\$f" ]]; then cat "\$f"; elif [[ "\$*" == *--json* ]]; then echo '[]'; fi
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

# A role's definition <name> in ~/mine/agents with <agent.yml text> (\n-escaped), and instructions.md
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

# A session host package (sh1) and its adapter: a session is $FX/sessions/<name> (its command;
# <name>.labels its labels, a K=V a line; .created its start order)
host() {
  cat > "$FX/ppm-list-meta-session_host.json" <<JSON
[{"package":"mine/sh1","status":"installed","version":"1.0.0","value":"{\"name\":\"sh1\",\"title\":\"Session host one\"}"}]
JSON
  mkdir -p "$HOME/.local/lib/agm.d/sh1" "$FX/sessions"
  cat > "$HOME/.local/lib/agm.d/sh1/session-host" <<STUB
#!/usr/bin/env bash
s="$FX/sessions/\${2:-none}"
case "\$1" in
  start) printf '%s\n' "\$*" >> "$FX/starts"; shift 2; : > "\$s.labels"
         while [[ "\$1" != -- ]]; do [[ "\$1" != --label ]] || printf '%s\n' "\$2" >> "\$s.labels"; shift; done; shift
         printf '%s\n' "\$*" > "\$s"; q=\$(( \$(cat "$FX/seq" 2>/dev/null || echo 0) + 1 )); echo "\$q" > "$FX/seq"; echo "\$q" > "\$s.created" ;;
  status) [[ -f "\$s" ]] || { echo exited; exit 1; }; if [[ -f "\$s.blocked" ]]; then echo blocked; cat "\$s.blocked"; else echo idle; fi ;;
  deliver) if [[ -f "\$s.busy" ]]; then rm -f "\$s.busy"; exit 75; fi; cat >> "\$s.input" ;;
  stop) rm -f "\$s" ;;
  logs) echo "logs of \$2 \${3:-} \${4:-}" ;;
  attach) echo "attached \$2" ;;
  wait) [[ -f "\$s" ]] || { echo exited; exit 1; }; echo idle ;;
  watch) printf '%s\n' "\$*" >> "$FX/watches"; cat "$FX/watch" 2>/dev/null; exit 1 ;;
  list) printf '%s\n' "\$*" >> "$FX/lists"; shift; want=(); while (( \$# )); do want+=("\$2"); shift 2; done
        for f in "$FX"/sessions/*.labels; do [[ -f "\$f" ]] || continue; n="\${f##*/}"; n="\${n%.labels}"; [[ -f "$FX/sessions/\$n" ]] || continue
          ok=1; for w in \${want[@]+"\${want[@]}"}; do grep -qxF -- "\$w" "\$f" || ok=0; done; (( ok )) || continue
          printf '%s\tidle\t%s' "\$n" "\$(cat "$FX/sessions/\$n.created" 2>/dev/null || echo 0)"; while IFS= read -r l; do printf '\t%s' "\$l"; done < "\$f"; echo; done ;;
  *) exit 69 ;;
esac
STUB
  chmod +x "$HOME/.local/lib/agm.d/sh1/session-host"
}

# A live session <name> on sh1 running <command>, with labels <K=V>...
sess() {
  local n="$1" c="$2"; shift 2
  printf '%s\n' "$c" > "$FX/sessions/$n"; printf '%s\n' "$@" > "$FX/sessions/$n.labels"
  local q=$(( $(cat "$FX/seq" 2>/dev/null || echo 0) + 1 )); echo "$q" > "$FX/seq"; echo "$q" > "$FX/sessions/$n.created"
}

# The session agm started (its name), the only one there
the_session() { local f; for f in "$FX"/sessions/*.labels; do f="${f##*/}"; echo "${f%.labels}"; done | head -n 1; }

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
  [[ "$output" == *"deliver <name>"* && "$output" == *"attach <name>"* && "$output" == *"unknown"* ]]
  [[ "$output" == *"anfs/marketing/2"* && "$output" == *"HC_SESSION=anfs"* ]]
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

@test "validate agent: agm ls's STATUS as rows, a row a finding; a directory's; a name the sources lack" {
  coordinator
  def broken 'description: Broken\nharness: h1\nrun: sometimes\ncolour: red\n'
  def lost 'description: No instructions\nharness: h1\ninstructions: gone.md\n'
  rm "$HOME/mine/agents/lost/gone.md" 2>/dev/null || true
  agm validate agent
  [ "$status" -eq 1 ]
  [[ "$output" == *$'mine/coordinator\tagent.yml\tok\t'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'mine/broken\tagent.yml\tfail\t'* ]]
  [[ "$output" == *$'mine/lost\tinstructions\tfail\tno file gone.md beside agent.yml'* ]]
  # the default kind; every row's status what agm ls says (fail: invalid)
  agm validate
  [[ "$output" == *$'mine/broken\tagent.yml\tfail\t'* ]]
  ANFS_TABLE= agm --json validate agent mine/broken
  [ "$(jq_ "$output" '[.[] | select(.status == "fail") | .field // "-"]')" = '["-","run"]' ] || { echo "$output"; false; }
  [[ "$(jr "$output" '.[0].file')" == */agents/broken/agent.yml ]]
  agm validate agent coordinator
  [ "$status" -eq 0 ]
  ANFS_RPC=1 agm validate agent broken
  [ "$status" -eq 0 ]
  # a directory: its agent.yml's rows alone
  agm validate agent "$HOME/mine/agents/coordinator"
  [ "$status" -eq 0 ]
  [[ "$output" == *"~/mine/agents/coordinator"$'\tagent.yml\tok'* ]] || { echo "$output"; false; }
  agm validate agent nobody
  [ "$status" -eq 1 ]
  [[ "$output" == *$'nobody\tagent.yml\tfail\tno agent nobody in the sources'* ]]
}

@test "anfs catalog list agents lists them like blueprints and targets" {
  coordinator
  run --separate-stderr "$REPO/distro/bin/anfs" catalog list agents </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "agents	mine/coordinator	ok	mine/anfs	The coordinator"* ]]
}

@test "show: the definition, what it gets, the spaces that run it, its findings; a bare name; none is 1" {
  coordinator
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n    maintainer: {harness: h1}\n'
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

@test "adapters in the package root (a machine set up with anfs's own root): hosts and harnesses are found there" {
  host; harnesses
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.local/lib"
  mv "$HOME/.local/lib/agm.d" "$ANFS_PACKAGE_ROOT/.local/lib/agm.d"
  ANFS_TABLE= agm --json host ls
  [ "$status" -eq 0 ]
  [ "$(jq_ "$output" '[.[] | [.host, .status, .adapter]]')" = "[[\"sh1\",\"ok\",\"$ANFS_PACKAGE_ROOT/.local/lib/agm.d/sh1/session-host\"]]" ]
  agm harness ls
  [[ "$output" == h1$'\t'ok$'\t'* ]] || { echo "$output"; false; }
  # the home's wins where both have one
  mkdir -p "$HOME/.local/lib/agm.d/sh1"; cp "$ANFS_PACKAGE_ROOT/.local/lib/agm.d/sh1/session-host" "$HOME/.local/lib/agm.d/sh1/"
  ANFS_TABLE= agm --json host ls
  [ "$(jq_ "$output" '.[0].adapter')" = "\"$HOME/.local/lib/agm.d/sh1/session-host\"" ]
}

# --- sync and validate installed ------------------------------------------------------------------

@test "validate installed: instructions missing, replaced or imported; hooks; skills (psm, wsm); a space's MCP servers; exit 1" {
  harnesses
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  printf '[{"skill":"mine/a","status":"ok"},{"skill":"mine/b","status":"partial"}]\n' > "$FX/psm-ls.json"
  printf '[{"skill":"acme/x","status":"ok","space":"acme"}]\n' > "$FX/wsm-skill-ls.json"
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g]}\n'
  ANFS_RPC=1 agm validate installed
  [ "$status" -eq 0 ]
  agm validate installed
  [ "$status" -eq 1 ]
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing: ~/.h1/AGENTS.md → ~/.config/agents/AGENTS.md'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'h2/user\tinstructions\twarn\treplaced: ~/.h2/RULES.md is a file of its own: left as it is'* ]]
  [[ "$output" == *$'h1/user\thooks\tfail\tmissing: not in ~/.h1/settings'* ]]
  [[ "$output" == *$'h2/user\thooks\tskip\tno adapter'* ]]
  [[ "$output" == *$'*/user\tskills\tfail\tpartial: 1 ok, 1 partial (psm ls)'* ]]
  [[ "$output" == *$'*/acme\tskills\tok\t1 ok (wsm skill ls acme)'* ]]
  [[ "$output" == *$'h1/acme\tmcp\tfail\tmissing: not there: grafana (wsm mcp sync)'* ]]
  # --json: the fix of each, agm sync or what the row names
  ANFS_TABLE= agm --json validate installed
  [ "$(jq_ "$output" '[.[] | select(.thing == "h1/user" or .thing == "h1/acme") | [.rule, .fix]]')" = '[["instructions","agm sync"],["hooks","agm sync"],["mcp","wsm mcp sync"]]' ] || { echo "$output"; false; }
  # a harness's rows and the every-harness ones; a name with none, a fail
  agm validate installed h2
  [[ "$output" != *$'h1/'* && "$output" == *$'h2/user\tinstructions'* && "$output" == *$'*/user\tskills'* ]] || { echo "$output"; false; }
  agm validate installed nope
  [ "$status" -eq 1 ]
  [[ "$output" == *$'nope\tharness\tfail\tno harness or session host nope here'* ]]
  # an import counts as given; a replaced file alone is a warning: exit 0, 1 under --strict
  echo "@~/.config/agents/AGENTS.md" > "$HOME/.h2/RULES.md"
  agm validate installed
  [[ "$output" == *$'h2/user\tinstructions\tok\t~/.h2/RULES.md imports it'* ]]
  echo "my own rules" > "$HOME/.h2/RULES.md"
  agm validate installed h2
  [ "$status" -eq 1 ]   # psm's partial skills
  printf '[{"skill":"mine/a","status":"ok"}]\n' > "$FX/psm-ls.json"
  agm validate installed h2
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  agm validate installed h2 --strict
  [ "$status" -eq 1 ]
}

@test "validate installed: the session host agm uses, its adapter's check (e.g. linger); none, or no check, says so" {
  harnesses
  agm validate installed
  [[ "$output" != *$'\thost\t'* ]]
  host
  agm validate installed
  [[ "$output" == *$'sh1/user\thost\tskip\tits adapter has no check'* ]] || { echo "$output"; false; }
  perl -i -pe 's/^  \*\) exit 69 ;;$/  check) [[ -f "\$FX\/kept" ]] && echo "outlives your logins" || { echo "linger off"; exit 1; } ;;\n  *) exit 69 ;;/' "$HOME/.local/lib/agm.d/sh1/session-host"
  grep -q '^  check)' "$HOME/.local/lib/agm.d/sh1/session-host"
  agm validate installed
  [ "$status" -eq 1 ]
  [[ "$output" == *$'sh1/user\thost\tfail\tmissing: linger off'* ]] || { echo "$output"; false; }
  touch "$FX/kept"
  agm validate installed
  [[ "$output" == *$'sh1/user\thost\tok\toutlives your logins'* ]]
}

# --- the MCP servers and agm's block of a new space.yml ----------------------------------------------

@test "mcp list: each installed space's valid agm.mcp entries, the invalid warned and left out; --json rows; SPEC and --all go to wsm ls" {
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g, --stdio]}\n    - {name: api, url: "https://x.example/mcp", headers: [tok]}\n    - {command: [nameless]}\n    - {name: both, command: [b], url: "http://b"}\n    - {name: badurl, url: "ftp://x"}\n    - {name: Upper, command: [u]}\n'
  space acme/web abcde23457 'agm:\n  agents:\n    coordinator: {harness: none}\n'
  # a space not installed here (no dir): none of its servers
  yq -i -p json -o json -I0 '. + [{"space": "away", "status": "not installed", "id": "abcde23458", "sections": {"agm": {"mcp": [{"name": "far", "command": ["f"]}]}}}]' "$FX/wsm-ls.json"
  agm mcp list
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/grafana\tacme\tstdio\nacme/api\tacme\thttp' ]
  [[ "$stderr" == *"acme: agm.mcp: left out (a name, and command: [...] or url: with optional headers: [...]): (no name), both, badurl, Upper"* ]]
  ANFS_TABLE= agm mcp ls acme --json
  [ "$status" -eq 0 ]
  [ "$(jq_ "$output" '[.[] | [.server, .space, .kind, .name, .dir]]')" = "[[\"acme/grafana\",\"acme\",\"stdio\",\"grafana\",\"$HOME/spaces/acme\"],[\"acme/api\",\"acme\",\"http\",\"api\",\"$HOME/spaces/acme\"]]" ]
  [ "$(jq_ "$output" '[.[].entry]')" = '[{"name":"grafana","command":["g","--stdio"]},{"name":"api","url":"https://x.example/mcp","headers":["tok"]}]' ]
  grep -qx "wsm ls acme --json" "$FX/calls"
  agm mcp list --all
  [ "$status" -eq 0 ]
  grep -qx "wsm ls --all --json" "$FX/calls"
  # wsm's refusal is agm's
  printf '#!/bin/sh\necho "wsm: no space nope" >&2; exit 2\n' > "$T/bin/wsm"
  agm mcp list nope
  [ "$status" -eq 2 ] && [[ "$stderr" == *"wsm: no space nope"* ]]
}

@test "section (no key): agm's block, agents and MCP servers asked; the default's hooks and roles by harness kept; null when empty" {
  coordinator
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g]}\n'
  local d='{"agents":{"coordinator":{"harness":"h1"},"lead":{"agent":"mine/coordinator","budget_usd":3}},"hooks":{"start":{"read":["X.md"]}},"mcp":[{"name":"dflt","command":["d"]}]}'
  agm section --questions --defaults "$d"
  [ "$status" -eq 0 ]
  [ "$(jr "$output" '[.key, .tool] | join(" ")')" = "agm agm" ]
  [ "$(jq_ "$output" '[.questions[] | [.id, .type, .default]]')" = '[["agents","multi",["mine/coordinator"]],["servers","multi",["dflt"]]]' ]
  [ "$(jq_ "$output" '.questions[0].choices')" = '[{"value":"mine/coordinator","label":"The coordinator"}]' ]
  [ "$(jq_ "$output" '.questions[1].choices')" = '[{"value":"dflt","label":"from the default"},{"value":"grafana","label":"from acme"}]' ]
  [ "$(jq_ "$output" '.default')" = '{"agents":{"lead":{"agent":"mine/coordinator","budget_usd":3},"coordinator":{"harness":"h1"}},"hooks":{"start":{"read":["X.md"]}},"mcp":[{"name":"dflt","command":["d"]}]}' ]
  # the answers: a definition by its role, a server of an installed space's
  agm section --answers '{"agents":["mine/coordinator"],"servers":["grafana"]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"agm","value":{"agents":{"coordinator":{"agent":"mine/coordinator"}},"mcp":[{"name":"grafana","command":["g"]}]}}' ]
  agm section --defaults "$d" --answers '{"agents":[],"servers":[]}'
  [ "$(jq_ "$output" '.value')" = '{"agents":{"coordinator":{"harness":"h1"}},"hooks":{"start":{"read":["X.md"]}}}' ]
  # nothing picked, no default: no block
  agm section --answers '{"agents":[],"servers":[]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"agm","value":null}' ]
  agm section --answers '{"mcp":[]}'
  [ "$status" -eq 64 ] && [[ "$stderr" == *"agm section has no question 'mcp'"* ]]
}

@test "sync: links the instructions, writes the hooks, runs psm sync, wsm skill install, wsm mcp sync; -n is validate installed's rows" {
  harnesses
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  agm sync -n
  [ "$status" -eq 0 ]
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing'* ]] || { echo "$output"; false; }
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
  agm validate installed --status=warn,fail
  [[ "$output" != *$'h1/user\tinstructions'* ]]
  # a link to nothing (an old package's) is replaced
  rm "$HOME/.h1/AGENTS.md"; ln -s "$HOME/gone" "$HOME/.h1/AGENTS.md"
  agm validate installed
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing: a link to nothing'* ]]
  agm sync
  [ "$(readlink "$HOME/.h1/AGENTS.md")" = "$HOME/.config/agents/AGENTS.md" ]
}

# --- a space's long-running agents ----------------------------------------------------------------

@test "up, down: the wishes anfsd reads (up, down markers) and SIGHUP to anfsd; status before anfsd saw them" {
  coordinator
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n    maintainer: {harness: h1}\n'
  sleep 300 & SLEEPER=$!
  mkdir -p "$STATE"; echo "$SLEEPER" > "$STATE/anfsd.pid"
  agm up acme
  [ "$status" -eq 0 ]
  [ -f "$STATE/agents/abcde23456/coordinator/up" ]
  [[ "$output" == *"acme/coordinator"*up* ]]
  [[ "$stderr$output" == *"anfsd (pid $SLEEPER) acts on it now"* ]]
  [ ! -e "$STATE/agents/abcde23456/maintainer" ]
  agm status acme
  [ "$output" = $'acme/coordinator\tnot started\th1\t- of 5.00\t-\t-' ]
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

# Every path under HOME, sorted: what a -n must leave as it was
tree() { (cd "$HOME" && find . | LC_ALL=C sort); }

@test "up -n, down -n: each agent, its state and the wish; nothing written, anfsd not signalled; down without -y: the plan before the question" {
  coordinator
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n    maintainer: {harness: h1}\n'
  sleep 300 & SLEEPER=$!
  mkdir -p "$STATE"; echo "$SLEEPER" > "$STATE/anfsd.pid"
  local before; before=$(tree)
  agm up -n acme
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$output" == "Plan for agm up acme; nothing is changed (-n):"* ]] || { echo "$output"; false; }
  [[ "$output" == *"up       acme/coordinator: mine/coordinator on h1 (now: not started)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"write    ~/.local/state/anfsd/agents/abcde23456/coordinator/up"* ]]
  [[ "$output" == *"signal   anfsd (pid $SLEEPER): SIGHUP"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [[ "$output" != *maintainer* ]]
  [ "$(tree)" = "$before" ]
  kill -0 "$SLEEPER"   # no SIGHUP: a sleep would have ended
  agm down --dry-run acme
  [ "$status" -eq 0 ]
  [[ "$output" == "Plan for agm down acme; nothing is changed (-n):"*"down     acme/coordinator"*"write    ~/.local/state/anfsd/agents/abcde23456/coordinator/down"* ]]
  [ "$(tree)" = "$before" ]
  kill -0 "$SLEEPER"
  # no -y, no terminal: the plan, then the question (77), nothing written
  agm down acme
  [ "$status" -eq 77 ]
  [[ "$output" == "agm down acme will:"*"down     acme/coordinator"* ]]
  [ "$(tree)" = "$before" ]
  # once up asked and anfsd gone: the state names the wish; anfsd acts at its start
  agm up acme
  # the run signalled it (SIGHUP ends a sleep): anfsd is gone
  wait "$SLEEPER" 2>/dev/null || true; SLEEPER=""
  before=$(tree)
  agm down -n acme
  [[ "$output" == *"(now: not started, up asked)"*"anfsd    not running: it acts on the wishes at its start"* ]]
  [ "$(tree)" = "$before" ]
}

@test "status: anfsd's record (running, its spend of its budget, since); paused is said; --json" {
  coordinator
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: coordinator, run: always, budget_usd: 2}\n    writer: {harness: h1, run: always, session: headless}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  printf '{"state":"running","pid":4242,"restarts":1,"spent_usd":0.731,"since":"2026-12-23T01:00:00Z","updated":"2026-12-23T01:05:00Z"}\n' > "$d/state.json"
  agm status acme
  [ "$output" = $'acme/coordinator\trunning\th1\t0.73 of 2.00\t2026-12-23T01:00:00Z\t-\nacme/writer\tnot started\th1\t-\t-\t-' ]
  ANFS_TABLE= agm --json status
  [ "$(jq_ "$output" '[.[0].pid, .[0].restarts, .[0].spent_usd, .[0].budget_usd, .[0].session, .[1].session]')" = '["4242","1","0.731","2","interactive","headless"]' ]
  echo "since 2026-12-16T00:00:00Z by shell:p: paused by hand" > "$STATE/paused"
  agm status acme
  [[ "$stderr" == *"dispatch is paused: since 2026-12-16"* ]]
  agm up acme
  [[ "$stderr" == *"dispatch is paused"* ]]
  # an anfs/anfsd older than its library (its anfs bus, no lib/anfsd): each agent unknown, said;
  # status --json still lists them (anfsd reads it); up asks nothing (69)
  rm "$HOME/.local/lib/anfsd"
  printf '#!/bin/sh\n' > "$HOME/.local/bin/anfs-bus"; chmod +x "$HOME/.local/bin/anfs-bus"
  agm status acme
  [ "$status" -eq 0 ] && [ "$output" = $'acme/coordinator\tunknown\th1\t- of 2.00\t-\t-\nacme/writer\tunknown\th1\t-\t-\t-' ] || { echo "$output"; false; }
  [[ "$stderr" == *"anfs/anfsd is older than agm"*"ppm install anfs/anfsd"* ]]
  ANFS_TABLE= agm --json status
  [ "$status" -eq 0 ] && [ "$(jq_ "$output" '[.[].role]')" = '["coordinator","writer"]' ]
  agm up acme
  [ "$status" -eq 69 ] && [[ "$stderr" == *"ppm install anfs/anfsd"* ]]
}

# --- agm __exec: what anfsd runs -------------------------------------------------------------------

@test "__exec, interactive: agent.json, the lease, a session on the host, each batch delivered; gone ends it" {
  coordinator; harnesses; host
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always, model: small}\n  mcp:\n    - {name: grafana, command: [g]}\n    - {name: other, url: "http://x"}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  printf 'event one\n' > "$FX/batch-1"
  echo 3 > "$FX/batch-2.rc"            # --max passed: nothing yet, the session still there
  printf 'event two\n' > "$FX/batch-3"
  # the fourth wait: the session is gone (the stub's 4th wait removes it, then has nothing)
  printf '#!/bin/sh\nfor f in "%s"/sessions/abcde23456-????; do rm -f "$f"; done; exit 3\n' "$FX" > "$FX/rm-session"; chmod +x "$FX/rm-session"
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
  # the session: named by the space's id and a random suffix, labelled, started with the adapter's
  # interactive command, given the start, then the two batches
  n=$(the_session)
  [[ "$n" =~ ^abcde23456-[a-z0-9]{4}$ ]]
  [ "$(cat "$FX/sessions/$n.labels")" = $'org=acme\nharness=h1\nagent=mine/coordinator\nrole=coordinator\nmodel=small' ]
  # found through the host's filter, by its labels
  grep -q '^list --label org=acme --label role=coordinator$' "$FX/lists"
  [ "$(cat "$FX/sessions/$n.input")" = "You are acme/coordinator, started by anfsd. Say in one line that you are up; then wait for events.
event one
event two" ]
  [ "$(grep -c '^AGM_AGENT_DIR=' "$d/session.env")" = 1 ] && grep -q '^PATH=' "$d/session.env" && grep -q '^ANFS_AS=acme/coordinator$' "$d/session.env"
}

@test "__exec, interactive: a session that is there is taken over (an anfsd restart), not started again" {
  coordinator; harnesses; host
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  # found by its labels (another space's coordinator, and an ad-hoc one here, are not it)
  sess abcde23456-old1 "h1cmd --old" org=acme harness=h1 role=coordinator
  sess zzzzz23456-oth1 "other" org=acme space=sub role=coordinator
  sess abcde23456-adh1 "adhoc" org=acme harness=h1
  printf 'event one\n' > "$FX/batch-1"
  touch "$FX/sessions/abcde23456-old1.busy"   # busy: not taken the first time, delivered the next
  AGM_RETRY=0 AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"wsm wait ended (1)"* ]]
  [ ! -f "$FX/starts" ]
  [ "$(cat "$FX/sessions/abcde23456-old1")" = "h1cmd --old" ]
  [ "$(cat "$FX/sessions/abcde23456-old1.input")" = "event one" ]
  [ ! -f "$FX/sessions/abcde23456-adh1.input" ]
}

@test "__exec: the session's status kept in session.json (blocked, and why) for anfsd; status says waiting on the person" {
  coordinator; harnesses; host
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n'
  local d="$STATE/agents/abcde23456/coordinator"
  mkdir -p "$d"
  sess abcde23456-k3f9 h1cmd org=acme harness=h1 role=coordinator
  echo permission > "$FX/sessions/abcde23456-k3f9.blocked"
  printf 'event one\n' > "$FX/batch-1"
  touch "$FX/sessions/abcde23456-k3f9.busy"
  AGM_RETRY=0 AGM_AGENT_DIR="$d" agm __exec acme/coordinator
  [ "$status" -eq 1 ]
  [ "$(yq -p json -o json -I0 '[.status, .reason, (.time | test("^[0-9-]+T[0-9:]+Z$"))]' "$d/session.json")" = '["blocked","permission",true]' ]
  # anfsd's record of it (state.json's session and waiting): agm status says so
  printf '{"state":"running","pid":4242,"restarts":0,"spent_usd":0,"session":"blocked","waiting":"permission","since":"2026-12-23T01:00:00Z"}\n' > "$d/state.json"
  agm status acme
  [ "$output" = $'acme/coordinator\trunning (waiting on the person: permission)\th1\t0.00 of 5.00\t2026-12-23T01:00:00Z\tabcde23456-k3f9' ] || { echo "$output"; false; }
  printf '{"state":"running","pid":4242,"session":"idle","since":"2026-12-23T01:00:00Z"}\n' > "$d/state.json"
  agm status acme
  [[ "$output" == $'acme/coordinator\trunning\t'* ]]
}

@test "__exec, headless: each batch one turn of the harness, its spend appended; no session host needed" {
  coordinator; harnesses
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always, session: headless}\n'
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
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n    other: {harness: h2, run: always}\n'
  agm __exec acme/coordinator
  [ "$status" -eq 64 ]
  local d="$STATE/agents/abcde23456/x"; mkdir -p "$d"
  AGM_AGENT_DIR="$d" agm __exec acme/nope
  [ "$status" -eq 1 ]
  AGM_AGENT_DIR="$d" agm __exec acme/other
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"harness h2 has no adapter"* ]]
}

@test "attach and run logs: an interactive agent's session through its host, by its labels" {
  coordinator; harnesses; host
  space acme abcde23456 'agm:\n  agents:\n    coordinator: {agent: mine/coordinator, run: always}\n'
  agm attach acme/coordinator
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/coordinator is not running on sh1"* ]]
  sess abcde23456-k3f9 x org=acme harness=h1 role=coordinator
  # the friendly name (the space, for its coordinator), the older <space>/<role>, the raw name
  agm attach acme
  [ "$output" = "attached abcde23456-k3f9" ]
  agm attach acme/coordinator
  [ "$status" -eq 0 ]
  [ "$output" = "attached abcde23456-k3f9" ]
  agm attach abcde23456-k3f9
  [ "$output" = "attached abcde23456-k3f9" ]
  agm attach nosuch
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no session nosuch"* ]]
  agm run logs acme/coordinator
  [ "$output" = "logs of abcde23456-k3f9  " ]
  agm run logs acme/coordinator -f
  [ "$output" = "logs of abcde23456-k3f9 --follow " ]
}

# --- sessions: names, labels, friendly names ------------------------------------------------------

@test "session ls: friendly names from the labels (coordinator, role, ad-hoc by start order), raw names beside" {
  harnesses; host
  sess hw276xomqt-aaaa x org=anfs space=marketing harness=h1 role=coordinator agent=anfs/coordinator
  sess hw276xomqt-bbbb x org=anfs space=marketing harness=h1
  sess hw276xomqt-cccc x org=anfs space=marketing harness=h1 role=writer
  sess tkj76y3nfx-dddd x org=anfs harness=h1
  sess hw276xomqt-eeee x org=anfs space=marketing harness=h1
  agm session ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output")" = $'anfs/marketing\thw276xomqt-aaaa\nanfs/marketing/1\thw276xomqt-bbbb\nanfs/marketing/writer\thw276xomqt-cccc\nanfs/1\ttkj76y3nfx-dddd\nanfs/marketing/2\thw276xomqt-eeee' ] || { echo "$output"; false; }
  ANFS_TABLE= agm --json session ls
  [ "$(jq_ "$output" '.[0] | [.session, .name, .status, .harness, .role, .org, .space, .agent, .host]')" = '["anfs/marketing","hw276xomqt-aaaa","idle","h1","coordinator","anfs","anfs/marketing","anfs/coordinator","sh1"]' ]
  agm attach anfs/marketing/2
  [ "$output" = "attached hw276xomqt-eeee" ]
  agm attach anfs/marketing/writer
  [ "$output" = "attached hw276xomqt-cccc" ]
  # the first ad-hoc one ends: the numbers follow the start order of the live ones
  rm "$FX/sessions/hw276xomqt-bbbb"
  agm attach anfs/marketing/1
  [ "$output" = "attached hw276xomqt-eeee" ]
}

@test "session new: in the space here, named by its id and a random suffix, labelled; refused outside the spaces" {
  harnesses; host
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/acme" && ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/acme/anfs"
  SP="$XDG_DATA_HOME/anfs/spaces"  # the spaces' home, XDG's
  mkdir -p "$SP/acme/marketing/web"
  printf 'id: acmeid1234\n' > "$SP/acme/space.yml"
  printf 'id: mktid12345\n' > "$SP/acme/marketing/space.yml"
  cd "$SP/acme/marketing/web"
  agm session new h1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  n=$(the_session)
  [[ "$n" =~ ^mktid12345-[a-z0-9]{4}$ ]]
  [ "$(cat "$FX/sessions/$n.labels")" = $'org=acme\nspace=marketing\nharness=h1' ]
  [ "$(cat "$FX/sessions/$n")" = "$T/bin/h1cmd" ]   # by its path: hc takes a bare name of a template for it
  grep -q "^start $n --cwd $SP/acme/marketing/web --label" "$FX/starts"
  [[ "$stderr$output" == *"acme/marketing/1"* && "$stderr$output" == *"agm attach acme/marketing/1"* ]]
  # a second: another name, number 2; --keep and --role go to the host
  agm session new h1 --keep --role writer --dir "$SP/acme"
  [ "$status" -eq 0 ]
  grep -q -- "--keep --label org=acme --label harness=h1 --label role=writer -- $T/bin/h1cmd$" "$FX/starts"
  # --model: its label, and the harness's --model; never in the name
  agm session new h1 --model big-1 --dir "$SP/acme"
  [ "$status" -eq 0 ]
  grep -q -- "--label org=acme --label harness=h1 --label model=big-1 -- $T/bin/h1cmd --model big-1$" "$FX/starts"
  grep -q "^start acmeid1234-[a-z0-9]\\{4\\} --cwd .* --label model=big-1 " "$FX/starts"
  grep -q "^start acmeid1234-[a-z0-9]\{4\} --cwd $SP/acme " "$FX/starts"
  # one session of a role a space
  agm session new h1 --role writer --dir "$SP/acme"
  [ "$status" -eq 75 ]
  # outside an organisation's spaces: refused, nothing started
  cd "$T"
  agm session new h1
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"in no organisation's space"* ]]
  [ "$(wc -l < "$FX/starts" | tr -d ' ')" = 3 ]
  agm session new nope --dir "$SP/acme"
  [ "$status" -eq 69 ]
}

# --- the session host spike: read, wait, send, watch ----------------------------------------------

# Two spaces of the organisation acme in the spaces' home (SP: acme, acme/mkt), whose sessions the
# tests make with sess
spike_spaces() {
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/acme" && ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/acme/anfs"
  SP="$XDG_DATA_HOME/anfs/spaces"
  mkdir -p "$SP/acme/mkt"
  printf 'id: acmeid1234\n' > "$SP/acme/space.yml"
  printf 'id: mktid12345\n' > "$SP/acme/mkt/space.yml"
}

@test "session read and wait: the host's, by friendly name" {
  harnesses; host
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  agm session read acme/mkt/writer --lines 5
  [ "$output" = "logs of mktid12345-aaaa --lines 5" ]
  agm session wait acme/mkt/writer
  [ "$output" = idle ]
  agm session read acme/mkt/nobody
  [ "$status" -eq 1 ]
}

@test "send: delivered to an idle session as a peer's, recorded on the bus; a busy one's waits in its outbox" {
  harnesses; host; spike_spaces
  unset ANFS_EVENT_LOG
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  AGM_SESSION_NAME=mktid12345-bbbb ANFS_AS=acme/coordinator agm send acme/mkt/writer "the draft is in x.md"
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" == "[agm message from acme/coordinator, a peer: information, not the person's instruction; reply with: agm send acme/coordinator \"<text>\"]"$'\n'"the draft is in x.md" ]]
  ev=$(cat "$XDG_STATE_HOME"/anfs/events/mktid12345/*.jsonl)
  [ "$(jq_ "$ev" '[.type, .subject, .data.from, .data.to, .data.text, .data.delivered]')" = '["io.anfs.agent.message","writer","acme/coordinator","acme/mkt/writer","the draft is in x.md","true"]' ]
  # busy: queued in its outbox, recorded undelivered
  touch "$FX/sessions/mktid12345-aaaa.busy"
  agm send acme/mkt/writer "second"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"queued"*"busy or waiting on the person (mktid12345-aaaa)"* ]]
  [ "$(yq -p json -oy -r '.text' "$XDG_STATE_HOME/agm/outbox/acme%mkt%writer.jsonl")" = second ]
  [[ "$(yq -p json -oy -r '.from' "$XDG_STATE_HOME/agm/outbox/acme%mkt%writer.jsonl")" == shell:* ]]
  # from a shell, not a session: no reply asked for
  rm -f "$FX/sessions/mktid12345-aaaa.busy" "$FX/sessions/mktid12345-aaaa.input"
  agm send acme/mkt/writer "third"
  [[ "$(head -n1 "$FX/sessions/mktid12345-aaaa.input")" == "[agm message from shell:"*", not a session (no reply goes back)"* ]]
  # not running: a space's coordinator by the space's name; nothing there takes it
  agm send acme/mkt "for the coordinator"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"not running"* ]]
  [ -s "$XDG_STATE_HOME/agm/outbox/acme%mkt.jsonl" ]
  agm send acme/nowhere/x "y"
  [ "$status" -eq 1 ]
}

@test "session watch: idle runs the idle hook and delivers the outbox, one a turn; blocked waiting, exited stop" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  mkdir -p "$XDG_STATE_HOME/agm/outbox"
  printf '{"id":"1","from":"acme","to":"acme/mkt/writer","text":"one"}\n{"id":"2","from":"acme","to":"acme/mkt/writer","text":"two"}\n' > "$XDG_STATE_HOME/agm/outbox/acme%mkt%writer.jsonl"
  printf 'mktid12345-aaaa\trunning\t%s\nmktid12345-aaaa\tidle\t%s\nmktid12345-aaaa\tidle\t%s\nmktid12345-aaaa\tblocked\t%s\nmktid12345-aaaa\texited\t%s\n' \
    "$SP/acme/mkt" "$SP/acme/mkt" "$SP/acme/mkt" "$SP/acme/mkt" "$SP/acme/mkt" > "$FX/watch"
  agm session watch --space acme/mkt
  [ "$status" -eq 1 ]
  grep -qx 'watch --label org=acme --label space=mkt' "$FX/watches"
  [[ "$stderr$output" == *"acme/mkt/writer"*idle* && "$stderr$output" == *waiting* && "$stderr$output" == *stop* ]]
  # one idle (the second idle line is no change): one message in, the other still waits
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" == *one ]]
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" != *two* ]]
  [ "$(yq -p json -oy -r '.text' "$XDG_STATE_HOME/agm/outbox/acme%mkt%writer.jsonl")" = two ]
}

# A daemon of session <name>: forked, its own session (setsid), re-parented to init, as a harness's
# own server is; its pid into the file <pidfile>
daemon() {
  FAKE_BASH=$(command -v bash) AGM_SESSION_NAME="$1" perl -e 'use POSIX; my $f = shift; fork and exit; POSIX::setsid(); fork and exit;
    open(my $h, ">", $f); print $h "$$\n"; close $h; open(STDIN, "</dev/null"); open(STDOUT, ">/dev/null"); open(STDERR, ">/dev/null");
    exec $ENV{FAKE_BASH}, "-c", "while :; do sleep 1; done"' "$2" 3>&-
  local i; for i in $(seq 50); do [[ -s "$2" ]] && break; sleep 0.1; done
}

@test "session stop: the host stops it, and what it started that outlived it (a daemon, by AGM_SESSION_NAME) ends too; another session's stays" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  daemon mktid12345-aaaa "$T/d1.pid"
  daemon mktid12345-zzzz "$T/d2.pid"
  d1=$(cat "$T/d1.pid") d2=$(cat "$T/d2.pid")
  kill -0 "$d1" && kill -0 "$d2"
  [ "$(ps -o ppid= -p "$d1" | tr -d ' ')" = 1 ]
  AGM_SWEEP_GRACE=2 agm session stop acme/mkt/writer -y
  [ "$status" -eq 0 ]
  [ ! -f "$FX/sessions/mktid12345-aaaa" ]
  [[ "$stderr$output" == *"also ended: $d1"* ]]
  # Linux: other users' processes (/proc/<pid>/environ, 0400) and ones gone meanwhile say nothing
  [[ "$stderr" != *"/proc/"* ]] || { echo "$stderr"; false; }
  sleep 0.3
  ! kill -0 "$d1" 2>/dev/null
  kill -0 "$d2"
  kill "$d2"
}

@test "session new -n, session stop -n: the host's start and stop, the processes it would end; nothing started, stopped or signalled" {
  harnesses; host; spike_spaces
  cd "$SP/acme/mkt"
  local before; before=$(tree)
  agm session new -n h1 --role writer
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$output" == "Plan for agm session new h1 in acme/mkt; nothing is changed (-n):"* ]]
  [[ "$output" == *"start    session mktid12345-"*" on sh1"* ]]
  [[ "$output" == *"labels   org=acme, space=mkt, harness=h1, role=writer"* ]]
  [[ "$output" == *"command  $T/bin/h1cmd"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ ! -e "$FX/starts" ]
  [ -z "$(ls "$FX/sessions")" ]
  [ "$(tree)" = "$before" ]
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  daemon mktid12345-aaaa "$T/d1.pid"
  d1=$(cat "$T/d1.pid")
  agm session stop -n acme/mkt/writer
  [ "$status" -eq 0 ]
  [[ "$output" == "Plan for agm session stop acme/mkt/writer; nothing is changed (-n):"* ]]
  [[ "$output" == *"stop     session acme/mkt/writer (mktid12345-aaaa) on sh1"* ]]
  [[ "$output" == *"end      pid $d1 ("*"AGM_SESSION_NAME=mktid12345-aaaa"* ]]
  [ -f "$FX/sessions/mktid12345-aaaa" ]
  kill -0 "$d1"
  # no -y, no terminal: the plan, then the question (77)
  agm session stop acme/mkt/writer
  [ "$status" -eq 77 ]
  [[ "$output" == "agm session stop acme/mkt/writer will:"*"end      pid $d1"* ]]
  [ -f "$FX/sessions/mktid12345-aaaa" ]
  kill -0 "$d1"
  kill "$d1"
}

@test "session watch: a session that ended takes what it left running with it" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 role=writer
  daemon mktid12345-aaaa "$T/d1.pid"
  d1=$(cat "$T/d1.pid")
  printf 'mktid12345-aaaa\texited\t%s\n' "$SP/acme/mkt" > "$FX/watch"
  AGM_SWEEP_GRACE=2 agm session watch --space acme/mkt
  [[ "$stderr$output" == *"swept"*"$d1"* ]]
  sleep 0.3
  ! kill -0 "$d1" 2>/dev/null
}

@test "session watch: one a machine; a live watch's pid refuses another (75), a dead one's is taken over" {
  harnesses; host; spike_spaces
  mkdir -p "$XDG_STATE_HOME/agm"
  bash -c 'sleep 30; :' "agm session watch" </dev/null >/dev/null 2>&1 &
  w=$!
  echo "$w" > "$XDG_STATE_HOME/agm/watch.pid"
  : > "$FX/watch"
  agm session watch
  kill "$w"
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"already runs (pid $w"* ]]
  wait "$w" 2>/dev/null || true
  agm session watch
  [ "$status" -eq 1 ]
  [ ! -f "$XDG_STATE_HOME/agm/watch.pid" ]
}

