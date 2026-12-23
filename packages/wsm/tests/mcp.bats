#!/usr/bin/env bats
# mcp: in space.yml: the servers handed to each harness adapter that has an mcp script
# (~/.local/lib/wsm.d/<package>/mcp). The adapter is a stub that records what it was given and
# says it wrote a file. Run: bats packages/wsm/tests/mcp.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  mkdir -p "$HOME/.local/lib/wsm.d/stub"
  cat > "$HOME/.local/lib/wsm.d/stub/mcp" <<'STUB'
#!/usr/bin/env bash
[ "$1" = sync ] || exit 64
cat > "$HOME/mcp.$2.in" || exit 1
printf '%s\n' "$3" > "$HOME/mcp.$2.dir" || exit 1
echo .mcp.json
STUB
  chmod +x "$HOME/.local/lib/wsm.d/stub/mcp"
}

@test "install: hands the valid servers to the adapter, warns of the rest" {
  space_def acme tech <<'EOF'
id: mcpspace01
mcp:
  - name: grafana
    command: [bash, -c, 'exec mcp-grafana']
  - name: glitchtip
    url: http://localhost:8000/mcp
    headers: [mcp-headers, org=x]
  - name: Bad Name
    command: [x]
  - name: both
    command: [x]
    url: http://x
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"mcp: left out"*"Bad Name, both"* ]]
  [[ "$output" == *"MCP servers: 2 declared"* ]]
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace01.in")" = '["grafana","glitchtip"]' ]
  [ "$(yq -p json -o json -r '.[1].headers | join(" ")' "$HOME/mcp.mcpspace01.in")" = "mcp-headers org=x" ]
  [ "$(cat "$HOME/mcp.mcpspace01.dir")" = "$HOME/spaces/acme/tech" ]
}

@test "install: a space without mcp: hands an empty list (its servers taken out); remove does too" {
  space_def acme tech <<<'id: mcpspace02'
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace02.in")" = '[]' ]
  [[ "$output" != *"MCP servers"* ]]
  space_def acme tech <<'EOF'
id: mcpspace02
mcp: [{name: g, command: [g]}]
EOF
  wsm install acme/tech
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace02.in")" = '["g"]' ]
  run wsm remove -y acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace02.in")" = '[]' ]
}

@test "install: a space with no id gets none, said; an adapter's failure fails the install" {
  NOID=1 space_def acme tech <<<'mcp: [{name: g, command: [g]}]'
  run wsm install acme/tech
  [[ "$output" == *"the space has no id"* ]]
  space_def acme tech <<'EOF'
id: mcpspace04
mcp: [{name: g, command: [g]}]
EOF
  printf '#!/bin/sh\ncat >/dev/null; exit 1\n' > "$HOME/.local/lib/wsm.d/stub/mcp"
  run wsm install acme/tech
  [ "$status" -ne 0 ]
  [[ "$output" == *"MCP servers: "*"refused them"* ]]
}

@test "install: a space.yml of two documents (id: above a ---) hands one list, and says so (anfs-jk1v0)" {
  space_def acme tech <<'EOF'
id: mcpspace05
---
skills: []
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"is 2 YAML documents"*"take the --- out"* ]]
  [ "$(cat "$HOME/mcp.mcpspace05.in")" = '[]' ]
  space_def acme tech <<'EOF'
id: mcpspace05
---
mcp: [{name: g, command: [g]}]
EOF
  run wsm mcp sync acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace05.in")" = '[{"name":"g","command":["g"]}]' ]
}

@test "install -n: says how many, hands nothing" {
  space_def acme tech <<'EOF'
id: mcpspace03
mcp: [{name: g, command: [g]}]
EOF
  run wsm install -n acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"would declare 1 MCP server(s)"* ]]
  [ ! -e "$HOME/mcp.mcpspace03.in" ]
}

@test "mcp ls: each installed space's servers (SERVER SPACE KIND), --json the entry; mcp sync hands them again" {
  space_def acme tech <<'EOF2'
id: mcpspace01
mcp:
  - name: grafana
    command: [bash, -c, 'exec mcp-grafana']
  - name: glitchtip
    url: http://localhost:8000/mcp
EOF2
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  rm -f "$HOME/mcp.mcpspace01.in"
  ANFS_TABLE=tsv run wsm mcp ls
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/tech/grafana\tacme/tech\tstdio\nacme/tech/glitchtip\tacme/tech\thttp' ]
  run wsm mcp ls acme/tech --json
  [ "$(yq -p json -o json -I0 '[.[0].entry.command, .[1].entry.url, .[0].dir]' <<< "$output")" = "[[\"bash\",\"-c\",\"exec mcp-grafana\"],\"http://localhost:8000/mcp\",\"$HOME/spaces/acme/tech\"]" ]
  run wsm mcp sync -n
  [ "$status" -eq 0 ]
  [ ! -f "$HOME/mcp.mcpspace01.in" ]
  run wsm mcp sync
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace01.in")" = '["grafana","glitchtip"]' ]
}
