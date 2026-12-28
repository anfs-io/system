#!/usr/bin/env bats
# container.yml plugins: (lib/anfs/tools/pcm/plugins.sh, anfs-skck T005): every installed package whose
# package.yml meta: declares the path has its directory mounted read-only at
# /plugins/<source>/<package>, listed in ANFS_<FIRST>_PLUGINS; validate errors on a declared
# directory that does not exist; show says them. ppm and podman are stubbed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/plugins.bats

load helper

setup() {
  pcm_setup
  add_source a
  add_source b
  mkdir -p "$T/src/b/packages/board/ui" "$T/src/a/packages/hello/web" "$T/src/a/packages/gone"
  define "$T/src/a/containers" ui
  printf 'version: 0.1.0\nplugins: ui.plugin\n' > "$T/src/a/containers/ui/container.yml"
  define "$T/src/a/containers" plain
  printf 'version: 0.1.0\n' > "$T/src/a/containers/plain/container.yml"
  ANFS_PCM_ATTACHED_SERVICES=""
  _PCM_TOOLKIT_OS=macos
  R=$(cd -P "$T" && pwd)   # the directories as mounted: links followed (macOS's /var)
  # installed: b/board (ui), a/hello (web); not installed: a/gone
  PPM_JSON='[{"package":"b/board","status":"outdated","value":"ui"},
             {"package":"a/hello","status":"installed","value":"web/"},
             {"package":"a/gone","status":null,"value":"ui"}]'
}

ppm() {
  echo "$*" >> "$T/ppm.calls"
  [[ "$*" != "list --meta ui.plugin --json" ]] || echo "$PPM_JSON"
}

override() { yq "$1" "$(override_file "a/$2")"; }

@test "up's override: each installed plugin mounted read-only, the variable lists them" {
  load_sources
  compose_flags a/ui
  [ "$(override '.services.app.volumes | length' ui)" = 2 ]
  [ "$(override '.services.app.volumes[0]' ui)" = "$R/src/b/packages/board/ui:/plugins/b/board:ro" ]
  [ "$(override '.services.app.volumes[1]' ui)" = "$R/src/a/packages/hello/web:/plugins/a/hello:ro" ]
  [ "$(override '.services.app.environment._ANFS_UI_PLUGINS' ui)" = "/plugins/b/board:/plugins/a/hello" ]
}

@test "one environment block with the toolkit's" {
  printf 'version: 0.1.0\nplugins: ui.plugin\ntoolkit: write\n' > "$T/src/a/containers/ui/container.yml"
  mkdir -p "$ANFS_STATE_HOME/rpc"
  load_sources
  compose_flags a/ui
  [ "$(grep -c 'environment:' "$(override_file a/ui)")" = 1 ]
  [ "$(override '.services.app.environment.ANFS_RPC_URL' ui)" = "tcp://host.containers.internal:47100" ]
  [ "$(override '.services.app.environment._ANFS_UI_PLUGINS' ui)" = "/plugins/b/board:/plugins/a/hello" ]
}

@test "none installed: the variable is empty, nothing mounted; no plugins: key, no ppm" {
  PPM_JSON='[]'
  load_sources
  compose_flags a/ui
  [ "$(override '.services.app.environment._ANFS_UI_PLUGINS' ui)" = "" ]
  [ "$(override '.services.app.volumes' ui)" = null ]
  : > "$T/ppm.calls"
  compose_flags a/plain
  [ "$(override '.services.app.environment' plain)" = null ]
  [ ! -s "$T/ppm.calls" ]
}

@test "a directory that is missing, outside the package or under home/ is never mounted" {
  PPM_JSON='[{"package":"b/board","status":"installed","value":"nope"},
             {"package":"a/hello","status":"installed","value":"../../../etc"},
             {"package":"a/gone","status":"installed","value":"home/.x"}]'
  load_sources
  compose_flags a/ui
  [ "$(override '.services.app.volumes' ui)" = null ]
  [ "$(override '.services.app.environment._ANFS_UI_PLUGINS' ui)" = "" ]
}

@test "validate: plugins: is a meta path; a declared directory must exist" {
  load_sources
  run validate_services a/ui
  [ "$status" -eq 0 ]
  PPM_JSON='[{"package":"b/board","status":"installed","value":"nope"},
             {"package":"a/hello","status":"installed","value":"/etc"}]'
  run validate_services a/ui
  [ "$status" -ne 0 ]
  [[ "$output" == *"plugin b/board: meta.ui.plugin names nope, which b/board does not have"* ]]
  [[ "$output" == *"plugin a/hello: meta.ui.plugin '/etc' is a directory inside the package"* ]]
  printf 'version: 0.1.0\nplugins: "ui plugin"\n' > "$T/src/a/containers/ui/container.yml"
  run validate_services a/ui
  [[ "$output" == *"plugins 'ui plugin' is a path under package.yml's meta:"* ]]
}

@test "show: the plugins and their directories" {
  load_sources
  run cmd_show ui
  [[ "$output" == *$'\nPlugins:\n  - b/board  ('"$R"$'/src/b/packages/board/ui)\n  - a/hello  ('"$R"'/src/a/packages/hello/web)'* ]]
}
