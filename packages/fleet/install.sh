# anfs/fleet — anfs setup's fleet step (package.yml's onboard; anfs-zc92a, anfs-3jn85)
#
# Every installation is a fleet from its first setup (badger anfs-gu7u9, the person 2026-12-30):
# the first setup of an organisation makes its fleet with this machine its first member (fleet
# create: the fleet of one), and a setup whose organisation has a fleet already joins it (fleet
# join). The organisation is yours (the repo step's: your own settings repository's). Asked once,
# and only where the choice is the person's: where the fleet's records are kept, when none of the
# organisation's repositories holds instances (a private repository's address: its remote is the
# person's to make). Each is committed, never pushed. A step that fails fails setup (anfs-8fwow).

# Your organisation, into REPLY: your own repo's (ppm_user_repo, <org>/<label>); 1 when none
_fleet_ob_org() {
  local a
  REPLY=""
  a=$(ppm_user_repo 2>/dev/null) || return 1
  REPLY="${a%%/*}"
  [[ -n "$REPLY" ]]
}

# A private repository's address to suggest, into REPLY: beside your own repo on its host
# (git@github.com:<owner>/<org>-operations.git), else none
_fleet_ob_remote() {
  local url="$1" org="$2"
  REPLY=""
  case "$url" in
    git@*:*/*|ssh://*/*/*|https://*/*/*) REPLY="${url%/*}/$org-operations.git" ;;
  esac
}

onboard_fleet_detect() {
  local out="" node="" org=""
  out=$(fleet show --json </dev/null 2>/dev/null) || out=""
  [[ -z "$out" ]] || node=$(yq -p json -r '.node // ""' <<< "$out" 2>/dev/null) || node=""
  if [[ -n "$node" ]]; then
    org=$(yq -p json -r '.fleet // ""' <<< "$out" 2>/dev/null) || org=""
    onboard_detail "this computer is $node in $org's fleet"
    return 0
  fi
  if ! _fleet_ob_org; then
    onboard_state n/a
    onboard_detail "no organisation of your own yet (your settings repository): nothing to join"
    return 0
  fi
  onboard_detail "this computer is in none of $REPLY's fleet yet"
  return 1
}

# What to push once the step is done: the fleet's repository and your own repo (the secrets file),
# as one next: line
_fleet_ob_pushed() {
  local org="$1" repo
  repo=$(fleet show --json </dev/null 2>/dev/null | yq -p json -r '.source // ""' 2>/dev/null) || repo=""
  onboard_next "wsm repo push ${repo:-<its repository>} && anfs source push $org/anfs"
}

# The join (piece 3), asked first: 0 joined or skipped, 1 failed
_fleet_ob_join() {
  local org="$1"
  onboard_propose "Join this computer to $org's fleet" || { onboard_state skip; onboard_detail "not joined: fleet join $org"; return 0; }
  if ! fleet join "$org" --commit -y </dev/null; then
    onboard_detail "the join failed (said above): fleet join $org --commit"
    return 1
  fi
  onboard_detail "this computer joined $org's fleet (committed, not pushed)"
  _fleet_ob_pushed "$org"
}

onboard_fleet() {
  local org rc=0 url="" name n
  ! onboard_fleet_detect || return 0
  _fleet_ob_org; org="$REPLY"
  # the organisation's fleet, when it has one here: joined; else made, this machine its first
  n=$(fleet show "$org" --json </dev/null 2>/dev/null | yq -p json -r '.nodes // 0' 2>/dev/null) || n=0
  (( ${n:-0} == 0 )) || { _fleet_ob_join "$org"; return; }
  fleet create "$org" -n </dev/null >/dev/null 2>&1 || rc=$?
  case $rc in
    0) ;;
    73) _fleet_ob_join "$org"; return ;;
    69)
      # none of its repositories holds instances: where the fleet's records go is the person's
      _fleet_ob_remote "$(onboard_user_repo_url)" "$org"
      onboard_ask fleet-remote "Where should the records of $org's computers be kept?" "$REPLY"
      url="$REPLY"
      [[ -n "$url" ]] || { onboard_detail "no repository's address for the fleet: fleet create $org --url <address>"; return 1; } ;;
    *)
      fleet create "$org" -n </dev/null || true
      onboard_detail "the fleet could not be made (said above): fleet create $org"
      return 1 ;;
  esac
  onboard_propose "Start $org's fleet with this computer" || { onboard_state skip; onboard_detail "no fleet yet: fleet create $org"; return 0; }
  rc=0
  fleet create "$org" --commit -y ${url:+--url "$url"} </dev/null || rc=$?
  # its space, installed now, brought the organisation's fleet: joined instead
  (( rc != 73 )) || { _fleet_ob_join "$org"; return; }
  if (( rc )); then
    onboard_detail "the fleet could not be made (said above): fleet create $org${url:+ --url $url}"
    return 1
  fi
  onboard_detail "this computer is the first of $org's fleet (committed, not pushed)"
  if [[ -n "$url" ]]; then
    name="${url##*/}" name="${name%.git}"
    onboard_next "make the private repository $url; then wsm repo cd $org/operations/$name and git push -u origin main; anfs source push $org/anfs"
  else
    _fleet_ob_pushed "$org"
  fi
}
