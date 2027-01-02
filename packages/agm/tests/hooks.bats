#!/usr/bin/env bats
# agm's lifecycle hooks (anfs-1msga, "Lifecycle hooks, declared in space.yml"): agm hook
# list|show|run, the cascade (the machine's defaults and overrides, the organisation, the space),
# the runner's actions and its checks (a run's grant, the event's limit and time), before-edit as
# the guard, and agm installation validate's rows for an event a harness cannot run. A temp HOME, a
# stub wsm (as guard.bats); agm itself is the anfs tool a run calls.
#   bats packages/agm/tests/hooks.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AGM_AGENT_DIR

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  PKG="$REPO/packages/agm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!ANFS_AGM_@}" "${!ANFS_ANFSD_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_SCOPE
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$REPO/distro/lib/anfs" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 _ANFS_TABLE=tsv FX="$T/fx"
  export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
  printf '[user]\n  name = t\n  email = t@t\n[init]\n  defaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs/tools/agm" "$FX" "$T/bin" "$HOME/spaces"
  ln -s "$PKG/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKG/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$PKG/home/.config/anfs/tools/agm/agm.env" "$HOME/.config/anfs/tools/agm/agm.env"
  cat > "$T/bin/wsm" <<STUB
#!/usr/bin/env bash
case "\$*" in
  "ls --space all --json --columns space,id,dir,file,parent,sections,sources") "$BATS_TEST_DIRNAME/ls-sections" "$FX/ls.json" ;;
  "repo ls --space all --json") cat "$FX/repos.json" 2>/dev/null || echo '[]' ;;
  *) echo '[]' ;;
esac
STUB
  chmod +x "$T/bin/wsm"
  ln -s "$PKG/home/.local/bin/agm" "$T/bin/agm"
  # nothing of this machine's: bash and yq linked in beside the stubs, then the system's directories
  ln -s "$(command -v bash)" "$T/bin/bash"; ln -s "$(command -v yq)" "$T/bin/yq"
  export PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  S="$HOME/spaces"
}

agm() { run --separate-stderr "$HOME/.local/bin/agm" "$@" </dev/null; }
jr() { yq -p json -r "$2" <<< "$1"; }

# A git repo at <dir> on main with one commit
repo() { mkdir -p "$1" && git -C "$1" init -q && git -C "$1" commit -q --allow-empty -m one; }

# space <name> <space.yml text>: an installed space at ~/spaces/<name> (its space.yml there)
space() {
  mkdir -p "$S/$1"
  printf '%b' "${2:-}" > "$S/$1/space.yml"
  printf '%s\t%s\t%s\n' "$1" "$S/$1" "$S/$1/space.yml" >> "$FX/spaces.tsv"
}
# A space not installed here: only its space.yml (a source's)
away() {
  mkdir -p "$T/src/$1"
  printf '%b' "${2:-}" > "$T/src/$1/space.yml"
  printf '%s\t-\t%s\n' "$1" "$T/src/$1/space.yml" >> "$FX/spaces.tsv"
}
# repository <space> <name> [<dir>]: a repo of the space, cloned at <dir> (default the space's
# <name>); "-": not cloned here
repository() {
  local d="${3:-$S/$1/$2}"
  [[ "$d" == - || -d "$d" ]] || repo "$d"
  printf '%s\t%s\t%s\t%s\t%s\n' "$1/$2" "$1" "$2" "$d" "${4:--}" >> "$FX/repos.tsv"
}
# The stub's JSON from the lines written
fixtures() {
  yq -n -o json -I0 '[]' > "$FX/ls.json"
  [[ ! -f "$FX/spaces.tsv" ]] || while IFS=$'\t' read -r s d f; do
    S_="$s" D_="$d" F_="$f" yq -i -p json -o json -I0 '. += [{"space": strenv(S_), "dir": (strenv(D_) | select(. != "-") // null), "file": strenv(F_)}]' "$FX/ls.json"
  done < "$FX/spaces.tsv"
  yq -n -o json -I0 '[]' > "$FX/repos.json"
  [[ ! -f "$FX/repos.tsv" ]] || while IFS=$'\t' read -r id s n d sd; do
    I_="$id" S_="$s" N_="$n" D_="$d" SD_="$sd" yq -i -p json -o json -I0 '. += [{"repository": strenv(I_), "space": strenv(S_), "name": strenv(N_), "dir": (strenv(D_) | select(. != "-") // null), "source_dir": (strenv(SD_) | select(. != "-") // null)}]' "$FX/repos.json"
  done < "$FX/repos.tsv"
}


acme() {
  space acme 'dsm: {stores: {docs: docs}}\nagm:\n  hooks:\n    start: {read: [NOTES.md], limit: 8k}\n    idle: {deliver: wake}\n    before-edit: {guard: block}\n'
  repository acme app
  space acme/web 'agm:\n  hooks:\n    start: {read: [README.md, {run: agm guard ls}], limit: 2k}\n    waiting: {notify: person}\n'
  repository acme/web site
  printf 'acme notes\n' > "$S/acme/NOTES.md"
  printf 'the web space\n' > "$S/acme/web/README.md"
  fixtures
}

@test "hook show: each value's layer, the machine's default and override beside the spaces'" {
  acme
  printf 'stop: {run: [agm guard ls]}\nstart: {limit: 4k}\n' > "$HOME/.config/anfs/tools/agm/hooks.yml"
  printf 'waiting: off\n' > "$HOME/.config/anfs/tools/agm/hooks.override.yml"
  agm hook show acme/web
  [ "$status" -eq 0 ]
  echo "$output" > "$T/show"
  [[ "$output" == *"limit: 2k  # acme/web"* ]] || { echo "$output"; false; }
  [[ "$output" == *"read:  # acme/web"$'\n'"    - README.md"* ]]
  [[ "$output" == *"deliver:  # acme"$'\n'"    - wake"* ]]
  [[ "$output" == *"guard:"*"level: block  # acme"* ]]
  [[ "$output" == *"run:  # machine default (hooks.yml)"$'\n'"    - \"agm guard ls\""* ]]
  [[ "$output" == *'waiting: "off"  # machine override (hooks.override.yml)'* ]]
  agm --json hook show acme/web
  [ "$(jr "$output" '.provenance[".start.limit"] + " " + .provenance[".idle.deliver"] + " " + .provenance[".waiting"]')" = "acme/web acme machine-override" ]
  [ "$(jr "$output" '.errors | length')" = 0 ]
  # the environment's: every event off, or some
  ANFS_AGM_HOOKS_OFF="start idle" agm --json hook show acme/web
  [ "$(jr "$output" '.values.start + " " + .values.idle')" = "off off" ]
}

@test "hook show and agm installation validate: what is wrong is said, and left out" {
  space acme 'agm:\n  hooks:\n    start: {read: [{nope: x}], limit: lots}\n    hello: {read: [a]}\n    idle: {guard: block}\n    before-edit: {read: [x], guard: loud}\n'
  fixtures
  agm --json hook show acme
  local e
  e=$(jr "$output" '.errors | join("|")')
  [[ "$e" == *"agm.hooks.start.read: an item is not a file or {run: <command>}"* ]]
  [[ "$e" == *"agm.hooks.start.limit: lots is not a size"* ]]
  [[ "$e" == *"agm.hooks.hello: not an event"* ]]
  [[ "$e" == *"agm.hooks.idle.guard: the guard is before-edit's"* ]]
  [[ "$e" == *"agm.hooks.before-edit.read: before-edit runs inside a turn: guard only"* ]]
  [[ "$e" == *"agm.hooks.before-edit.guard: loud is not block, warn or off"* ]]
  [ "$(jr "$output" '.values | keys | sort | join(",")')" = "before-edit,idle,start" ] || { echo "$output"; false; }
  [ "$(jr "$output" '.values.idle')" = "{}" ] || [ "$(jr "$output" '.values.idle | keys | length')" = 0 ]
}

@test "hook run start: files and read commands, within the limit; a write command refused; json" {
  acme
  cd "$S/acme/web"
  agm hook run start
  [ "$status" -eq 0 ]
  [[ "$output" == "the web space"$'\n\n'*"acme"*"block"* ]] || { echo "$output"; false; }
  mkdir -p "$S/acme/web/deep"
  agm --json hook run start --dir "$S/acme/web/deep"
  [ "$(jr "$output" '.space + " " + .decision')" = "acme/web note" ]
  [ "$(jr "$output" .dir)" = "$S/acme/web" ]
  [ "$(jr "$output" '[.actions[] | .action + ":" + .status + ":" + .from] | join(" ")')" = "read:ok:acme/web read:ok:acme/web" ]
  # a command that writes is refused, the rest runs; a tool that is none of anfs's too
  printf 'agm:\n  hooks:\n    start: {read: [README.md, {run: agm skip remove}, {run: ls /}], run: [agm apply]}\n' > "$S/acme/web/space.yml"
  agm --json hook run start --space acme/web
  [ "$(jr "$output" '[.actions[] | .status] | join(" ")')" = "ok refused refused refused" ] || { echo "$output"; false; }
  [[ "$(jr "$output" '.actions[1].detail')" == "agm skip remove: needs the terminal grant (a hook runs read commands only)" ]]
  [[ "$(jr "$output" '.actions[3].detail')" == "agm apply: needs the write grant"* ]]
  [ "$(jr "$output" .text)" = "the web space" ]
  # the limit: the rest dropped, said
  head -c 3000 /dev/zero | tr '\0' x > "$S/acme/web/README.md"
  printf 'agm:\n  hooks:\n    start: {read: [README.md, README.md], limit: 1k}\n' > "$S/acme/web/space.yml"
  agm --json hook run start --space acme/web
  [ "$(jr "$output" '[.actions[] | .status] | join(" ")')" = "truncated truncated" ]
  [[ "$(jr "$output" .text)" == *"[agm hook: the rest is past start's limit, 1024 bytes]" ]]
  # an event no layer declares, one turned off, a directory in no space
  agm --json hook run stop --space acme/web
  [ "$(jr "$output" '.decision + " " + (.actions | length | tostring)')" = "none 0" ]
  ANFS_AGM_HOOKS=off agm --json hook run start --space acme/web
  [ "$(jr "$output" '.actions[0].status + " " + .actions[0].from')" = "off env" ]
  agm --json hook run start --dir "$T"
  [ "$status" -eq 0 ] && [ "$(jr "$output" '.space')" = null ]
  agm hook run nope
  [ "$status" -eq 64 ]
}

@test "hook run: deliver and notify are said, not run; the event's time is shared" {
  acme
  agm --json hook run idle --space acme
  [ "$(jr "$output" '.actions[0].action + " " + .actions[0].status')" = "deliver unsupported" ]
  printf '#!/usr/bin/env bash\ncase "$1" in __grant) printf "read\\0x\\0" ;; *) sleep 5 ;; esac\n' > "$T/bin/slow"
  chmod +x "$T/bin/slow"
  printf 'agm:\n  hooks:\n    stop: {run: [slow a, slow b]}\n' > "$S/acme/web/space.yml"
  local t=$SECONDS
  ANFS_AGM_HOOK_TIMEOUT=1 agm --json hook run stop --space acme/web
  (( SECONDS - t < 4 ))
  [ "$(jr "$output" '[.actions[] | .status] | join(" ")')" = "failed failed" ]
  [[ "$(jr "$output" '.actions[0].detail')" == "slow a: past the event's time (1s)" ]]
}

@test "hook run before-edit: the guard, the hot path's object; the machine's hooks off" {
  acme
  agm --json hook run before-edit -- "$S/acme/app/README.md"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" '.decision + " " + .guard.verdict + " " + .actions[0].action + " " + .actions[0].from')" = "deny block guard acme" ]
  [[ "$(jr "$output" .text)" == "agm guard: this change is blocked: $S/acme/app/README.md is on the default branch (main) of acme/app"* ]]
  agm hook run before-edit "$S/acme/app/README.md"
  [ "$status" -eq 1 ] && [[ "$output" == "agm guard: this change is blocked"* ]]
  # the long way (an option the hot path does not take) says the same
  agm --json hook run before-edit --space acme -- "$S/acme/app/README.md"
  [ "$status" -eq 1 ] && [ "$(jr "$output" .decision)" = deny ]
  ANFS_AGM_HOOKS=off agm --json hook run before-edit -- "$S/acme/app/README.md"
  [ "$status" -eq 0 ] && [ "$(jr "$output" '.decision + " " + .guard.reason')" = "none on the default branch (main), but the space acme's guard is off here (level off)" ]
  ANFS_AGM_HOOKS_OFF=before-edit agm --json guard check "$S/acme/app/README.md"
  [ "$status" -eq 0 ]
  agm --json hook run before-edit -- "$T/nowhere/x"
  [ "$status" -eq 0 ] && [ "$(jr "$output" '.decision + " " + .actions[0].status')" = "none off" ]
  # before-edit: off is the guard's level off: in a subspace under block, a loosening not applied
  printf 'agm: {hooks: {before-edit: off}}\n' > "$S/acme/web/space.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" '.verdict + " " + .level')" = "block block" ]
  agm --json guard show acme/web
  [ "$(jr "$output" '.from + " " + (.loosened | length | tostring)')" = "acme 1" ]
  # in the root space, where nothing above states it: off there
  sleep 1
  printf 'agm: {hooks: {before-edit: off}}\n' > "$S/acme/space.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" '.verdict + " " + .level')" = "allowed off" ]
  agm --json guard show acme/web
  [ "$(jr "$output" .from)" = acme/web ]
}

@test "hook list, and agm installation validate: a declared event a harness cannot run" {
  acme
  agm hook ls
  [[ "$output" == *$'acme\tstart\tread\tacme'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/web\tbefore-edit\tguard\tacme'* ]]
  [[ "$output" == *$'acme/web\twaiting\tnotify\tacme/web'* ]]
  mkdir -p "$HOME/.local/lib/agm.d/h1"
  printf '#!/usr/bin/env bash\ncase "$1 $2" in "guard check"|"hooks check") echo ok; exit 0 ;; esac\nexit 69\n' > "$HOME/.local/lib/agm.d/h1/adapter"
  chmod +x "$HOME/.local/lib/agm.d/h1/adapter"
  cat > "$T/bin/ppm" <<STUB
#!/usr/bin/env bash
case "\$*" in
  *"--meta harness"*) echo '[{"package":"t/h1","status":"installed","version":"1","value":"{\\"name\\":\\"h1\\",\\"command\\":\\"true\\",\\"hooks\\":{\\"events\\":[\\"start\\",\\"before-edit\\"]}}"}]' ;;
  *) echo '[]' ;;
esac
STUB
  printf '#!/usr/bin/env bash\necho "[]"\n' > "$T/bin/psm"
  chmod +x "$T/bin/ppm" "$T/bin/psm"
  agm installation validate
  [[ "$output" == *$'h1/acme\thooks\twarn\tunsupported: idle (deliver, acme): h1 cannot run it'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'h1/acme/web\thooks\twarn\tunsupported: waiting (notify, acme/web): h1 cannot run it'* ]]
  [[ "$output" != *$'h1/acme\thooks\twarn\tunsupported: start'* ]]
}

@test "the shipped defaults: start reads the anfs skill's pointer (psm pointer show), the space's guard (agm guard show) and context (CONTEXT.md, dsm context show) under every space" {
  acme
  ln -s "$PKG/home/.config/anfs/tools/agm/hooks.yml" "$HOME/.config/anfs/tools/agm/hooks.yml"
  printf '#!/usr/bin/env bash\ncase "$1" in __grant) printf "read\\0show\\0" ;; context) echo "{\\"facts\\":1}" ;; esac\n' > "$T/bin/dsm"
  printf '#!/usr/bin/env bash\ncase "$1" in __grant) printf "read\\0show\\0" ;; pointer) echo "Load the anfs skill." ;; esac\n' > "$T/bin/psm"
  chmod +x "$T/bin/dsm" "$T/bin/psm"
  printf '# the context of acme\n' > "$S/acme/CONTEXT.md"
  space other ''
  fixtures
  cp "$S/acme/CONTEXT.md" "$S/other/CONTEXT.md"
  agm --json hook run start --space other
  [[ "$(jr "$output" .text)" == "Load the anfs skill."*"Space: other"*"Level: none"*$'\n\n# the context of acme\n\n{"facts":1}' ]] || { echo "$output"; false; }
  [ "$(jr "$output" '[.actions[] | .status] | join(" ")')" = "ok ok ok ok" ]
  [ "$(jr "$output" '[.actions[] | .from] | unique | join(" ")')" = machine-default ]
  # a space's own start replaces the read list (a list overrides), keeps the limit
  agm --json hook show acme
  [ "$(jr "$output" '.values.start.read | join(",")')" = NOTES.md ]
  # a machine set up with anfs's package root has the shipped file there, not in the home (3b5848eb)
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.config/anfs/tools/agm"
  mv "$HOME/.config/anfs/tools/agm/hooks.yml" "$ANFS_PACKAGE_ROOT/.config/anfs/tools/agm/hooks.yml"
  agm --json hook run start --space other
  [ "$(jr "$output" '[.actions[] | .from] | unique | join(" ")')" = machine-default ] || { echo "$output"; false; }
  [ "$(jr "$output" '[.actions[] | .status] | join(" ")')" = "ok ok ok ok" ]
}

@test "__section_check: each space's own guard level as a policy layer and what is wrong, from stdin; no wsm called" {
  local in='[{"space":"a","sections":{"agm":{"hooks":{"before-edit":{"guard":{"level":"warn","except":["x","a/d","b/c"]}}}}}},
    {"space":"a/e","sections":{"agm":{"agents":{"maintainer":{}},"hooks":{"before-edit":"off","idle":{"bogus":1}}}}},
    {"space":"b","sections":{}}]'
  printf '#!/usr/bin/env bash\ntouch "%s/wsm-called"\n' "$FX" > "$T/bin/wsm"
  run --separate-stderr "$HOME/.local/bin/agm" __section_check <<< "$in"
  [ "$status" -eq 0 ]
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 3 ]
  local a e b
  a=$(grep '"space":"a"' <<< "$output") e=$(grep '"space":"a/e"' <<< "$output") b=$(grep '"space":"b"' <<< "$output")
  [ "$(jr "$a" '.layer.agm.hooks."before-edit".guard.level')" = warn ]
  # an id of its own is its own; another space's is wrong, naming that space
  [ "$(jr "$a" '.errors | length')" = 1 ]
  [ "$(jr "$a" '.errors[0].field')" = agm.hooks.before-edit.guard.except ]
  [[ "$(jr "$a" '.errors[0].message')" == "b/c is the space b's repository, not a's: "*"it goes in b's space.yml" ]]
  # before-edit: off is the level off
  [ "$(jr "$e" '.layer.agm.hooks."before-edit".guard.level')" = off ]
  [ "$(jr "$e" '.errors[0].field + " " + .errors[0].message')" = "agm.hooks.idle.bogus not an action (read, run, deliver, notify, guard)" ]
  [ "$(jr "$b" '.layer | length')" = 0 ] && [ "$(jr "$b" '.errors | length')" = 0 ]
  [ ! -e "$FX/wsm-called" ]
}
