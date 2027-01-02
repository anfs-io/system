#!/usr/bin/env bats
# vrm and a part's CI (anfs-ov2uo): the freeze's ci step (the last run at the cut's commit on the
# part's branch, before anything is changed there) and the artifacts step's watch of the run its
# tag started. runtime's remote reads as GitHub's (https://github.com/acme/runtime.git; its pushes
# go to the bare remote, url.pushInsteadOf); a stub curl answers GitHub's API from files under
# $CI and passes every other URL (the sums server's) to the real curl. Nothing reaches a network.
# Run: bats packages/vrm/tests/ci.bats </dev/null

load helper

setup() {
  vrm_setup
  sums_server
  acme_release
  export ANFS_EVENT_LOG=off ANFS_VRM_WAIT_TIMEOUT=2 ANFS_VRM_WAIT_INTERVAL=1 ANFS_VRM_RUN_APPEAR=2
  unset GH_TOKEN GITHUB_TOKEN ANFS_VRM_GITHUB_API ANFS_VRM_GITHUB_HOST
  git -C "$HOME/spaces/acme/runtime" remote set-url origin https://github.com/acme/runtime.git
  git config --global url."$REMOTES/acme/runtime.git".pushInsteadOf https://github.com/acme/runtime.git
  SHA=$(git -C "$HOME/spaces/acme/runtime" rev-parse main)
  CI="$BATS_TEST_TMPDIR/ci"
  mkdir -p "$CI"
  stub_curl
}
teardown() { sums_server_stop; }

# The stub: api.github.com's <path> (its query dropped, / made _) answered from $CI/<key>.<n> (the
# nth call) else $CI/<key>, HTTP 200; $CI/<key>.code another status; none: 404. Each call's URL and
# the Authorization header it carried (from -H, or the file -H @<file> names) into $CI/calls, its
# arguments into $CI/args
stub_curl() {
  local real
  real=$(command -v curl)
  cat > "$BATS_TEST_TMPDIR/bin/curl" <<STUB
#!/usr/bin/env bash
url="\${@: -1}"
case "\$url" in https://api.github.com/*) ;; *) exec "$real" "\$@" ;; esac
printf '%s\n' "\$*" >> "$CI/args"
out="" w="" auth=""
while [[ \$# -gt 0 ]]; do
  case "\$1" in
    -o) out="\$2"; shift 2 ;;
    -w) w="\$2"; shift 2 ;;
    -H) h="\$2"; [[ "\$h" != @* ]] || h=\$(cat "\${h#@}"); [[ "\$h" != Authorization:* ]] || auth="\$h"; shift 2 ;;
    --max-time | --connect-timeout) shift 2 ;;
    --) break ;;
    *) shift ;;
  esac
done
path="\${url#https://api.github.com/}" path="\${path%%\?*}" key="\${path//\//_}"
n=\$(( \$(cat "$CI/\$key.n" 2>/dev/null || echo 0) + 1 )); echo "\$n" > "$CI/\$key.n"
echo "\$url\${auth:+ \$auth}" >> "$CI/calls"
f="$CI/\$key.\$n"; [[ -f "\$f" ]] || f="$CI/\$key"
if [[ -f "\$f" ]]; then code=200; cat "\$f" > "\$out"; else code=404; echo '{"message": "Not Found"}' > "\$out"; fi
[[ ! -f "$CI/\$key.code" ]] || code=\$(cat "$CI/\$key.code")
printf '%s' "\${w//%\{http_code\}/\$code}"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
}

RUNS=repos_acme_runtime_actions_runs

# A run, as GitHub's API has it: <id> <workflow id> <name> <head_branch> <status> [conclusion]
run_json() {
  jq -cn --argjson id "$1" --argjson w "$2" --arg n "$3" --arg b "$4" --arg s "$5" --arg c "${6:-}" --arg sha "$SHA" \
    '{id:$id, workflow_id:$w, name:$n, head_branch:$b, head_sha:$sha, status:$s, conclusion:(if $c == "" then null else $c end),
      html_url:"https://github.com/acme/runtime/actions/runs/\($id)"}'
}

# The runs list $CI/<RUNS>[.<n>]: <suffix> (empty: the default) <run JSON>...
runs() {
  local f="$CI/$RUNS${1:+.$1}"
  shift
  printf '%s\n' "$@" | jq -s '{total_count: length, workflow_runs: .}' > "$f"
}

# Run <id>'s jobs: one passed, one whose step <step> failed, named <job>
jobs_failed() {
  jq -n --arg j "$2" --arg s "$3" '{jobs: [{name: "lint", conclusion: "success", steps: [{name: "checkout", conclusion: "success"}]},
    {name: $j, conclusion: "failure", steps: [{name: "checkout", conclusion: "success"}, {name: $s, conclusion: "failure"}, {name: "upload", conclusion: "skipped"}]}]}' \
    > "$CI/${RUNS}_$1_jobs"
}

@test "ci: the part's last CI run failed at the cut's commit: the freeze stops before the part is changed, naming the job, the step and the run; -y tags anyway, waived, in the record" {
  runs "" "$(run_json 11 1 CI main completed failure)" "$(run_json 9 1 CI main completed success)" "$(run_json 12 2 Release v0.2.0 completed success)"
  jobs_failed 11 test "go test ./..."
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"events"*"ci"*"no CI read: origin is not on github.com"* ]]
  [[ "$output" == *"runtime"*"failed"*"ci: main at ${SHA:0:12}: CI failure: job test, step go test ./... (https://github.com/acme/runtime/actions/runs/11)"*"freeze -y to tag anyway"* ]]
  [[ "$output" == *"stopped at runtime's ci (part 2 of 3)"* ]]
  # runtime is untouched: no tag, here or on its remote
  run git -C "$HOME/spaces/acme/runtime" rev-parse -q --verify refs/tags/v0.2.0
  [ "$status" -ne 0 ]
  # unauthenticated: no token sent
  grep -q "^https://api.github.com/repos/acme/runtime/actions/runs?head_sha=$SHA&per_page=100$" "$CI/calls"
  not grep -q Authorization "$CI/calls"
  # -y: tagged anyway; the run its tag started watched, then the sums
  publish_sums v0.2.0
  run vrm freeze acme -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"artifacts"*"4 artifacts of v0.2.0; the run Release passed (https://github.com/acme/runtime/actions/runs/12)"* ]]
  [ "$(jq -r '.steps[] | select(.part == "runtime" and .step == "ci") | .outcome' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = waived ]
  run vrm record acme
  [ "$status" -eq 0 ]
  f=$(relrec acme-0-2-0.md)
  grep -q '^## Gone on past$' "$f"
  grep -q '^- runtime ci: main at .*job test, step go test ./.*; tagged anyway (-y)$' "$f"
  grep -q '| freeze | runtime | ci | waived |' "$f"
}

@test "ci: a fix before the part's tag, recorded by vrm part update, is the commit CI is read at and tagged (anfs-0.52.0's gofmt)" {
  runs "" "$(run_json 11 1 CI main completed failure)" "$(run_json 12 2 Release v0.2.0 completed success)"
  jobs_failed 11 test gofmt
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"stopped at runtime's ci"* ]]
  # the fix, pushed; its CI passes
  rt="$HOME/spaces/acme/runtime"
  commit_at spaces/acme/runtime 7300 "$(printf 'runtime: gofmt\n\nDsm-Item: acme-d0n1')" fmt.go 'package main\n'
  NEW=$(git -C "$rt" rev-parse main)
  runs "" "$(run_json 13 1 CI main completed success)" "$(run_json 12 2 Release v0.2.0 completed success)"
  # a state from before the fix: the head moved, the cut left behind; part update again catches it up
  run vrm part update acme runtime head=main
  [ "$status" -eq 0 ]
  st="$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json"
  jq --arg o "$SHA" '.parts |= map(if .name == "runtime" then .cut = $o else . end)' "$st" > "$st.t" && mv "$st.t" "$st"
  run vrm part update acme runtime head=main
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"cut"*"its head (not tagged yet)"* ]]
  # not tagged yet: the cut moves with the head
  [ "$(jq -r '.parts[] | select(.name == "runtime") | .cut' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "$NEW" ]
  publish_sums v0.2.0
  run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"ci"*"main at ${NEW:0:12}"* ]]
  grep -q "head_sha=$NEW&" "$CI/calls"
  [ "$(git -C "$rt" rev-parse "v0.2.0^{commit}")" = "$NEW" ]
}

@test "artifacts: the run the tag started fails: the freeze stops at once, naming the job, the step and the run's link, and never waits for the sums; GH_TOKEN is sent from a file, never an argument" {
  export GH_TOKEN=s3cr3t-token ANFS_VRM_WAIT_TIMEOUT=60
  ok=$(run_json 21 1 CI main completed success)
  runs 1 "$ok"
  runs 2 "$ok" "$(run_json 22 2 Release v0.2.0 in_progress)"
  runs "" "$ok" "$(run_json 22 2 Release v0.2.0 completed failure)"
  jobs_failed 22 "build (linux-amd64)" "go test ./..."
  vrm cut acme
  vrm gate acme
  start=$SECONDS
  run vrm freeze acme
  [ "$status" -eq 1 ]
  (( SECONDS - start < 20 ))
  [[ "$output" == *"runtime"*"ci"*"main at ${SHA:0:12}: CI passed"* ]]
  [[ "$output" == *"runtime"*"failed"*"artifacts: the run v0.2.0 started failed: Release failure: job build (linux-amd64), step go test ./... (https://github.com/acme/runtime/actions/runs/22)"* ]]
  # pushed, then watched: the sums were never asked for
  [ "$(git --git-dir="$REMOTES/acme/runtime.git" rev-parse v0.2.0^{commit})" = "$SHA" ]
  not grep -q SHA256SUMS "$BATS_TEST_TMPDIR/http.log"
  grep -q "/actions/runs/22/jobs?filter=latest&per_page=100 Authorization: Bearer s3cr3t-token$" "$CI/calls"
  not grep -q s3cr3t-token "$CI/args"
}

@test "unknown CI (GitHub's rate limit; no run for the tag in ANFS_VRM_RUN_APPEAR): said, never a stop; the sums waited for alone" {
  printf '403\n' > "$CI/$RUNS.code"
  printf '{"message": "API rate limit exceeded for 127.0.0.1."}\n' > "$CI/$RUNS"
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"ci"*"no CI known: GitHub's API said HTTP 403 (its rate limit: set GH_TOKEN): its runs are unknown"* ]]
  [[ "$output" == *"4 artifacts of v0.2.0; GitHub's API said HTTP 403"* ]]
  [ "$(jq -r '.steps[] | select(.part == "runtime" and .step == "ci") | .outcome' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = none ]
}

@test "the run the tag started never appears: after ANFS_VRM_RUN_APPEAR the sums are waited for alone" {
  runs "" "$(run_json 31 1 CI main completed success)"
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"4 artifacts of v0.2.0; no run at ${SHA:0:12} for v0.2.0 on GitHub: unknown"* ]]
}

@test "ci: a run still going at the cut's commit is waited for; cut -n says the check" {
  runs 1 "$(run_json 41 1 CI main in_progress)"
  runs "" "$(run_json 41 1 CI main completed success)" "$(run_json 42 2 Release v0.2.0 completed success)"
  publish_sums v0.2.0
  run vrm cut acme -n
  [[ "$output" == *"runtime"*"would check"*"ci: the last CI run at ${SHA:0:12} on main"* ]]
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"ci"*"main at ${SHA:0:12}: CI passed (https://github.com/acme/runtime/actions/runs/41)"* ]]
  [ "$(grep -c "head_sha=$SHA" "$CI/calls")" -ge 3 ]
}

@test "ci: required: no run found at the cut's commit stops the freeze before the part is changed, as a failure; -y tags anyway (anfs-5a2ey)" {
  sed -i.bak 's|{name: runtime, repo: acme/runtime,|{name: runtime, repo: acme/runtime, ci: required,|' "$HOME/mine/releases/acme/release.yml"
  git -C "$HOME/mine" add releases/acme/release.yml && commit_at mine 5450 "runtime: ci: required"
  runs "" "$(run_json 51 2 Release v0.2.0 completed success)"
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"runtime"*"failed"*"ci: no CI known: no run at ${SHA:0:12} for main on GitHub: unknown (ci: required): run CI on main"* ]] || { echo "$output"; false; }
  run git -C "$HOME/spaces/acme/runtime" rev-parse -q --verify refs/tags/v0.2.0
  [ "$status" -ne 0 ]
  # events (no ci: required, not on GitHub) is unknown and goes on, as before
  [ "$(jq -r '.steps[] | select(.part == "events" and .step == "ci") | .outcome' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = none ]
  publish_sums v0.2.0
  run vrm freeze acme -y
  [ "$status" -eq 0 ]
  [ "$(jq -r '.steps[] | select(.part == "runtime" and .step == "ci") | .outcome' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = waived ]
  # a value that is neither is refused
  sed -i.bak 's|ci: required,|ci: maybe,|' "$HOME/mine/releases/acme/release.yml"
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"ci: is required"* ]]
}
