#!/usr/bin/env bats
# agm: the harnesses and session hosts (packages a stub ppm says are one), sync and check, the MCP
# servers and agm's block, and the sessions on a stub session host (their names, labels, friendly
# names, which one holds its space's coordinator: the lease, lib/anfs/tools/agm/coordinator.sh; attach, send,
# read, wait, watch, stop), run as a person runs them, in a temp HOME with every XDG directory
# inside it. ppm, psm and wsm are stubs printing what a test wrote; the harness and the session
# host are stub adapters: no harness is ever found or run, no token spent. PATH is the stubs'
# bin (with bash and yq linked in) and the system's directories, nothing else. The coordinator's
# lease itself (take, show, release, its TTLs and events) is coordinator.bats', its wait
# (agm __listen) listen.bats'.
#   bats packages/agm/tests/agm.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  PKG="$REPO/packages/agm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # nothing of the caller's: its settings, its directories, its colour, a harness's
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!ANFS_AGM_@}" "${!ANFS_ANFSD_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_SCOPE
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$REPO/distro/lib/anfs" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 _ANFS_TABLE=tsv FX="$T/fx"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs/tools/agm" "$HOME/.config/anfs" "$FX" "$T/bin" \
    "$HOME/.local/share/anfs/sources/mine" "$HOME/mine"
  ln -s "$PKG/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKG/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$PKG/home/.config/anfs/tools/agm/agm.env" "$HOME/.config/anfs/tools/agm/agm.env"
  # the sources: one organisation, mine, its source ~/mine
  printf 'organizations: {}\n' > "$HOME/default-machine.yml"
  export _ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  printf 'organizations:\n  mine: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/mine/anfs"
  # the stubs: each prints the fixture file its arguments name (fx/<tool>-<words>.json), else []
  local t
  for t in ppm psm wsm; do
    cat > "$T/bin/$t" <<STUB
#!/usr/bin/env bash
printf '%s\n' "$t \$*" >> "$FX/calls"
k="\${*//--json/}"; k="\${k//--space all/}"; k="\${k//--all/}"; k=\$(printf '%s' "\$k" | sed 's/--*\([a-z]\)/\1/g' | tr -s ' ' | sed 's/^ //;s/ \$//;s/ /-/g')
f="$FX/$t-\$k.json"
# wsm ls --json: each space's sections read from its space.yml at the call, as wsm gives them
# (a spec given, its rows are the same file's: the tests' spaces are one organisation's)
if [[ "$t \$k" == "wsm ls" || "$t \$k" == "wsm ls-"* ]]; then "$BATS_TEST_DIRNAME/ls-sections" "$FX/wsm-ls.json"
elif [[ -f "\$f" ]]; then cat "\$f"; elif [[ "\$*" == *--json* ]]; then echo '[]'; fi
STUB
    chmod +x "$T/bin/$t"
  done
  # nothing of this machine's: bash and yq linked in beside the stubs, then the system's directories
  ln -s "$(command -v bash)" "$T/bin/bash"
  ln -s "$(command -v yq)" "$T/bin/yq"
  export PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  STATE="$HOME/.local/state/anfs/tools/anfsd"
}

teardown() {
  [[ -z "${SLEEPER:-}" ]] || kill "$SLEEPER" 2>/dev/null || true
  local p
  for p in "${LIVE[@]}"; do kill "$p" 2>/dev/null || true; done
}

agm() { run --separate-stderr "$HOME/.local/bin/agm" "$@" </dev/null; }
jq_() { yq -p json -o json -I0 "$2" <<< "$1"; }
jr() { yq -p json -r "$2" <<< "$1"; }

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
         printf '%s\n' "\$*" > "\$s"; printf '%s\n' "\$@" > "\$s.argv"; q=\$(( \$(cat "$FX/seq" 2>/dev/null || echo 0) + 1 )); echo "\$q" > "$FX/seq"; echo "\$q" > "\$s.created" ;;
  status) [[ -f "\$s" ]] || { echo exited; exit 1; }; if [[ -f "\$s.blocked" ]]; then echo blocked; cat "\$s.blocked"; else echo idle; fi ;;
  deliver) if [[ -f "\$s.busy" ]]; then rm -f "\$s.busy"; exit 75; fi; cat >> "\$s.input" ;;
  stop) rm -f "\$s" ;;
  logs) echo "logs of \$2 \${3:-} \${4:-}" ;;
  attach) echo "attached \$2" ;;
  wait) [[ -f "\$s" ]] || { echo exited; exit 1; }; echo idle ;;
  watch) printf '%s\n' "\$*" >> "$FX/watches"; cat "$FX/watch" 2>/dev/null; exit 1 ;;
  list) printf '%s\n' "\$*" >> "$FX/lists"; shift; want=(); while (( \$# )); do want+=("\$2"); shift 2; done
        for f in "$FX"/sessions/*.labels; do [[ -f "\$f" ]] || continue; n="\${f##*/}"; n="\${n%.labels}"; [[ -f "$FX/sessions/\$n" ]] || continue
          ok=1; for w in "\${want[@]}"; do grep -qxF -- "\$w" "\$f" || ok=0; done; (( ok )) || continue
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

@test "help: bare, -h and --help within their sizes and 80 columns; the topics" {
  agm
  [ "$status" -eq 0 ]
  [[ "$output" == *"the agent manager"* ]]
  (( ${#lines[@]} <= 15 ))
  agm --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  local l; for l in "${lines[@]}"; do (( ${#l} <= 80 )); done
  agm help coordinators
  [[ "$output" == *"agm coordinator claim"* && "$output" == *"agm.coordinator.wake"* && "$output" == *"coordinator.md"* ]]
  agm help harnesses
  [[ "$output" == *"meta:"* && "$output" == *"adapter mcp list <dir>"* ]]
  agm help hosts
  [[ "$output" == *"deliver <name>"* && "$output" == *"attach <name>"* && "$output" == *"unknown"* ]]
  [[ "$output" == *"anfs/marketing/2"* && "$output" == *"HC_SESSION=anfs"* ]]
  # what went with the roles (anfs-5biq8): no definitions, no long-running agents, no host list
  local c; for c in ls show up down status attach send "host ls" __exec; do
    agm $c
    [ "$status" -ne 0 ] || { echo "agm $c: $output"; false; }
  done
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
  agm harness show h1
  [ "$status" -eq 0 ]
  [[ "$output" == *"Title: Harness One"* && "$output" == *"Adapter: ~/.local/lib/agm.d/h1/adapter"* ]]
  _ANFS_TABLE= agm --json harness show h1
  [ "$(jq_ "$output" '[.skills.user, .instructions.user, .mcp.project]')" = '["~/.h1/skills","~/.h1/AGENTS.md",".h1.json"]' ]
  agm harness show nope
  [ "$status" -eq 1 ]
}

# Harnesses that say which contracts they meet and their priority (meta.harness.contracts,
# .priority): h1 and h2 coordinate, h3 does not; the priorities given
coordinating() {
  harnesses
  H1="${1:-10}" H2="${2:-20}" yq -p json -o json -I0 '(.[] | select(.package == "mine/h1") | .value) |= (from_json | .contracts = ["coordinate"] | .priority = (strenv(H1) | tonumber) | to_json(0))
    | (.[] | select(.package == "mine/h2") | .value) |= (from_json | .contracts = ["coordinate", "other"] | .priority = (strenv(H2) | tonumber) | to_json(0))
    | (.[] | select(.package == "mine/h3") | .value) |= (from_json | .priority = 99 | to_json(0))' "$FX/ppm-list-meta-harness.json" > "$FX/h.json"
  mv "$FX/h.json" "$FX/ppm-list-meta-harness.json"
}

@test "harness show: the contracts it meets and its priority (0 when none); ls --json has them" {
  coordinating
  agm harness show h2
  [ "$status" -eq 0 ]
  [[ "$output" == *$'Contracts:\n  - coordinate\n  - other'* && "$output" == *"Priority: 20"* ]] || { echo "$output"; false; }
  _ANFS_TABLE= agm --json harness ls --all
  [ "$(jq_ "$output" '[.[] | [.harness, .contracts, .priority]]')" = '[["h1",["coordinate"],10],["h2",["coordinate","other"],20],["h3",[],99]]' ] || { echo "$output"; false; }
  harnesses
  _ANFS_TABLE= agm --json harness show h1
  [ "$(jq_ "$output" '[.contracts, .priority]')" = '[[],0]' ] || { echo "$output"; false; }
}

@test "the machine's coordinator harness: the installed one meeting coordinate at the highest priority; ANFS_AGM_COORDINATOR_HARNESS over it; a tie or none: none, said" {
  coordinating 10 20
  agm __coordinator_harness
  [ "$status" -eq 0 ] && [ "$output" = h2 ]
  # h3's 99 does not count: it does not meet the contract; nor does an available one
  coordinating 30 20
  agm __coordinator_harness
  [ "$output" = h1 ]
  ANFS_AGM_COORDINATOR_HARNESS=h3 agm __coordinator_harness
  [ "$output" = h3 ]
  ANFS_AGM_COORDINATOR_HARNESS=none agm __coordinator_harness
  [ "$output" = none ]
  echo 'ANFS_AGM_COORDINATOR_HARNESS=h2' > "$HOME/.config/anfs/tools/agm/agm.local.env"
  agm __coordinator_harness
  [ "$output" = h2 ]
  rm "$HOME/.config/anfs/tools/agm/agm.local.env"
  ANFS_AGM_COORDINATOR_HARNESS='Not one' agm __coordinator_harness
  [ "$output" = none ] && [[ "$stderr" == *"is no harness's name"* ]]
  coordinating 20 20
  agm __coordinator_harness
  [ "$output" = none ] && [[ "$stderr" == *"h1, h2 meet coordinate at the same priority: ANFS_AGM_COORDINATOR_HARNESS says which"* ]] || { echo "$output $stderr"; false; }
  harnesses
  agm __coordinator_harness
  [ "$output" = none ] && [[ "$stderr" == *"no installed harness meets the coordinate contract"* ]]
  agm __coordinator_harness extra
  [ "$status" -eq 64 ]
}

@test "coordinator show <space>: the coordinator's harness by the cascade (its own, its parent's up to the root, the machine's) and who says it" {
  coordinating 10 20
  spike_spaces
  _ANFS_TABLE= agm --json coordinator show acme/mkt
  [ "$(jq_ "$output" '[.harness, .harness_from]')" = '["h2","the installed harnesses (meta.harness.contracts: coordinate)"]' ] || { echo "$output"; false; }
  printf 'id: acmeid1234\nagm: {coordinator: {harness: h1}}\n' > "$SP/acme/spaces/space.yml"
  _ANFS_TABLE= agm --json coordinator show acme/mkt
  [ "$(jq_ "$output" '[.harness, .harness_from]')" = '["h1","acme"]' ] || { echo "$output"; false; }
  printf 'id: mktid12345\nagm: {coordinator: none}\n' > "$SP/acme/spaces/mkt/space.yml"
  agm coordinator show acme/mkt
  [[ "$output" == *$'Harness: none\nHarness from: acme/mkt'* ]] || { echo "$output"; false; }
  printf 'id: mktid12345\nagm: {coordinator: {harness: h3, window: 5s}}\n' > "$SP/acme/spaces/mkt/space.yml"
  _ANFS_TABLE= agm --json coordinator show acme/mkt
  [ "$(jq_ "$output" '[.harness, .harness_from]')" = '["h3","acme/mkt"]' ]
  ANFS_AGM_COORDINATOR_HARNESS=h2 run --separate-stderr "$HOME/.local/bin/agm" --json coordinator show acme </dev/null
  [ "$(jq_ "$output" '.harness')" = '"h1"' ]
  printf 'id: acmeid1234\n' > "$SP/acme/spaces/space.yml"
  ANFS_AGM_COORDINATOR_HARNESS=h2 run --separate-stderr "$HOME/.local/bin/agm" --json coordinator show acme </dev/null
  [ "$(jq_ "$output" '[.harness, .harness_from]')" = '["h2","ANFS_AGM_COORDINATOR_HARNESS"]' ]
}

@test "installation validate: a host row per session host; the highest priority is the one agm uses, ANFS_AGM_SESSION_HOST over it, a tie none" {
  host
  agm installation validate
  [[ "$output" == *$'sh1/user\thost\tskip\tits adapter has no check (the one agm uses)'* ]] || { echo "$output"; false; }
  mkdir -p "$HOME/.local/lib/agm.d/sh2"; cp "$HOME/.local/lib/agm.d/sh1/session-host" "$HOME/.local/lib/agm.d/sh2/"
  cat > "$FX/ppm-list-meta-session_host.json" <<'JSON'
[{"package":"mine/sh1","status":"installed","value":"{\"name\":\"sh1\",\"priority\":10}"},
 {"package":"mine/sh2","status":"installed","value":"{\"name\":\"sh2\",\"priority\":50}"},
 {"package":"mine/sh3","status":"available","value":"{\"name\":\"sh3\",\"priority\":90}"},
 {"package":"mine/sh4","status":"installed","value":"{\"name\":\"sh4\",\"priority\":1}"}]
JSON
  agm installation validate
  grep -qx $'sh1/user\thost\tskip\tits adapter has no check' <<< "$output" || { echo "$output"; false; }
  [[ "$output" == *$'sh2/user\thost\tskip\tits adapter has no check (the one agm uses)'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'sh4/user\thost\tfail\tmissing: mine/sh4 has no session-host adapter'* ]] || { echo "$output"; false; }
  [[ "$output" != *sh3/* ]]
  ANFS_AGM_SESSION_HOST=sh1 agm installation validate
  [[ "$output" == *$'sh1/user\thost\tskip\tits adapter has no check (the one agm uses)'* ]] || { echo "$output"; false; }
  sed -i.bak 's/:50/:10/' "$FX/ppm-list-meta-session_host.json"
  agm installation validate
  [[ "$output" != *"(the one agm uses)"* ]] || { echo "$output"; false; }
  agm session ls
  [ "$status" -eq 69 ] && [[ "$stderr" == *"session hosts sh1, sh2 have the same priority: ANFS_AGM_SESSION_HOST says which"* ]] || { echo "$stderr"; false; }
}

@test "adapters in the package root (a machine set up with anfs's own root): hosts and harnesses are found there" {
  host; harnesses
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.local/lib"
  mv "$HOME/.local/lib/agm.d" "$ANFS_PACKAGE_ROOT/.local/lib/agm.d"
  sess acmeid1234-aaaa x org=acme harness=h1
  agm session ls
  [ "$status" -eq 0 ] && [[ "$output" == acme/1$'\t'* ]] || { echo "$output$stderr"; false; }
  [ "$(cat "$FX/lists")" = list ]   # the package root's adapter, asked
  agm harness ls
  [[ "$output" == h1$'\t'ok$'\t'* ]] || { echo "$output"; false; }
  # the home's wins where both have one
  mkdir -p "$HOME/.local/lib/agm.d/sh1"
  printf '#!/bin/sh\necho "home: $1" >> "%s/home-calls"\n' "$FX" > "$HOME/.local/lib/agm.d/sh1/session-host"
  chmod +x "$HOME/.local/lib/agm.d/sh1/session-host"
  agm session ls
  grep -qx "home: list" "$FX/home-calls"
}

# --- sync and installation validate ------------------------------------------------------------------

@test "installation validate: instructions missing, replaced or imported; hooks; skills (psm, wsm); a space's MCP servers; exit 1" {
  harnesses
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  printf '[{"skill":"mine/a","status":"ok"},{"skill":"mine/b","status":"partial"}]\n' > "$FX/psm-ls.json"
  printf '[{"skill":"acme/x","status":"ok","space":"acme"}]\n' > "$FX/wsm-skill-ls.json"
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g]}\n'
  ANFS_RPC=1 agm installation validate
  [ "$status" -eq 0 ]
  agm installation validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing: ~/.h1/AGENTS.md → ~/.config/agents/AGENTS.md'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'h2/user\tinstructions\twarn\treplaced: ~/.h2/RULES.md is a file of its own: left as it is'* ]]
  [[ "$output" == *$'h1/user\thooks\tfail\tmissing: not in ~/.h1/settings'* ]]
  [[ "$output" == *$'h2/user\thooks\tskip\tno adapter'* ]]
  [[ "$output" == *$'*/user\tskills\tfail\tpartial: 1 ok, 1 partial (psm ls)'* ]]
  [[ "$output" == *$'*/acme\tskills\tok\t1 ok (wsm skill ls acme)'* ]]
  [[ "$output" == *$'h1/acme\tmcp\tfail\tmissing: not there: grafana (wsm mcp apply)'* ]]
  # --json: the fix of each, agm apply or what the row names
  _ANFS_TABLE= agm --json installation validate
  [ "$(jq_ "$output" '[.[] | select(.thing == "h1/user" or .thing == "h1/acme") | [.rule, .fix]]')" = '[["instructions","agm apply"],["hooks","agm apply"],["mcp","wsm mcp apply"]]' ] || { echo "$output"; false; }
  # a harness's rows and the every-harness ones; a name with none, a fail
  agm installation validate h2
  [[ "$output" != *$'h1/'* && "$output" == *$'h2/user\tinstructions'* && "$output" == *$'*/user\tskills'* ]] || { echo "$output"; false; }
  agm installation validate nope
  [ "$status" -eq 1 ]
  [[ "$output" == *$'nope\tharness\tfail\tno harness or session host nope here'* ]]
  # an import counts as given; a replaced file alone is a warning: exit 0, 1 under --strict
  echo "@~/.config/agents/AGENTS.md" > "$HOME/.h2/RULES.md"
  agm installation validate
  [[ "$output" == *$'h2/user\tinstructions\tok\t~/.h2/RULES.md imports it'* ]]
  echo "my own rules" > "$HOME/.h2/RULES.md"
  agm installation validate h2
  [ "$status" -eq 1 ]   # psm's partial skills
  printf '[{"skill":"mine/a","status":"ok"}]\n' > "$FX/psm-ls.json"
  agm installation validate h2
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  agm installation validate h2 --strict
  [ "$status" -eq 1 ]
}

@test "installation validate: the session host agm uses, its adapter's check (e.g. linger); none, or no check, says so" {
  harnesses
  agm installation validate
  [[ "$output" != *$'\thost\t'* ]]
  host
  agm installation validate
  [[ "$output" == *$'sh1/user\thost\tskip\tits adapter has no check'* ]] || { echo "$output"; false; }
  perl -i -pe 's/^  \*\) exit 69 ;;$/  check) [[ -f "\$FX\/kept" ]] && echo "outlives your logins" || { echo "linger off"; exit 1; } ;;\n  *) exit 69 ;;/' "$HOME/.local/lib/agm.d/sh1/session-host"
  grep -q '^  check)' "$HOME/.local/lib/agm.d/sh1/session-host"
  agm installation validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'sh1/user\thost\tfail\tmissing: linger off'* ]] || { echo "$output"; false; }
  touch "$FX/kept"
  agm installation validate
  [[ "$output" == *$'sh1/user\thost\tok\toutlives your logins'* ]]
}

# --- the MCP servers and agm's block of a new space.yml ----------------------------------------------

@test "mcp list: each installed space's valid agm.mcp entries, the invalid warned and left out; --json rows; SPEC and --all go to wsm ls" {
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g, --stdio]}\n    - {name: api, url: "https://x.example/mcp", headers: [tok]}\n    - {command: [nameless]}\n    - {name: both, command: [b], url: "http://b"}\n    - {name: badurl, url: "ftp://x"}\n    - {name: Upper, command: [u]}\n'
  space acme/web abcde23457 'agm:\n  coordinator: {harness: none}\n'
  # a space not installed here (no dir): none of its servers
  yq -i -p json -o json -I0 '. + [{"space": "away", "status": "not installed", "id": "abcde23458", "sections": {"agm": {"mcp": [{"name": "far", "command": ["f"]}]}}}]' "$FX/wsm-ls.json"
  agm mcp list
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/grafana\tacme\tstdio\nacme/api\tacme\thttp' ]
  [[ "$stderr" == *"acme: agm.mcp: left out (a name, and command: [...] or url: with optional headers: [...]): (no name), both, badurl, Upper"* ]]
  _ANFS_TABLE= agm mcp ls acme --json
  [ "$status" -eq 0 ]
  [ "$(jq_ "$output" '[.[] | [.server, .space, .kind, .name, .dir]]')" = "[[\"acme/grafana\",\"acme\",\"stdio\",\"grafana\",\"$HOME/spaces/acme\"],[\"acme/api\",\"acme\",\"http\",\"api\",\"$HOME/spaces/acme\"]]" ]
  [ "$(jq_ "$output" '[.[].entry]')" = '[{"name":"grafana","command":["g","--stdio"]},{"name":"api","url":"https://x.example/mcp","headers":["tok"]}]' ]
  grep -qx "wsm ls acme --json" "$FX/calls"
  agm mcp list --all
  [ "$status" -eq 0 ]
  grep -qx "wsm ls --space all --json" "$FX/calls"
  # wsm's refusal is agm's
  printf '#!/bin/sh\necho "wsm: no space nope" >&2; exit 2\n' > "$T/bin/wsm"
  agm mcp list nope
  [ "$status" -eq 2 ] && [[ "$stderr" == *"wsm: no space nope"* ]]
}

@test "section (no key): agm's block, the MCP servers asked; the default's coordinator and hooks kept; null when empty" {
  space acme abcde23456 'agm:\n  mcp:\n    - {name: grafana, command: [g]}\n'
  local d='{"coordinator":{"harness":"h1","wake":["run.*"]},"hooks":{"start":{"read":["X.md"]}},"mcp":[{"name":"dflt","command":["d"]}]}'
  agm section show --questions --defaults "$d"
  [ "$status" -eq 0 ]
  [ "$(jr "$output" '[.key, .tool] | join(" ")')" = "agm agm" ]
  [ "$(jq_ "$output" '[.questions[] | [.id, .type, .default]]')" = '[["servers","multi",["dflt"]]]' ] || { echo "$output"; false; }
  [ "$(jq_ "$output" '.questions[0].choices')" = '[{"value":"dflt","label":"from the default"},{"value":"grafana","label":"from acme"}]' ]
  [ "$(jq_ "$output" '.default')" = "$d" ] || { echo "$output"; false; }
  # the answers: a server of an installed space's
  agm section show --answers '{"servers":["grafana"]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"agm","value":{"mcp":[{"name":"grafana","command":["g"]}]}}' ] || { echo "$output"; false; }
  agm section show --defaults "$d" --answers '{"servers":[]}'
  [ "$(jq_ "$output" '.value')" = '{"coordinator":{"harness":"h1","wake":["run.*"]},"hooks":{"start":{"read":["X.md"]}}}' ] || { echo "$output"; false; }
  # nothing picked, no default: no block
  agm section show --answers '{"servers":[]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"key":"agm","value":null}' ]
  agm section show --answers '{"mcp":[]}'
  [ "$status" -eq 64 ] && [[ "$stderr" == *"agm section show has no question 'mcp'"* ]]
}

@test "apply: links the instructions, writes the hooks, runs psm apply, wsm skill install, wsm mcp apply; -n is installation validate's rows" {
  harnesses
  mkdir -p "$HOME/.config/agents" "$HOME/.h2"
  echo "# mine" > "$HOME/.config/agents/AGENTS.md"
  echo "my own rules" > "$HOME/.h2/RULES.md"
  agm apply -n
  [ "$status" -eq 0 ]
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing'* ]] || { echo "$output"; false; }
  [ ! -e "$HOME/.h1/AGENTS.md" ]
  agm apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.h1/AGENTS.md")" = "$HOME/.config/agents/AGENTS.md" ]
  [ "$(cat "$HOME/.h2/RULES.md")" = "my own rules" ]
  [ -f "$HOME/.h1/hooks" ]
  grep -qx "psm apply" "$FX/calls"
  grep -qx "wsm skill install" "$FX/calls"
  grep -qx "wsm mcp apply" "$FX/calls"
  [[ "$output" == *"Gave every harness what is declared for it"* ]]
  agm installation validate --status=warn,fail
  [[ "$output" != *$'h1/user\tinstructions'* ]]
  # a link to nothing (an old package's) is replaced
  rm "$HOME/.h1/AGENTS.md"; ln -s "$HOME/gone" "$HOME/.h1/AGENTS.md"
  agm installation validate
  [[ "$output" == *$'h1/user\tinstructions\tfail\tmissing: a link to nothing'* ]]
  agm apply
  [ "$(readlink "$HOME/.h1/AGENTS.md")" = "$HOME/.config/agents/AGENTS.md" ]
}

# Every path under HOME, sorted: what a -n must leave as it was
tree() { (cd "$HOME" && find . | LC_ALL=C sort); }

# --- sessions: names, labels, friendly names ------------------------------------------------------

@test "session ls: friendly names <space>/<n> from the labels, by start order in each space; raw names beside; --json" {
  harnesses; host
  sess hw276xomqt-aaaa x org=anfs space=marketing harness=h1 model=big
  sess hw276xomqt-bbbb x org=anfs space=marketing harness=h1
  sess tkj76y3nfx-dddd x org=anfs harness=h1
  sess hw276xomqt-eeee x org=anfs space=marketing harness=h1
  agm session ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1-5 <<< "$output")" = $'anfs/marketing/1\tanfs/marketing\th1\tsh1\tno\nanfs/marketing/2\tanfs/marketing\th1\tsh1\tno\nanfs/1\tanfs\th1\tsh1\tno\nanfs/marketing/3\tanfs/marketing\th1\tsh1\tno' ] || { echo "$output"; false; }
  _ANFS_TABLE= agm --json session ls
  [ "$(jq_ "$output" '[.[] | .session + " " + .name]')" = '["anfs/marketing/1 hw276xomqt-aaaa","anfs/marketing/2 hw276xomqt-bbbb","anfs/1 tkj76y3nfx-dddd","anfs/marketing/3 hw276xomqt-eeee"]' ] || { echo "$output"; false; }
  [ "$(jq_ "$output" '.[0] | [.session, .name, .space, .harness, .host, .coordinator, .status, .org, .model]')" = '["anfs/marketing/1","hw276xomqt-aaaa","anfs/marketing","h1","sh1","no","idle","anfs","big"]' ] || { echo "$output"; false; }
  _ANFS_TABLE=aligned agm session ls
  [[ "${lines[0]}" =~ ^SESSION\ +SPACE\ +HARNESS\ +HOST\ +COORDINATOR\ +STATUS\ +AGE$ ]] || { echo "$output"; false; }
  agm session attach anfs/marketing/3
  [ "$output" = "attached hw276xomqt-eeee" ]
  agm session attach hw276xomqt-bbbb
  [ "$output" = "attached hw276xomqt-bbbb" ]
  # the first one ends: the numbers follow the start order of the live ones
  rm "$FX/sessions/hw276xomqt-aaaa"
  agm session attach anfs/marketing/1
  [ "$output" = "attached hw276xomqt-bbbb" ]
  agm session attach nosuch
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no session nosuch"* ]]
}

@test "session create: in the space here, named by its id and a random suffix, labelled; refused outside the spaces" {
  harnesses; host
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/acme" && ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/acme/anfs"
  SP="$XDG_DATA_HOME/anfs/organizations"  # the organisations' root, XDG's: a space <org>/<rest> at $SP/<org>/spaces/<rest>
  mkdir -p "$SP/acme/spaces/marketing/web"
  printf 'id: acmeid1234\n' > "$SP/acme/spaces/space.yml"
  printf 'id: mktid12345\n' > "$SP/acme/spaces/marketing/space.yml"
  cd "$SP/acme/spaces/marketing/web"
  agm session create h1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  n=$(the_session)
  [[ "$n" =~ ^mktid12345-[a-z0-9]{4}$ ]]
  [ "$(cat "$FX/sessions/$n.labels")" = $'org=acme\nspace=marketing\nharness=h1' ]
  [ "$(cat "$FX/sessions/$n")" = "$T/bin/h1cmd" ]   # by its path: hc takes a bare name of a template for it
  grep -q "^start $n --cwd $SP/acme/spaces/marketing/web --label" "$FX/starts"
  [[ "$stderr$output" == *"acme/marketing/1"* && "$stderr$output" == *"agm session attach acme/marketing/1"* ]]
  # a second: another name; --keep goes to the host; no --role
  agm session create h1 --keep --dir "$SP/acme/spaces"
  [ "$status" -eq 0 ]
  grep -q -- "--keep --label org=acme --label harness=h1 -- $T/bin/h1cmd$" "$FX/starts"
  agm session create h1 --role writer --dir "$SP/acme/spaces"
  [ "$status" -eq 64 ]
  # --model: its label, and the harness's --model; never in the name
  agm session create h1 --model big-1 --dir "$SP/acme/spaces"
  [ "$status" -eq 0 ]
  grep -q -- "--label org=acme --label harness=h1 --label model=big-1 -- $T/bin/h1cmd --model big-1$" "$FX/starts"
  grep -q "^start acmeid1234-[a-z0-9]\\{4\\} --cwd .* --label model=big-1 " "$FX/starts"
  grep -q "^start acmeid1234-[a-z0-9]\{4\} --cwd $SP/acme/spaces " "$FX/starts"
  # outside an organisation's spaces: refused, nothing started
  cd "$T"
  agm session create h1
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"in no organisation's space"* ]]
  [ "$(wc -l < "$FX/starts" | tr -d ' ')" = 3 ]
  agm session create nope --dir "$SP/acme/spaces"
  [ "$status" -eq 69 ]
}

# --- the session host spike: read, wait, send, watch ----------------------------------------------

# Two spaces of the organisation acme in the spaces' home (SP: acme, acme/mkt), installed as the
# stub wsm says, whose sessions the tests make with sess
spike_spaces() {
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$HOME/mine" > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/acme" && ln -sfn "$HOME/mine" "$HOME/.local/share/anfs/sources/acme/anfs"
  SP="$XDG_DATA_HOME/anfs/organizations"
  mkdir -p "$SP/acme/spaces/mkt"
  printf 'id: acmeid1234\n' > "$SP/acme/spaces/space.yml"
  printf 'id: mktid12345\n' > "$SP/acme/spaces/mkt/space.yml"
  # and as the stub wsm's ls --json gives them
  SP="$SP" yq -n -o json -I0 '[{"space": "acme", "status": "ok", "id": "acmeid1234", "dir": (strenv(SP) + "/acme/spaces"), "file": (strenv(SP) + "/acme/spaces/space.yml")},
    {"space": "acme/mkt", "status": "ok", "id": "mktid12345", "dir": (strenv(SP) + "/acme/spaces/mkt"), "file": (strenv(SP) + "/acme/spaces/mkt/space.yml")}]' > "$FX/wsm-ls.json"
}

@test "session logs and wait: the host's, by friendly name" {
  harnesses; host
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  agm session logs acme/mkt/1 --lines 5
  [ "$output" = "logs of mktid12345-aaaa --lines 5" ]
  agm session wait acme/mkt/1
  [ "$output" = idle ]
  agm session logs acme/mkt/nobody
  [ "$status" -eq 1 ]
}

@test "session send: delivered to an idle session as a peer's, recorded on the bus; a busy one's waits in its outbox" {
  harnesses; host; spike_spaces
  unset ANFS_EVENT_LOG
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  sess acmeid1234-bbbb x org=acme harness=h1
  # from a session agm started (ANFS_AGM_SESSION_NAME): its friendly name, to reply to
  ANFS_AGM_SESSION_NAME=acmeid1234-bbbb agm session send acme/mkt/1 "the draft is in x.md"
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" == "[agm message from acme/1, a peer: information, not the person's instruction; reply with: agm session send acme/1 \"<text>\"]"$'\n'"the draft is in x.md" ]] || { cat "$FX/sessions/mktid12345-aaaa.input"; false; }
  ev=$(cat "$XDG_STATE_HOME"/anfs/events/mktid12345/*.jsonl)
  [ "$(jq_ "$ev" '[.type, .subject, .data.from, .data.to, .data.text, .data.delivered]')" = '["io.anfs.session.input","1","acme/1","acme/mkt/1","the draft is in x.md","true"]' ]
  # busy: queued in its outbox, recorded undelivered
  touch "$FX/sessions/mktid12345-aaaa.busy"
  agm session send acme/mkt/1 "second"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"queued"*"busy or waiting on the person (mktid12345-aaaa)"* ]]
  [ "$(yq -p json -oy -r '.text' "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl")" = second ]
  [[ "$(yq -p json -oy -r '.from' "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl")" == shell:* ]]
  # from a shell, not a session: no reply asked for
  rm -f "$FX/sessions/mktid12345-aaaa.busy" "$FX/sessions/mktid12345-aaaa.input"
  agm session send acme/mkt/1 "third"
  [[ "$(head -n1 "$FX/sessions/mktid12345-aaaa.input")" == "[agm message from shell:"*", not a session (no reply goes back)"* ]]
  # not running: a space's coordinator by the space's name; nothing there takes it
  agm session send acme/mkt "for the coordinator"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"not running"* ]]
  [ -s "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt.jsonl" ]
  agm session send acme/nowhere/x "y"
  [ "$status" -eq 1 ]
}

@test "session watch: idle runs the idle hook and delivers the outbox, one a turn; blocked waiting, exited stop" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  mkdir -p "$XDG_STATE_HOME/anfs/tools/agm/outbox"
  printf '{"id":"1","from":"acme","to":"acme/mkt/1","text":"one"}\n{"id":"2","from":"acme","to":"acme/mkt/1","text":"two"}\n' > "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl"
  printf 'mktid12345-aaaa\trunning\t%s\nmktid12345-aaaa\tidle\t%s\nmktid12345-aaaa\tidle\t%s\nmktid12345-aaaa\tblocked\t%s\nmktid12345-aaaa\texited\t%s\n' \
    "$SP/acme/spaces/mkt" "$SP/acme/spaces/mkt" "$SP/acme/spaces/mkt" "$SP/acme/spaces/mkt" "$SP/acme/spaces/mkt" > "$FX/watch"
  agm session watch --space acme/mkt
  [ "$status" -eq 1 ]
  grep -qx 'watch --label org=acme --label space=mkt' "$FX/watches"
  [[ "$stderr$output" == *"acme/mkt/1"*idle* && "$stderr$output" == *waiting* && "$stderr$output" == *stop* ]]
  # one idle (the second idle line is no change): one message in, the other still waits
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" == *one ]]
  [[ "$(cat "$FX/sessions/mktid12345-aaaa.input")" != *two* ]]
  [ "$(yq -p json -oy -r '.text' "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl")" = two ]
}

@test "session create: the start hook's text in its start log and its outbox, its first input at its first idle; never typed into its shell (anfs-ecylx)" {
  harnesses; host; spike_spaces
  printf 'id: mktid12345\nagm: {hooks: {start: {read: [NOTES.md]}}}\n' > "$SP/acme/spaces/mkt/space.yml"
  printf 'the space notes\n' > "$SP/acme/spaces/mkt/NOTES.md"
  cd "$SP/acme/spaces/mkt"
  agm session create h1 --no-remote-control
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  local n ob log
  n=$(the_session)
  ob="$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl" log="$XDG_STATE_HOME/anfs/tools/agm/starts/$n.log"
  # nothing typed in at the start: its shell may still be starting the harness
  [ ! -e "$FX/sessions/$n.input" ]
  grep -q 'the space notes' "$log" || { cat "$log"; false; }
  [ "$(yq -p json -oy -r '[.start, .from] | join(" ")' "$ob")" = "true agm hook run start" ] || { cat "$ob"; false; }
  # its first idle (the harness runs and waits): in as it is, no sender's line
  printf '%s\tidle\t%s\n' "$n" "$SP/acme/spaces/mkt" > "$FX/watch"
  agm session watch --space acme/mkt
  [[ "$(cat "$FX/sessions/$n.input")" == *"the space notes"* ]] || { cat "$FX/sessions/$n.input"; false; }
  [[ "$(cat "$FX/sessions/$n.input")" != *"agm message from"* ]]
  [ ! -e "$ob" ]
  # removed: its start log goes with it
  agm session remove acme/mkt/1 -y
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [ ! -e "$log" ]
}

@test "session show: starting until its harness runs, why the last line on its screen; then the host's status (anfs-ecylx)" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  _ANFS_TABLE= agm --json session show acme/mkt/1
  [ "$(jq_ "$output" '[.status, .harness_running, .why]')" = '["starting",false,"logs of mktid12345-aaaa --lines 40"]' ] || { echo "$output$stderr"; false; }
  agm session show acme/mkt/1
  [[ "$output" == *"Status: starting"*"Why: logs of mktid12345-aaaa"* ]] || { echo "$output"; false; }
  # its harness runs in it: a process of the session (ANFS_AGM_SESSION_NAME in its environment)
  # whose program is the harness's command (here a script: the interpreter's first argument; bash,
  # not /bin/sh: macOS's ps -E shows no platform binary's environment)
  printf '#!%s\nwhile :; do sleep 1; done\n' "$(command -v bash)" > "$T/bin/h1cmd"
  ANFS_AGM_SESSION_NAME=mktid12345-aaaa "$T/bin/h1cmd" </dev/null >/dev/null 2>&1 3>&- &
  LIVE+=($!)
  sleep 0.5
  _ANFS_TABLE= agm --json session show acme/mkt/1
  [ "$(jq_ "$output" '[.status, .harness_running, .why]')" = '["idle",true,null]' ] || { echo "$output$stderr"; false; }
}

# --- the coordinator, a field of a session (the lease: lib/anfs/tools/agm/coordinator.sh) ---------------------

# Session <name> of space acme/mkt takes its coordinator, as a harness's hook in it does: in the
# space's directory, ANFS_AGM_SESSION_NAME its name, a live process its holder (SLEEPER)
take() {
  sleep 300 3>&- & SLEEPER=$!
  ( cd "$SP/acme/spaces/mkt" && ANFS_AGM_SESSION_NAME="$1" "$HOME/.local/bin/agm" coordinator claim --pid "$SLEEPER" </dev/null >/dev/null )
}

@test "session ls: COORDINATOR yes for the session that took its space's coordinator; --coordinator filters; show says it" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  sess mktid12345-bbbb x org=acme space=mkt harness=h1
  sess acmeid1234-cccc x org=acme harness=h1
  agm session ls
  [ "$(cut -f1,5 <<< "$output")" = $'acme/mkt/1\tno\nacme/mkt/2\tno\nacme/1\tno' ] || { echo "$output"; false; }
  take mktid12345-bbbb
  grep -q '"session":"agm:mktid12345-bbbb"' "$XDG_STATE_HOME/anfs/leases/mktid12345/coordinator.json"
  agm session ls
  [ "$(cut -f1,5 <<< "$output")" = $'acme/mkt/1\tno\nacme/mkt/2\tyes\nacme/1\tno' ] || { echo "$output"; false; }
  agm session ls --coordinator=yes
  [ "$(cut -f1 <<< "$output")" = acme/mkt/2 ]
  agm session show acme/mkt/2
  [ "$status" -eq 0 ]
  [[ "$output" == *"Coordinator: yes"* ]] || { echo "$output"; false; }
  # its start as a time, not its status (the detail's REPLY kept)
  _ANFS_TABLE= agm --json session show acme/mkt/2
  [[ "$(jr "$output" '.since')" == 1970-01-01T* ]] || { echo "$output"; false; }
  # a space's path: its coordinator's lease, and the session that holds it; session show names it
  agm session show acme/mkt
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"agm coordinator show acme/mkt"* ]] || { echo "$stderr"; false; }
  _ANFS_TABLE= agm --json coordinator show acme/mkt
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [ "$(jq_ "$output" '[.space, .status, .holder_session, .session] | join(" ")')" = '"acme/mkt working agm:mktid12345-bbbb mktid12345-bbbb"' ] || { echo "$output"; false; }
  # the holder gone: no one's
  kill "$SLEEPER"; wait "$SLEEPER" 2>/dev/null || true; SLEEPER=""
  agm session ls
  [ "$(cut -f5 <<< "$output" | sort -u)" = no ]
}

@test "session attach <space>: the session that holds its coordinator; none holds it: 1, said" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  sess mktid12345-bbbb x org=acme space=mkt harness=h1
  agm session attach acme/mkt
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no session on sh1 holds acme/mkt's coordinator"* ]] || { echo "$stderr"; false; }
  take mktid12345-bbbb
  agm session attach acme/mkt
  [ "$status" -eq 0 ]
  [ "$output" = "attached mktid12345-bbbb" ]
}

# --- the sessions agm did not start (lib/anfs/tools/agm/terminal.sh; firefly, anfs-5np6d) ----------------

# A live process for a session's harness (its pid into REPLY), killed at teardown
live() { sleep 300 3>&- & REPLY=$!; LIVE+=("$REPLY"); }

@test "session ls: the sessions agm did not start, their start hook's records and the coordinator's lease, beside the host's; never the dead" {
  harnesses; host; spike_spaces
  LIVE=()
  local R="$XDG_STATE_HOME/anfs/tools/agm/sessions" a b c
  sess mktid12345-aaaa x org=acme space=mkt harness=h1 remote_control=acme-mkt
  # a harness run in a terminal at the space's root: its start hook records it (--pid its process)
  live; a="$REPLY"
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:aaaa1111 "$HOME/.local/bin/agm" hook run start --pid "$a" </dev/null >/dev/null )
  [ -f "$R/h1_aaaa1111" ] || { ls -la "$R" 2>&1; false; }
  # another, whose process ends; one whose pid was reused (another start time): neither is listed, and their records go
  live; b="$REPLY"
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:bbbb2222 "$HOME/.local/bin/agm" hook run start --pid "$b" </dev/null >/dev/null )
  kill "$b"; wait "$b" 2>/dev/null || true
  printf 'h1:dddd4444\t%s\tMon Jan  1 00:00:00 2001\t1\tacme/mkt\t%s\th1\n' "$a" "$SP/acme/spaces/mkt" > "$R/h1_dddd4444"
  # none for a session agm started, one with no --pid, or a subagent
  ( cd "$SP/acme/spaces/mkt" && ANFS_AGM_SESSION_NAME=mktid12345-aaaa "$HOME/.local/bin/agm" hook run start --pid "$a" </dev/null >/dev/null )
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:eeee5555 "$HOME/.local/bin/agm" hook run start </dev/null >/dev/null )
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:aaaa1111/ffff6666 "$HOME/.local/bin/agm" hook run start --pid "$a" </dev/null >/dev/null )
  [ "$(cd "$R" && ls | sort | tr '\n' ' ')" = "h1_aaaa1111 h1_bbbb2222 h1_dddd4444 " ]
  # the root space's coordinator, held by a terminal session the harness's own hook made the holder, with no record
  live; c="$REPLY"
  ( cd "$SP/acme/spaces" && ANFS_ACTOR=h1:cccc3333 "$HOME/.local/bin/agm" coordinator claim --pid "$c" --session cccc3333-full-id --kind h1 </dev/null >/dev/null )
  agm session ls
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [ "$(cut -f1-6 <<< "$output")" = $'acme/mkt/1\tacme/mkt\th1\tsh1\tno\tidle\nh1:aaaa1111\tacme/mkt\th1\tterminal\tno\tunknown\nh1:cccc3333\tacme\th1\tterminal\tyes\tunknown' ] || { echo "$output"; false; }
  [ "$(cd "$R" && ls | tr '\n' ' ')" = "h1_aaaa1111 " ]
  # --json: how it can be joined (attach: the host's only), its process, the host's Remote Control name
  _ANFS_TABLE= agm --json session ls
  [ "$(jq_ "$output" '[.[] | [.session, .attach, .pid, .remote_control_name] | map(tostring) | join(" ")]')" = "[\"acme/mkt/1 true null acme-mkt\",\"h1:aaaa1111 false $a null\",\"h1:cccc3333 false $c null\"]" ] || { echo "$output"; false; }
  # the recorded one takes mkt's coordinator: one row, its coordinator yes
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:aaaa1111 "$HOME/.local/bin/agm" coordinator claim --pid "$a" --session aaaa1111-full-id --kind h1 </dev/null >/dev/null )
  agm session ls --host=terminal
  [ "$(cut -f1,5 <<< "$output")" = $'h1:aaaa1111\tyes\nh1:cccc3333\tyes' ] || { echo "$output"; false; }
  # show: its detail; attach and open refused, said
  agm session show h1:aaaa1111
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$output" == *"Host: terminal"* && "$output" == *"Coordinator: yes"* && "$output" == *"Pid: $a"* ]] || { echo "$output"; false; }
  _ANFS_TABLE= agm --json session show h1:aaaa1111
  [ "$(jq_ "$output" '[.space, .host, .attach, .pid] | map(tostring) | join(" ")')" = "\"acme/mkt terminal false $a\"" ] || { echo "$output"; false; }
  agm session attach h1:aaaa1111
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"h1:aaaa1111 was started outside agm (its process $a): join it where it runs"* ]] || { echo "$stderr"; false; }
  agm session open h1:aaaa1111
  [ "$status" -eq 1 ]
  # its stop takes the record away; its process ended, the lease's holder is no one's either
  ( cd "$SP/acme/spaces/mkt" && ANFS_ACTOR=h1:aaaa1111 "$HOME/.local/bin/agm" hook run stop </dev/null >/dev/null )
  [ ! -e "$R/h1_aaaa1111" ]
  kill "$a" "$c"; wait "$a" "$c" 2>/dev/null || true
  agm session ls
  [ "$(cut -f1 <<< "$output")" = acme/mkt/1 ] || { echo "$output"; false; }
}

@test "session send <space>: to the session that holds its coordinator; none holds it, its outbox, flushed at the idle of the one that takes it" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  sess mktid12345-bbbb x org=acme space=mkt harness=h1
  # none holds it: the space's outbox
  agm session send acme/mkt "first"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"queued"*"not running"* ]] || { echo "$stderr$output"; false; }
  [ "$(yq -p json -oy -r '.text' "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt.jsonl")" = first ]
  [ ! -e "$FX/sessions/mktid12345-aaaa.input" ] && [ ! -e "$FX/sessions/mktid12345-bbbb.input" ]
  # bbbb takes it: what is sent now goes to it
  take mktid12345-bbbb
  agm session send acme/mkt "second"
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"delivered"*"(mktid12345-bbbb)"* ]] || { echo "$stderr$output"; false; }
  [[ "$(cat "$FX/sessions/mktid12345-bbbb.input")" == *$'\nsecond' ]]
  [ ! -e "$FX/sessions/mktid12345-aaaa.input" ]
  # its idle: the space's outbox goes in (its own being empty)
  printf 'mktid12345-bbbb\tidle\t%s\n' "$SP/acme/spaces/mkt" > "$FX/watch"
  agm session watch --space acme/mkt
  [[ "$(cat "$FX/sessions/mktid12345-bbbb.input")" == *$'\nfirst' ]] || { cat "$FX/sessions/mktid12345-bbbb.input"; false; }
  [ ! -e "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt.jsonl" ]
}

@test "coordinator release without --claim, in the session that holds it: released, the session goes on; another session's: refused" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  sess mktid12345-bbbb x org=acme space=mkt harness=h1
  take mktid12345-bbbb
  cd "$SP/acme/spaces/mkt"
  ANFS_AGM_SESSION_NAME=mktid12345-aaaa agm coordinator release
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"not this session (agm:mktid12345-aaaa)"* ]] || { echo "$stderr"; false; }
  grep -q '"state":"working"' "$XDG_STATE_HOME/anfs/leases/mktid12345/coordinator.json"
  ANFS_AGM_SESSION_NAME=mktid12345-bbbb agm coordinator release
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  grep -q '"state":"free"' "$XDG_STATE_HOME/anfs/leases/mktid12345/coordinator.json"
  [ -f "$FX/sessions/mktid12345-bbbb" ]
  kill -0 "$SLEEPER"
  agm session ls
  [ "$(cut -f5 <<< "$output" | sort -u)" = no ]
}

# A daemon of session <name>: forked, its own session (setsid), re-parented to init, as a harness's
# own server is; its pid into the file <pidfile>
daemon() {
  FAKE_BASH=$(command -v bash) ANFS_AGM_SESSION_NAME="$1" perl -e 'use POSIX; my $f = shift; fork and exit; POSIX::setsid(); fork and exit;
    open(my $h, ">", $f); print $h "$$\n"; close $h; open(STDIN, "</dev/null"); open(STDOUT, ">/dev/null"); open(STDERR, ">/dev/null");
    exec $ENV{FAKE_BASH}, "-c", "while :; do sleep 1; done"' "$2" 3>&-
  local i; for i in $(seq 50); do [[ -s "$2" ]] && break; sleep 0.1; done
}

@test "session remove: the host stops it, and what it started that outlived it (a daemon, by ANFS_AGM_SESSION_NAME) ends too; another session's stays" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  daemon mktid12345-aaaa "$T/d1.pid"
  daemon mktid12345-zzzz "$T/d2.pid"
  d1=$(cat "$T/d1.pid") d2=$(cat "$T/d2.pid")
  kill -0 "$d1" && kill -0 "$d2"
  [ "$(ps -o ppid= -p "$d1" | tr -d ' ')" = 1 ]
  # its notes in a job it edited in (presence.sh: agm:<its name>), and another session's
  local P="$XDG_STATE_HOME/anfs/tools/agm/presence"
  mkdir -p "$P/navy"
  printf 'agm:%s\t%s\t/w\n' mktid12345-aaaa "$EPOCHSECONDS" > "$P/navy/agm_mktid12345-aaaa"
  printf 'agm:%s\t%s\t/w\n' mktid12345-zzzz "$EPOCHSECONDS" > "$P/navy/agm_mktid12345-zzzz"
  _AGM_SWEEP_GRACE=2 agm session remove acme/mkt/1 -y
  [ "$status" -eq 0 ]
  [ ! -f "$FX/sessions/mktid12345-aaaa" ]
  [ ! -e "$P/navy/agm_mktid12345-aaaa" ] && [ -f "$P/navy/agm_mktid12345-zzzz" ]
  [[ "$stderr$output" == *"also ended: $d1"* ]]
  # Linux: other users' processes (/proc/<pid>/environ, 0400) and ones gone meanwhile say nothing
  [[ "$stderr" != *"/proc/"* ]] || { echo "$stderr"; false; }
  sleep 0.3
  ! kill -0 "$d1" 2>/dev/null
  kill -0 "$d2"
  kill "$d2"
}

@test "session create --continue: the harness's continue words after its command; none declared: refused (anfs-r161v)" {
  harnesses; host; spike_spaces
  yq -i -p json -o json '(.[] | select(.package == "mine/h1") | .value) |= (from_json | .start = {"continue": ["--resume-last"]} | to_json(0))' "$FX/ppm-list-meta-harness.json"
  cd "$SP/acme/spaces/mkt"
  agm session create h1 --continue --model big-1
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  grep -q -- "-- $T/bin/h1cmd --model big-1 --resume-last$" "$FX/starts"
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  agm session create h2 --continue
  [ "$status" -eq 69 ] || { echo "$status $output$stderr"; false; }
  [[ "$stderr$output" == *"says no way to resume a conversation"* ]]
}

# h1 declares Remote Control (meta.harness.start.remote_control, {name}), and
# its title and help for the ui; it coordinates acme and what is under it
remote_h1() {
  yq -i -p json -o json '(.[] | select(.package == "mine/h1") | .value) |= (from_json |
    .start = {"remote_control": ["--remote-control", "{name}", "-n", "{name}"]} |
    .remote_control = {"title": "Remote Control (use it from your phone)", "help": "Answer in the message box."} | to_json(0))' "$FX/ppm-list-meta-harness.json"
  printf 'id: acmeid1234\nagm: {coordinator: {harness: h1}}\n' > "$SP/acme/spaces/space.yml"
}

@test "the Remote Control name: the space's path lowered, its slashes and every other character not a-z 0-9 one '-'" {
  local p
  for p in "anfs/technical anfs-technical" "anfs/technical/ui anfs-technical-ui" "Roteoh/Clients/ACME roteoh-clients-acme" \
           "lgat/next.v2 lgat-next-v2" "a//b_c/ a-b-c" "anfs anfs"; do
    run "$BASH" -c 'source "$1/distro/lib/anfs/bash.sh" 2>/dev/null; source "$2"; _agm_remote_name "$3"; printf %s "$REPLY"' _ \
      "$REPO" "$PKG/home/.local/lib/anfs/tools/agm/sessions.sh" "${p% *}"
    [ "$output" = "${p#* }" ] || { echo "${p% *}: $output"; false; }
  done
}

@test "session create: Remote Control on for the session taking its space's coordinator, {name} its path as a-b; --no-remote-control off; --remote-control anywhere; none declared: 69; show says it" {
  harnesses; host; spike_spaces; remote_h1
  # at the space's root, the coordinator's harness, none holding it: on, named acme-mkt
  cd "$SP/acme/spaces/mkt"
  agm session create h1
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$stderr$output" == *"Remote Control as acme-mkt"* ]] || { echo "$output$stderr"; false; }
  n=$(the_session)
  [ "$(cat "$FX/sessions/$n")" = "$T/bin/h1cmd --remote-control acme-mkt -n acme-mkt" ]
  grep -qx 'remote_control=acme-mkt' "$FX/sessions/$n.labels"
  _ANFS_TABLE= agm --json session show acme/mkt/1
  [ "$(jq_ "$output" '[.remote_control, .remote_control_name]')" = '[true,"acme-mkt"]' ] || { echo "$output"; false; }
  agm session show acme/mkt/1
  [[ "$output" == *"Remote control: true"*"Remote control name: acme-mkt"* ]] || { echo "$output"; false; }
  # --no-remote-control: off; its words not given, no label, show says so
  rm -f "$FX/sessions/$n"*
  agm session create h1 --no-remote-control
  [ "$status" -eq 0 ]
  n=$(the_session)
  [ "$(cat "$FX/sessions/$n")" = "$T/bin/h1cmd" ]
  [ -z "$(grep remote_control "$FX/sessions/$n.labels")" ]
  _ANFS_TABLE= agm --json session show acme/mkt/1
  [ "$(jq_ "$output" '[.remote_control, .remote_control_name]')" = '[false,null]' ] || { echo "$output"; false; }
  # held by a live session: off by default; --remote-control on, with --model and --continue after it
  rm -f "$FX/sessions/$n"*
  take acmeid1234-hold
  agm session create h1
  [ "$status" -eq 0 ]
  [[ "$(tail -n 1 "$FX/starts")" == *"--label harness=h1 -- $T/bin/h1cmd" ]] || { tail -n 1 "$FX/starts"; false; }
  yq -i -p json -o json '(.[] | select(.package == "mine/h1") | .value) |= (from_json | .start.continue = ["--resume-last"] | to_json(0))' "$FX/ppm-list-meta-harness.json"
  agm session create h1 --remote-control --model big-1 --continue
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  grep -q -- "--label remote_control=acme-mkt -- $T/bin/h1cmd --remote-control acme-mkt -n acme-mkt --model big-1 --resume-last$" "$FX/starts"
  kill "$SLEEPER"; wait "$SLEEPER" 2>/dev/null || true; SLEEPER=""
  # below the space's root: not the coordinator's, off; the root space's (acme): acme
  mkdir -p "$SP/acme/spaces/mkt/sub"
  agm session create h1 --dir "$SP/acme/spaces/mkt/sub"
  [[ "$(tail -n 1 "$FX/starts")" == *"--cwd $SP/acme/spaces/mkt/sub "*"-- $T/bin/h1cmd" ]] || { tail -n 1 "$FX/starts"; false; }
  agm session create h1 --dir "$SP/acme/spaces"
  grep -q -- "--cwd $SP/acme/spaces --label org=acme --label harness=h1 --label remote_control=acme -- $T/bin/h1cmd --remote-control acme -n acme$" "$FX/starts"
  # --shell: the words in the login shell's line; what its start-up says on stderr goes to the
  # session's start log, the harness's command gets the screen back (anfs-ecylx)
  SHELL=/bin/sh agm session create h1 --shell --remote-control --dir "$SP/acme/spaces/mkt/sub"
  grep -q -- " /bin/sh -lic exec 2>&1; 'h1cmd' '--remote-control' 'acme-mkt' '-n' 'acme-mkt'$" "$FX/starts" || { cat "$FX/starts"; false; }
  n=$(ls -t "$FX"/sessions/*.argv | head -n 1); n="${n##*/}"; n="${n%.argv}"
  printf 'echo "an rc warning" >&2\n' > "$HOME/.profile"
  printf '#!/bin/sh\necho "harness: $*"; echo "harness stderr" >&2\n' > "$T/bin/h1cmd"
  local -a argv=(); mapfile -t argv < "$FX/sessions/$n.argv"
  run --separate-stderr env ENV= HOME="$HOME" PATH="$PATH" "${argv[@]}" </dev/null
  [ "$output" = "harness: --remote-control acme-mkt -n acme-mkt"$'\n'"harness stderr" ] || { echo "$output"; false; }
  [ -z "$stderr" ] || { echo "$stderr"; false; }
  grep -qx "an rc warning" "$XDG_STATE_HOME/anfs/tools/agm/starts/$n.log"
  printf '#!/bin/sh\n' > "$T/bin/h1cmd"; rm -f "$HOME/.profile"
  # another harness coordinates: off; -n says so
  printf 'id: mktid12345\nagm: {coordinator: {harness: h2}}\n' > "$SP/acme/spaces/mkt/space.yml"
  agm session create -n h1
  [[ "$output" == *"remote   off"* ]] || { echo "$output"; false; }
  printf 'id: mktid12345\n' > "$SP/acme/spaces/mkt/space.yml"
  agm session create -n h1
  [[ "$output" == *"remote   Remote Control as acme-mkt: it takes acme/mkt's coordinator (--no-remote-control: off)"* ]] || { echo "$output"; false; }
  # a harness that declares none: --remote-control 69, nothing started; both flags: 64
  printf '#!/bin/sh\n' > "$T/bin/h2cmd"; chmod +x "$T/bin/h2cmd"
  local before; before=$(wc -l < "$FX/starts")
  agm session create h2 --remote-control
  [ "$status" -eq 69 ] && [[ "$stderr" == *"says no way to turn on Remote Control"* ]] || { echo "$status $stderr"; false; }
  agm session create h1 --remote-control --no-remote-control
  [ "$status" -eq 64 ]
  [ "$(wc -l < "$FX/starts")" = "$before" ]
}

@test "harness check --space: whether it declares Remote Control, on by default there (it would take the coordinator), its name, title and help; coordinator show gives the name" {
  harnesses; host; spike_spaces; remote_h1
  touch "$FX/signed-in"; export FX
  _ANFS_TABLE= agm --json harness check --space acme/mkt
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq_ "$output" '[.[] | [.harness, .remote_control, .remote_control_default, .remote_control_name]]')" = '[["h1",true,true,"acme-mkt"],["h2",false,false,null],["h3",false,false,null]]' ] || { echo "$output"; false; }
  [ "$(jq_ "$output" '[.[0].remote_control_title, .[0].remote_control_help]')" = '["Remote Control (use it from your phone)","Answer in the message box."]' ]
  # held: not on by default; no space: never
  take acmeid1234-hold
  _ANFS_TABLE= agm --json harness check h1 --space acme/mkt
  [ "$(jq_ "$output" '[.[0].remote_control, .[0].remote_control_default]')" = '[true,false]' ] || { echo "$output"; false; }
  kill "$SLEEPER"; wait "$SLEEPER" 2>/dev/null || true; SLEEPER=""
  ( cd "$T" && _ANFS_TABLE= "$HOME/.local/bin/agm" --json harness check h1 </dev/null ) > "$T/out"
  [ "$(jq_ "$(cat "$T/out")" '[.[0].remote_control, .[0].remote_control_default, .[0].remote_control_name]')" = '[true,false,null]' ]
  _ANFS_TABLE= agm --json coordinator show acme/mkt
  [ "$(jq_ "$output" '.remote_control_name')" = '"acme-mkt"' ]
}

@test "session create -n, session remove -n: the host's start and stop, the processes it would end; nothing started, stopped or signalled" {
  harnesses; host; spike_spaces
  cd "$SP/acme/spaces/mkt"
  local before; before=$(tree)
  agm session create -n h1
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$output" == "Plan for agm session create h1 in acme/mkt; nothing is changed (-n):"* ]]
  [[ "$output" == *"start    session mktid12345-"*" on sh1"* ]]
  [[ "$output" == *"labels   org=acme, space=mkt, harness=h1"* ]]
  [[ "$output" == *"command  $T/bin/h1cmd"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ ! -e "$FX/starts" ]
  [ -z "$(ls "$FX/sessions")" ]
  [ "$(tree)" = "$before" ]
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  daemon mktid12345-aaaa "$T/d1.pid"
  d1=$(cat "$T/d1.pid")
  agm session remove -n acme/mkt/1
  [ "$status" -eq 0 ]
  # the plan shape: a row for the session, one under it for each process it would end
  [[ "$output" == *"THING"*"CHANGE"*"STATUS"*"DETAIL"* ]] || { echo "$output"; false; }
  [[ "$output" == *"acme/mkt/1"*"remove"*"plan"*"mktid12345-aaaa on sh1 (the host's stop)"* ]]
  [[ "$output" == *"  pid $d1"*"remove"*"plan"*"ANFS_AGM_SESSION_NAME=mktid12345-aaaa"* ]]
  [[ "$output" == *"Would stop session acme/mkt/1; nothing is changed (-n)"* ]]
  [[ "$output" == *"next: agm session remove acme/mkt/1" ]]
  [ -f "$FX/sessions/mktid12345-aaaa" ]
  kill -0 "$d1"
  # no -y, no terminal: the plan, then the question (77)
  agm session remove acme/mkt/1
  [ "$status" -eq 77 ]
  [[ "$output" == *"  pid $d1"*"remove"*"plan"* ]]
  [ -f "$FX/sessions/mktid12345-aaaa" ]
  kill -0 "$d1"
  kill "$d1"
}

@test "session watch: a session that ended takes what it left running with it" {
  harnesses; host; spike_spaces
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  daemon mktid12345-aaaa "$T/d1.pid"
  d1=$(cat "$T/d1.pid")
  printf 'mktid12345-aaaa\texited\t%s\n' "$SP/acme/spaces/mkt" > "$FX/watch"
  _AGM_SWEEP_GRACE=2 agm session watch --space acme/mkt
  [[ "$stderr$output" == *"swept"*"$d1"* ]]
  sleep 0.3
  ! kill -0 "$d1" 2>/dev/null
}

@test "session watch: one a machine; a live watch's pid refuses another (75), a dead one's is taken over" {
  harnesses; host; spike_spaces
  mkdir -p "$XDG_STATE_HOME/anfs/tools/agm"
  bash -c 'sleep 30; :' "agm session watch" </dev/null >/dev/null 2>&1 &
  w=$!
  echo "$w" > "$XDG_STATE_HOME/anfs/tools/agm/watch.pid"
  : > "$FX/watch"
  agm session watch
  kill "$w"
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"already runs (pid $w"* ]]
  wait "$w" 2>/dev/null || true
  agm session watch
  [ "$status" -eq 1 ]
  [ ! -f "$XDG_STATE_HOME/anfs/tools/agm/watch.pid" ]
}

@test "__watch (the service's program, anfs-1e99h Q8): agm session watch again after each end, after its delays; never ends of itself" {
  harnesses; host; spike_spaces
  : > "$FX/watch"
  run --separate-stderr timeout 5 env _AGM_WATCH_BACKOFF="0 1" "$HOME/.local/bin/agm" __watch </dev/null
  [ "$status" -eq 124 ] || { echo "$status $stderr"; false; }
  [ "$(grep -c '^watch' "$FX/watches")" -ge 2 ] || { cat "$FX/watches"; false; }
  [[ "$stderr" == *"agm __watch: agm session watch ended (1) after "*"s; again in 0s"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"; again in 1s"* ]] || { echo "$stderr"; false; }
}

# anfs/nats's kv.sh linked into <home> as ppm links it (<home>/.local/lib/anfs.d/nats)
bus_in() { mkdir -p "$1/.local/lib/anfs.d" && ln -sfn "$PKG/../nats/home/.local/lib/anfs.d/nats" "$1/.local/lib/anfs.d/nats"; }

@test "__watch without the bus (anfs-922ps): agm __mirror not started, said once; started when the bus is installed; by hand still 69" {
  harnesses; host; spike_spaces
  : > "$FX/watch"
  local later
  ( sleep 2; bus_in "$HOME" ) >/dev/null 2>&1 3>&- &
  later=$!
  run --separate-stderr timeout 5 env _AGM_WATCH_BACKOFF="0 1" "$HOME/.local/bin/agm" __watch </dev/null
  wait "$later"
  [ "$status" -eq 124 ] || { echo "$status $stderr"; false; }
  [ "$(grep -c 'agm __watch: agm __mirror waits: the bus (anfs/nats) is not installed here' <<< "$output")" -eq 1 ] || { echo "$output"; false; }
  [ "$(grep -c 'agm __watch: agm __mirror starts' <<< "$output")" -eq 1 ] || { echo "$output"; false; }
  # __mirror ran only once the bus was there (no NATS set up here: it ends, 69)
  [[ "$stderr" == *"agm __watch: agm __mirror ended (69)"* ]] || { echo "$stderr"; false; }
  [[ "${output%%starts*}" == *waits* ]] || { echo "$output"; false; }
  rm -f "$HOME/.local/lib/anfs.d/nats"
  agm __mirror
  [ "$status" -eq 69 ] && [[ "$stderr" == *"the bus (anfs/nats) is not installed here"* ]] || { echo "$status $stderr"; false; }
}

@test "__watch: the bus installed under the package root only (anfs-922ps): agm __mirror started, never waits" {
  harnesses; host; spike_spaces
  : > "$FX/watch"
  bus_in "$T/root"
  run --separate-stderr timeout 3 env ANFS_PACKAGE_ROOT="$T/root" _AGM_WATCH_BACKOFF="0 1" "$HOME/.local/bin/agm" __watch </dev/null
  [ "$status" -eq 124 ] || { echo "$status $stderr"; false; }
  [[ "$output" != *waits* ]] || { echo "$output"; false; }
  [[ "$stderr" == *"agm __watch: agm __mirror ended (69)"* ]] || { echo "$stderr"; false; }
  # by hand, kv.sh is the root's: past the lookup, to NATS not being set up here
  run --separate-stderr env ANFS_PACKAGE_ROOT="$T/root" "$HOME/.local/bin/agm" __mirror </dev/null
  [ "$status" -eq 69 ] && [[ "$stderr" != *"not installed here"* ]] || { echo "$status $stderr"; false; }
}


# --- a person with no terminal (rugby, anfs-0pksx): harness check and login, session open, send --typed

# h1's adapter says whether it is signed in ($FX/signed-in), and its package a sign-in
signing() {
  cat > "$HOME/.local/lib/agm.d/h1/adapter" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "auth check") if [[ -f "$FX/signed-in" ]]; then echo "Harness One is signed in"; else echo "Harness One is not signed in"; exit 1; fi ;;
  *) exit 69 ;;
esac
STUB
  yq -p json -o json -I0 '(.[] | select(.package == "mine/h1") | .value) |= (from_json | .login = ["auth", "login"] | .priority = 20 | to_json(0))' \
    "$FX/ppm-list-meta-harness.json" > "$FX/h.json" && mv "$FX/h.json" "$FX/ppm-list-meta-harness.json"
}

# A desktop: uname says Darwin, open records what it was asked to open (never the real one)
desktop() {
  printf '#!/bin/sh\necho Darwin\n' > "$T/bin/uname"
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/opens"\n' "$FX" > "$T/bin/open"
  chmod +x "$T/bin/uname" "$T/bin/open"
  [ "$(command -v open)" = "$T/bin/open" ]
}

@test "harness check: ready, signed-out (with its login), missing, not-installed, by priority; no host: no-host" {
  harnesses; signing
  export FX
  agm harness check
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$(cut -f1,2 <<< "$output")" == *"h1"$'\t'"no-host"* ]] || { echo "$output"; false; }
  host
  _ANFS_TABLE= agm --json harness check
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq_ "$output" '[.[] | [.harness, .status, .ready, .login, .fix]]')" = '[["h1","signed-out",false,true,"agm harness login h1"],["h2","missing",false,false,"ppm install -r mine/h2"],["h3","not-installed",false,false,"ppm install mine/h3"]]' ] || { echo "$output"; false; }
  [ "$(jr "$output" '.[0].detail')" = "Harness One is not signed in: sign in, then try again" ]
  touch "$FX/signed-in"
  _ANFS_TABLE= agm --json harness check h1
  [ "$(jq_ "$output" '[.[] | [.harness, .status, .ready, .detail]]')" = '[["h1","ready",true,"Harness One is signed in"]]' ]
  agm harness check nope
  [ "$status" -ne 0 ] && [[ "$stderr" == *"no harness nope"* ]]
}

@test "harness login: its sign-in in a terminal window; -n opens nothing; a harness with none: 69" {
  harnesses; signing; desktop
  agm harness login h1 -n
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$output$stderr" == *"a terminal window running $T/bin/h1cmd auth login"* ]] || { echo "$output$stderr"; false; }
  [ ! -e "$FX/opens" ]
  agm harness login h1 -y
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  f="$XDG_STATE_HOME/anfs/tools/agm/windows/harness-h1.command"
  [ "$(cat "$FX/opens")" = "-a Terminal $f" ]
  [ -x "$f" ] && grep -qxF "$T/bin/h1cmd auth login" "$f"
  [ "$(stat -f %Lp "$f" 2>/dev/null || stat -c %a "$f")" = 700 ]
  agm harness login h2
  [ "$status" -eq 69 ]
}

@test "session open: agm session attach in a terminal window, by friendly name; none: 1" {
  harnesses; host; spike_spaces; desktop
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  agm session open acme/mkt/1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  f="$XDG_STATE_HOME/anfs/tools/agm/windows/session-mktid12345-aaaa.command"
  [ "$(cat "$FX/opens")" = "-a Terminal $f" ]
  grep -q "session attach mktid12345-aaaa$" "$f"
  agm session open acme/mkt/9
  [ "$status" -eq 1 ]
}

@test "session send --typed: the person's words as typed, no sender's line, recorded typed; queued typed; an agent's refused (77)" {
  harnesses; host; spike_spaces
  unset ANFS_EVENT_LOG
  sess mktid12345-aaaa x org=acme space=mkt harness=h1
  agm session send --typed acme/mkt/1 "please read the brief"
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(cat "$FX/sessions/mktid12345-aaaa.input")" = "please read the brief" ]
  ev=$(cat "$XDG_STATE_HOME"/anfs/events/mktid12345/*.jsonl)
  [ "$(jq_ "$ev" '[.data.text, .data.typed]')" = '["please read the brief","true"]' ]
  touch "$FX/sessions/mktid12345-aaaa.busy"
  agm session send --typed acme/mkt/1 "and then"
  [ "$(yq -p json -oy -r '.typed' "$XDG_STATE_HOME/anfs/tools/agm/outbox/acme%mkt%1.jsonl")" = true ]
  ANFS_ACTOR=h1:abcd1234 agm session send --typed acme/mkt/1 "as the person"
  [ "$status" -eq 77 ]
}
