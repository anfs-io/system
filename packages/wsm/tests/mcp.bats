#!/usr/bin/env bats
# agm.mcp in space.yml (agm's block, anfs-98gdy): the servers wsm hands to each harness adapter
# that has an mcp script (~/.local/lib/wsm.d/<package>/mcp), as agm mcp list gives them (this
# checkout's agm, on PATH with this checkout's wsm, which it asks); none when agm is not here. The
# adapter is a stub that records what it was given and says it wrote a file.
# Run: bats packages/wsm/tests/mcp.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/wsm.d/stub"
  ln -s "$BATS_TEST_DIRNAME/../../agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$WSM" "$HOME/.local/bin/wsm"
  export PATH="$HOME/.local/bin:$PATH"
  cat > "$HOME/.local/lib/wsm.d/stub/mcp" <<'STUB'
#!/usr/bin/env bash
[ "$1" = sync ] || exit 64
cat > "$HOME/mcp.$2.in" || exit 1
printf '%s\n' "$3" > "$HOME/mcp.$2.dir" || exit 1
echo .mcp.json
STUB
  chmod +x "$HOME/.local/lib/wsm.d/stub/mcp"
}

@test "install: hands the valid servers to the adapter, warns of the rest (agm's)" {
  space_def acme tech <<'EOF'
id: mcpspace01
agm:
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
  [[ "$output" == *"agm.mcp: left out"*"Bad Name, both"* ]] || { echo "$output"; false; }
  [[ "$output" == *"MCP servers: 2 declared"* ]]
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace01.in")" = '["grafana","glitchtip"]' ]
  [ "$(yq -p json -o json -r '.[1].headers | join(" ")' "$HOME/mcp.mcpspace01.in")" = "mcp-headers org=x" ]
  [ "$(cat "$HOME/mcp.mcpspace01.dir")" = "$ORGS/acme/spaces/tech" ]
}

@test "install: under a package root the adapter is the root's (3b5848eb)" {
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.local/lib"
  mv "$HOME/.local/lib/wsm.d" "$ANFS_PACKAGE_ROOT/.local/lib/wsm.d"
  space_def acme tech <<'EOF'
id: mcpspace07
agm: {mcp: [{name: g, command: [g]}]}
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace07.in")" = '["g"]' ]
}

@test "install: a space without agm.mcp hands an empty list (its servers taken out); remove does too" {
  space_def acme tech <<<'id: mcpspace02'
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace02.in")" = '[]' ]
  [[ "$output" != *"MCP servers"* ]]
  space_def acme tech <<'EOF'
id: mcpspace02
agm: {mcp: [{name: g, command: [g]}]}
EOF
  wsm install acme/tech
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace02.in")" = '["g"]' ]
  run wsm remove -y acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace02.in")" = '[]' ]
}

@test "install: no agm here, no servers: an empty list, nothing said" {
  rm "$HOME/.local/bin/agm"
  space_def acme tech <<'EOF'
id: mcpspace06
agm: {mcp: [{name: g, command: [g]}]}
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace06.in")" = '[]' ]
  [[ "$output" != *"MCP servers"* ]]
}

@test "install: a space with no id gets none, said; an adapter's failure fails the install" {
  NOID=1 space_def acme tech <<<'agm: {mcp: [{name: g, command: [g]}]}'
  run wsm install acme/tech
  [[ "$output" == *"agm.mcp: the space has no id"* ]] || { echo "$output"; false; }
  space_def acme tech <<'EOF'
id: mcpspace04
agm: {mcp: [{name: g, command: [g]}]}
EOF
  printf '#!/bin/sh\ncat >/dev/null; exit 1\n' > "$HOME/.local/lib/wsm.d/stub/mcp"
  run wsm install acme/tech
  [ "$status" -ne 0 ]
  [[ "$output" == *"MCP servers: "*"refused them"* ]]
}

@test "a space.yml of two documents (id: above a ---) hands one list (anfs-jk1v0)" {
  space_def acme tech <<'EOF'
id: mcpspace05
---
psm: {skills: []}
EOF
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace05.in")" = '[]' ]
  space_def acme tech <<'EOF'
id: mcpspace05
---
agm: {mcp: [{name: g, command: [g]}]}
EOF
  run wsm mcp apply acme/tech
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/mcp.mcpspace05.in")" = '[{"name":"g","command":["g"]}]' ]
}

@test "install -n: says how many, hands nothing; a space not installed yet too" {
  space_def acme web <<<$'id: mcpspace04\nagm: {mcp: [{name: g, command: [g]}]}'
  run wsm install -n acme/web
  [ "$status" -eq 0 ]
  [[ "$output" == *"would declare 1 MCP server(s)"* ]]
  [ ! -e "$HOME/mcp.mcpspace04.in" ]
  space_def acme tech <<<'id: mcpspace03'
  wsm install acme/tech >/dev/null
  rm "$HOME/mcp.mcpspace03.in"
  space_def acme tech <<'EOF'
id: mcpspace03
agm: {mcp: [{name: g, command: [g]}]}
EOF
  run wsm install -n acme/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"would declare 1 MCP server(s)"* ]]
  [ ! -e "$HOME/mcp.mcpspace03.in" ]
}

@test "mcp sync hands each installed space's servers again (-n nothing); mcp ls is gone (agm mcp list)" {
  space_def acme tech <<'EOF2'
id: mcpspace01
agm:
  mcp:
    - name: grafana
      command: [bash, -c, 'exec mcp-grafana']
    - name: glitchtip
      url: http://localhost:8000/mcp
EOF2
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  rm -f "$HOME/mcp.mcpspace01.in"
  run wsm mcp apply -n
  [ "$status" -eq 0 ]
  [ ! -f "$HOME/mcp.mcpspace01.in" ]
  run wsm mcp apply
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '[.[].name]' "$HOME/mcp.mcpspace01.in")" = '["grafana","glitchtip"]' ]
  run wsm mcp ls
  [ "$status" -eq 64 ]
}
