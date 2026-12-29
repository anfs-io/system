#!/usr/bin/env bats
# dvm's records and the join's flow (anfs-u8krt): invite on the hub, join on the device, approve
# and revoke on the hub, each a commit to the organisation's source that the other host pulls;
# the bus's view (dvm __bus) anfs/nats renders from; validate. Two hosts on the made-up acme
# (fixtures/), a stub nats CLI for the keys, stub tailnet and bus commands that log.
#   timeout 600 bats packages/dvm/tests/dvm.bats </dev/null

load ../../core/tests/not  # not <command>: core/tests/not.bash

load helper
setup() { dvm_setup; }

# mini invites third for acme/ops; third joins; the code from the invite
invite_and_join() {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  CODE=$(code_of "$output")
  [ -n "$CODE" ]
  host third
  run dvm join "$CODE"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "invite: the record in the spaces' source, the join invited with the nonce's hash only, committed and pushed; one line for the device" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops,acme/web
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"On third, run:"* ]]
  code=$(code_of "$output")
  [[ "$code" =~ ^acme/third/[0-9a-f]{32}$ ]]
  f="$HOME/srcs/acme/devices/third/device.yml"
  [ "$(yq -r '.owner' "$f")" = jdoe ]
  [ "$(yq -r '.joins[0].hub + " " + .joins[0].state' "$f")" = "mini invited" ]
  [ "$(yq -r '.joins[0].spaces | join(",")' "$f")" = acme/ops,acme/web ]
  # the record keeps the nonce's hash, never the nonce
  [[ "$(yq -r '.joins[0].invite' "$f")" == sha256:* ]]
  not grep -q "${code##*/}" "$f"
  head -n 1 "$f" | grep -q "Public facts only"
  # committed and pushed: the remote has it
  [ "$(git -C "$T/remotes/acme.git" log -1 --format=%s)" = "dvm: invite third to mini for acme/ops acme/web" ]
  [ -z "$(git -C "$HOME/srcs/acme" status --porcelain)" ]
  # --json: the code and the line
  run dvm invite fourth --owner acme --spaces acme --json
  [ "$status" -eq 0 ]
  [[ "$(jq_ 'select(.result != null) | .result.join')" == "anfs device join acme/fourth/"* ]]
}

@test "-n: invite, approve and revoke check and say what they would do; nothing written, pushed or applied" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"would invite"*"to mini for acme/ops"* ]] || { echo "$output"; false; }
  [ ! -e "$HOME/srcs/acme/devices/third/device.yml" ]
  invite_and_join
  host mini
  before=$(git -C "$T/remotes/acme.git" log -1 --format=%H)
  run dvm approve third -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"would approve"* ]]
  [ "$(rec acme third '.joins[0].state')" = joined ]
  [ "$(git -C "$T/remotes/acme.git" log -1 --format=%H)" = "$before" ]
  not grep -q approve "$T/log/tailnet.log" 2>/dev/null
  run dvm revoke third -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"would revoke"* ]]
  [ "$(rec acme third '.joins[0].state')" = joined ]
}

@test "invite refuses: spaces of two sources, an unknown space, an owner hrm does not know, a second live join to the same hub" {
  host mini acme globex
  run dvm invite third --owner jdoe --spaces acme/ops,globex/lab
  [ "$status" -eq 64 ]; [[ "$output" == *"one source per join"* ]]
  run dvm invite third --owner jdoe --spaces acme/nope
  [ "$status" -eq 1 ]; [[ "$output" == *"space 'acme/nope' not found"* ]]
  run dvm invite third --owner nobody --spaces acme/ops
  [ "$status" -eq 1 ]; [[ "$output" == *"no hrm handle"* ]]
  run dvm invite Bad_Name --owner jdoe --spaces acme/ops
  [ "$status" -eq 64 ]
  run dvm invite third --owner jdoe --spaces acme/ops
  [ "$status" -eq 0 ]
  run dvm invite third --owner jdoe --spaces acme/ops
  [ "$status" -eq 73 ]; [[ "$output" == *"has a join to mini already (invited)"* ]]
  # -f invites again: a new nonce, the same one join
  run dvm invite -f third --owner jdoe --spaces acme/ops
  [ "$status" -eq 0 ]
  [ "$(yq -r '.joins | length' "$HOME/srcs/acme/devices/third/device.yml")" = 1 ]
  # the organisation itself owns its own hosts
  run dvm invite rack1 --owner globex --spaces globex/lab
  [ "$status" -eq 0 ]
}

@test "join: the device's public facts and its key (the private half stays, 0600), the join joined, the invite gone; once only" {
  invite_and_join
  [[ "$output" == *"made this device's bus key pair"* ]]
  [[ "$output" == *"on mini: anfs device approve third"* ]]
  f="$HOME/srcs/acme/devices/third/device.yml"
  [ "$(yq -r '.joins[0].state' "$f")" = joined ]
  [ "$(yq -r '.joins[0].invite // "gone"' "$f")" = gone ]
  [ "$(yq -r '.os' "$f")" = "$([[ "$(uname -s)" == Darwin ]] && echo macos || echo linux)" ]
  [ "$(yq -r '.identities.tailscale' "$f")" = nthirdCNTRL ]
  [[ "$(yq -r '.identities.ssh' "$f")" == SHA256:* ]]
  key=$(yq -r '.identities.bus' "$f")
  [[ "$key" =~ ^U[A-Z2-7]{55}$ ]]
  seed="$HOME/.local/state/anfs/tools/dvm/bus.nk"
  [ "$(stat -f %Lp "$seed" 2>/dev/null || stat -c %a "$seed")" = 600 ]
  # the private half is in no record and no commit
  not grep -rq "$(cut -c3-20 "$seed")" "$HOME/srcs/acme/devices"
  not grep -q "$(cut -c3-20 "$seed")" < <(git -C "$T/remotes/acme.git" log -p --all)
  [ "$(git -C "$T/remotes/acme.git" log -1 --format=%s)" = "dvm: third joins mini for acme/ops" ]
  # the code is spent
  run dvm join "$CODE"
  [ "$status" -eq 1 ]; [[ "$output" == *"no invitation in acme/third has this code"* ]]
}

@test "join refuses another host's invitation, and a code that is not one" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops
  CODE=$(code_of "$output")
  host fourth
  run dvm join "$CODE"
  [ "$status" -eq 1 ]; [[ "$output" == *"the invitation is for third, and this host is fourth"* ]]
  run dvm join not-a-code
  [ "$status" -eq 64 ]
}

@test "posture: the first facts in the record, gating nothing (macOS and Linux, from stubs)" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops
  CODE=$(code_of "$output")
  host third
  printf '#!/bin/sh\necho "FileVault is On."\n' > "$HOME/.local/bin/fdesetup"
  printf '#!/bin/sh\necho 15.2\n' > "$HOME/.local/bin/sw_vers"
  chmod +x "$HOME/.local/bin/"{fdesetup,sw_vers}
  ANFS_DVM_POSTURE=on _DVM_UNAME=Darwin run dvm join "$CODE"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  f="$HOME/srcs/acme/devices/third/device.yml"
  [ "$(yq -r '.posture.disk_encrypted' "$f")" = true ]
  [ "$(yq -r '.posture.os_version' "$f")" = 15.2 ]
  [[ "$(yq -r '.posture.checked' "$f")" =~ ^20[0-9-]+T ]]
  # Linux: the root's device under a crypt one; os-release's
  host fifth
  host mini; run dvm invite fifth --owner jdoe --spaces acme/ops; CODE=$(code_of "$output")
  host fifth
  printf '#!/bin/sh\necho /dev/mapper/root\n' > "$HOME/.local/bin/findmnt"
  printf '#!/bin/sh\nprintf "lvm\\ncrypt\\npart\\n"\n' > "$HOME/.local/bin/lsblk"
  printf 'ID=debian\nVERSION_ID="13"\n' > "$HOME/os-release"
  chmod +x "$HOME/.local/bin/"{findmnt,lsblk}
  ANFS_DVM_POSTURE=on _DVM_UNAME=Linux _DVM_OS_RELEASE="$HOME/os-release" run dvm join "$CODE"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  f="$HOME/srcs/acme/devices/fifth/device.yml"
  [ "$(yq -r '.os + " " + (.posture.disk_encrypted | tostring) + " " + .posture.os_version' "$f")" = "linux true debian 13" ]
}

@test "approve on the hub: the join active, the node left to the tailnet's deployment, the bus applied, events; revoke: revoked, applied, the node removed" {
  invite_and_join
  key=$(rec acme third '.identities.bus')
  host mini
  run dvm approve third
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(rec acme third '.joins[0].state')" = active ]
  [ "$(git -C "$T/remotes/acme.git" log -1 --format=%s)" = "dvm: approve third's join to mini for acme/ops" ]
  # a node's approval is the tailnet's deployment's (anfs-zob9x Q6 a), never the adapter's
  ! grep -q approve "$T/log/tailnet.log"
  [[ "$output" == *"(nthirdCNTRL) is authorized by the tailnet's deployment (anfs/tailnet)"* ]]
  grep -qx mini "$T/log/reload.log"
  # what anfs/nats renders from: third, its key, acme/ops's id
  run dvm __bus
  [ "$status" -eq 0 ]
  [ "$(jq_ '.host')" = mini ]
  [ "$(jq_ '.leaves[0].device + " " + .leaves[0].key + " " + (.leaves[0].spaces | join(","))')" = "third $key acmeops001" ]
  [ "$(jq_ '.hubs | length')" = 0 ]
  # the device's side: its joined hub and the spaces
  host third
  pull acme
  run dvm __bus
  [ "$(jq_ '.hubs[0].hub + " " + (.hubs[0].spaces | join(","))')" = "mini acmeops001" ]
  [ "$(jq_ '.key')" = "$key" ]
  [ "$(jq_ '.seed')" = "$HOME/.local/state/anfs/tools/dvm/bus.nk" ]
  [ "$(jq_ '.leaves | length')" = 0 ]
  # the events: invited and approved on the hub, joined on the device
  [ "$(cat "$HOME"/.local/state/anfs/events/machine/*.jsonl | yq -p json -r 'select(.type == "io.anfs.device.joined") | .subject')" = acme/third ]
  host mini
  types=$(cat "$HOME"/.local/state/anfs/events/machine/*.jsonl | yq -p json -r '.type' | tr '\n' ' ')
  [[ "$types" == *io.anfs.device.invited*io.anfs.device.approved*io.anfs.device.bus.applied* ]]
  [[ "$types" != *io.anfs.device.node.approved* ]]
  # revoke: the join revoked, the bus applied again, no join of third active: its node goes
  run dvm revoke third
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(rec acme third '.joins[0].state')" = revoked ]
  grep -qx 'mini remove nthirdCNTRL' "$T/log/tailnet.log"
  [ "$(grep -c mini "$T/log/reload.log")" = 2 ]
  run dvm __bus
  [ "$(jq_ '.leaves | length')" = 0 ]
}

@test "approve refuses a join that is not joined, and says so; another host's join is the record only" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops
  run dvm approve third
  [ "$status" -eq 1 ]; [[ "$output" == *"is invited, not joined: the device has not run anfs device join yet"* ]]
  run dvm approve nobody
  [ "$status" -eq 1 ]; [[ "$output" == *"no record of 'nobody' has a join to mini"* ]]
  CODE=$(code_of "$(dvm invite -f third --owner jdoe --spaces acme/ops)")
  host third; dvm join "$CODE" >/dev/null 2>&1
  # from a third host, naming the hub: the record changes, nothing is applied here
  host ops acme
  run dvm approve third --hub mini
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"on mini: anfs bus reload nats"* ]]
  [ ! -f "$T/log/reload.log" ]
  [ "$(rec acme third '.joins[0].state')" = active ]
}

@test "a device in two organisations: a record in each, joins of its own in each; a node stays while one is active" {
  host mini acme
  CODE1=$(code_of "$(dvm invite sapphire --owner jdoe --spaces acme)")
  # third reads both organisations' sources (so it knows the device's other join)
  host third globex acme
  CODE2=$(code_of "$(dvm invite sapphire --owner globex --spaces globex/lab)")
  host sapphire acme globex
  run dvm join "$CODE1"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  run dvm join "$CODE2"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  # one key, in both records
  [ "$(rec acme sapphire '.identities.bus')" = "$(rec globex sapphire '.identities.bus')" ]
  run dvm list
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/sapphire"*"ok"*"jdoe"*"mini:joined"* ]]
  [[ "$output" == *"globex/sapphire"*"shadowed"*"globex"*"third:joined"* ]]
  host mini; dvm approve sapphire >/dev/null
  host third; dvm approve sapphire >/dev/null
  host sapphire
  pull acme globex
  # sapphire is the leaf of both hubs, each for its own organisation's spaces
  run dvm __bus
  [ "$(jq_ '[.hubs[] | .hub + "=" + (.spaces | join(","))] | join(" ")')" = "mini=acmeroot01 third=globexlab1" ]
  # revoking one join keeps the node: the other is active (in the records third reads)
  host third
  pull acme
  run dvm revoke sapphire
  [ "$status" -eq 0 ]
  [[ "$output" == *"keeps its node on the tailnet: 1 join(s) still active"* ]] || { echo "$output"; cat "$T/log/tailnet.log"; false; }
  not grep -q 'remove' "$T/log/tailnet.log"
  run dvm show globex/sapphire --json
  [ "$(jq_ '.joins[0].state')" = revoked ]
}

@test "show and list --json; validate finds what is wrong, in the validate group's rows" {
  invite_and_join
  run dvm show third --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '.device')" = acme/third ]
  [ "$(jq_ '.owner')" = jdoe ]
  [ "$(jq_ '.joins[0].hub + " " + .joins[0].state + " " + .joins[0].spaces')" = "mini joined acme/ops" ]
  run dvm validate --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | .thing + " " + .rule + " " + .status] | join(",")')" = "acme/third record ok" ]
  d="$HOME/srcs/acme/devices"
  mkdir -p "$d/bad"
  printf 'owner: nobody\nos: macos\nidentities: {bus: nope, token: x}\njoins:\n  - {hub: mini, spaces: [globex/lab], state: sideways}\n' > "$d/bad/device.yml"
  run dvm validate --json
  [ "$status" -eq 1 ]
  [ "$(jq_ '[.[] | select(.thing == "acme/bad") | .status + ":" + .rule] | sort | unique | join(",")')" = "fail:bus,fail:join,fail:owner,fail:secret,warn:space" ]
  [ "$(jq_ '[.[] | select(.thing == "acme/bad" and .rule == "owner")][0].fix')" = "hrm list" ]
  [ "$(jq_ '[.[] | select(.thing == "acme/bad" and .rule == "secret")][0].field')" = token ]
  [[ "$output" == *"no hrm handle"* ]]
  [[ "$output" == *"not a user nkey"* ]]
  [[ "$output" == *"'token' names a secret"* ]]
  [[ "$output" == *"is not acme's"* ]]
  [[ "$output" == *"state 'sideways'"* ]]
  [[ "$output" != *'"x"'* ]]
  # one named: its rows alone; a path, the record there; a name no source has, a fail row
  run dvm validate third --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | .thing] | unique | join(",")')" = acme/third ]
  run dvm validate "$d/bad" --json
  [ "$status" -eq 1 ]
  [ "$(jq_ '[.[] | .thing] | unique | join(",")')" = acme/bad ]
  run dvm validate nowhere --json
  [ "$status" -eq 1 ]
  [ "$(jq_ '.[0].thing + " " + .[0].rule + " " + .[0].status')" = "nowhere record fail" ]
  run dvm lint
  [ "$status" -eq 64 ]
}

@test "validate --staged: the records as git's index holds them (the pre-commit hook's)" {
  invite_and_join
  local src="$HOME/srcs/acme"
  git -C "$src" rev-parse --git-dir >/dev/null
  printf 'owner: nobody\nos: macos\n' > "$src/devices/third/device.yml"
  git -C "$src" add devices/third/device.yml
  git -C "$src" show HEAD:devices/third/device.yml > "$src/devices/third/device.yml"
  cd "$src"
  run dvm validate --json
  [ "$status" -eq 0 ]
  run dvm validate --staged --json
  [ "$status" -eq 1 ]
  [ "$(jq_ '[.[] | select(.status != "ok") | .thing + " " + .rule] | join(",")')" = "acme/third owner" ]
  run dvm git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/third"*"owner"*"fail"* ]]
}

@test "anfs device is dvm" {
  host mini
  ln -s "$PKG/../../distro/bin/anfs" "$HOME/.local/bin/anfs"
  run "$HOME/.local/bin/anfs" device invite third --owner jdoe --spaces acme/ops
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"anfs device join acme/third/"* ]]
  run "$HOME/.local/bin/anfs" device list --json
  [ "$(jq_ '.[0].device')" = acme/third ]
}

@test "the tailnet adapter: found under dvm.d (one; the package root's too), ANFS_DVM_TAILNET overrides, off and two take none" {
  host mini
  run dvm invite third --owner jdoe --spaces acme/ops
  CODE=$(code_of "$output")
  host third
  # a machine set up with anfs's package root: the adapter is the root's (3b5848eb)
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$ANFS_PACKAGE_ROOT/.local/lib/dvm.d/prov"
  printf '#!/bin/sh\necho "found $*" >> "%s/tailnet.log"\n[ "$1" = facts ] && echo "{\\"node\\":\\"nFOUND\\"}"\nexit 0\n' "$T/log" > "$ANFS_PACKAGE_ROOT/.local/lib/dvm.d/prov/tailnet"
  chmod +x "$ANFS_PACKAGE_ROOT/.local/lib/dvm.d/prov/tailnet"
  ANFS_DVM_TAILNET= run dvm join "$CODE"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(rec acme third '.identities.tailscale')" = nFOUND ]
  grep -qx 'found facts' "$T/log/tailnet.log"
  # two (one in the home, one in the root): a warning, none taken
  host mini
  export ANFS_PACKAGE_ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$HOME/.local/lib/dvm.d/prov" "$ANFS_PACKAGE_ROOT/.local/lib/dvm.d/other"
  cp "$T/hosts/third/.local/share/anfs/extensions/.local/lib/dvm.d/prov/tailnet" "$HOME/.local/lib/dvm.d/prov/tailnet"
  cp "$HOME/.local/lib/dvm.d/prov/tailnet" "$ANFS_PACKAGE_ROOT/.local/lib/dvm.d/other/tailnet"
  # approve takes no tailnet step (the deployment's): no adapter asked, none warned of
  ANFS_DVM_TAILNET= run dvm approve third
  [ "$status" -eq 0 ]
  [[ "$output" != *"tailnet adapters"* ]]
  [ "$(grep -c found "$T/log/tailnet.log")" = 1 ]
  # two: a warning, none taken (revoke's removal)
  ANFS_DVM_TAILNET= run dvm revoke third
  [ "$status" -eq 0 ]
  [[ "$output" == *"two tailnet adapters"* ]]
  [ "$(grep -c found "$T/log/tailnet.log")" = 1 ]
  # off: none, silently (a join records no node)
  run dvm invite fourth --owner jdoe --spaces acme/ops
  CODE=$(code_of "$output")
  host fourth
  ANFS_DVM_TAILNET=off run dvm join "$CODE"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" != *"tailnet adapter"* ]]
  [ "$(rec acme fourth '.identities.tailscale // ""')" = "" ]
  [ "$(grep -c found "$T/log/tailnet.log")" = 1 ]
}

@test "completion: <org>/<name> from sources/<org>/<source>/devices, and the name; never the source's label" {
  host mini
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || { mkdir -p "$HOME/.config/anfs"; echo organizations: > "$HOME/.config/anfs/machine.yml"; }
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c/extra/devices/cddev"
  printf 'description: test\n' > "$HOME/.local/share/anfs/sources/c/extra/devices/cddev/device.yml"
  run dvm __complete show ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'cddev$'\n'c/cddev$'\n'* ]]
  [[ "$output" != *extra* ]]
}
