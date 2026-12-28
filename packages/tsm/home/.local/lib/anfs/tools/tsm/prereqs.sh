# tsm's prerequisites: the manual, tailnet-side setup (tsm help prereqs, a help topic), and the
# parts that can be checked from here (tsm installation validate, the validate family's rows).
#
# Split in two deliberately. The checklist is things only you can do, in the admin
# console, once per tailnet. The checks below are the mistakes that actually recur,
# each of which otherwise surfaces as a Tailscale-side error that does not name the cause.

topic_prereqs() {
  local bold='' dim='' nc=''
  if [[ -t 1 ]]; then bold=$'\033[1m'; dim=$'\033[2m'; nc=$'\033[0m'; fi

  cat <<EOF
${bold}Tailnet prerequisites${nc}
Done once per tailnet, in the Tailscale admin console. None of it can be done from
this machine, which is why tsm asks rather than checks.

${bold}1. Declare the tag in the tailnet policy file${nc}
   Access controls -> Edit file. A tag that is not listed here is rejected at join
   time, and an OAuth client can only ever mint a tagged node.

     "tagOwners": {
       "tag:server": ["autogroup:admin"]
     }

${bold}2. Create an OAuth client${nc}
   Settings -> OAuth clients -> Generate. Scope ${bold}auth_keys${nc} (write), and select
   the same tag. Copy the secret — it is shown once.

   ${dim}Why not a plain auth key: Tailscale caps auth keys at 90 days and offers no
   non-expiring option, so a key parked in a vault breaks onboarding four times a
   year. An OAuth client does not expire, and nodes it creates are tagged, which
   disables their key expiry too.${nc}

${bold}3. Store the secret where your secrets tool reads it${nc}
   Under the name TS_AUTHKEY, in a vault your tool can read. tsm asks the tool named by
   ANFS_TSM_SECRETS_CMD (tsm config get ANFS_TSM_SECRETS_CMD): \`get TS_AUTHKEY\`, or it runs itself
   under the tool's \`exec\` when a file of ANFS_TSM_SECRETS_FILES sits beside your config.

   ${dim}Without one, export TS_AUTHKEY by hand before joining.${nc}

$(_prereq_ssh_acl_section "$bold" "$dim" "$nc")

What can be checked from this machine: tsm installation validate.
EOF
}

_prereq_ssh_acl_section() {
  local bold="$1" dim="$2" nc="$3"
  [[ "$(cfg_bool ssh 2>/dev/null)" == "true" ]] || return 0
  cat <<EOF
${bold}4. Grant SSH access to the tag${nc}
   Your config sets ${bold}ssh: true${nc}, which runs Tailscale's SSH server on this node.
   Without a matching ACL rule that is a door nobody holds the key to:

     {"action": "accept",
      "src":    ["autogroup:member"],
      "dst":    ["tag:server"],
      "users":  ["root", "$(id -un)"]}

   ${dim}Test it from another node before you rely on it — a wrong rule locks you out of
   a remote host.${nc}

EOF
}

# Only things that are genuinely knowable without a tailnet. Anything requiring the
# Tailscale API would need the credential we are trying to validate. The validate family's rows
# (lib/anfs/validate.sh): THING RULE STATUS DETAIL.
cli_validate_installed() {
  local cfg; cfg="$(anfs_display "$_TSM_CONFIG")"
  # 1. config present and parses
  if [[ ! -f "$_TSM_CONFIG" ]]; then
    anfs_finding "$cfg" config fail "no config: cp ~/.config/tailscale/config.example.yml $cfg" file="$_TSM_CONFIG"
    return 0
  fi
  if ! yq -e '.' "$_TSM_CONFIG" >/dev/null 2>&1; then
    anfs_finding "$cfg" config fail "not valid YAML" file="$_TSM_CONFIG"
    return 0
  fi
  anfs_finding "$cfg" config ok "parses" file="$_TSM_CONFIG"

  # 2. the credential resolves, and matches the tagging the config asks for
  local key="" kind=""
  if [[ -z "${TS_AUTHKEY:-}" ]] && { [[ -z "${ANFS_TSM_SECRETS_CMD:-}" ]] || ! command -v "$ANFS_TSM_SECRETS_CMD" >/dev/null 2>&1; }; then
    anfs_finding TS_AUTHKEY credential warn "no secrets tool (ANFS_TSM_SECRETS_CMD): export TS_AUTHKEY by hand before joining"
  elif key="$(try_authkey)" && [[ -n "$key" ]]; then
    kind="$(classify_authkey "$key")"
    case "$kind" in
      oauth)   anfs_finding TS_AUTHKEY credential ok "resolves: an OAuth client secret (does not expire)" ;;
      authkey) anfs_finding TS_AUTHKEY credential warn "resolves: a plain auth key (expires within 90 days)" ;;
      *)       anfs_finding TS_AUTHKEY credential fail "resolves, but is not a recognised Tailscale key" ;;
    esac
  else
    anfs_finding TS_AUTHKEY credential fail "unset, and $ANFS_TSM_SECRETS_CMD cannot resolve it: check the tool's own list of secrets, from $(anfs_display "$ANFS_TSM_TAILSCALE_DIR") (on a remote host, what the tool needs to reach its vault must be forwarded)"
  fi

  # 3. the tagging/credential combination is coherent
  local tags; tags="$(cfg_list tags)"
  if [[ "$kind" == "oauth" && -z "$tags" ]]; then
    anfs_finding "$cfg" tags fail "an OAuth secret can only create a tagged node, but tags is empty: add a tag, or use a plain auth key" file="$_TSM_CONFIG" field=tags
  elif [[ -n "$tags" ]]; then
    anfs_finding "$cfg" tags ok "$tags: each must be in the policy file's tagOwners (tsm help prereqs)" file="$_TSM_CONFIG" field=tags
  else
    anfs_finding "$cfg" tags warn "none: this node is owned by you and its key expires in 180 days" file="$_TSM_CONFIG" field=tags
  fi

  # 4. tailscaled takes this user's changes (Linux: root, or its operator)
  [[ -n "${TAILSCALE_BIN:-}" ]] || { anfs_finding tailscale operator skip "no tailscale CLI found"; return 0; }
  local who fix; who="$(CFG_OPERATOR="$(cfg operator)" ts_operator)"
  case "$who" in
    n/a)      anfs_finding tailscale operator skip "no operator here (macOS): the app takes this user's changes" ;;
    root)     anfs_finding tailscale operator ok "running as root: tailscaled takes its changes" ;;
    operator) anfs_finding tailscale operator ok "$(id -un) is tailscale's operator: no sudo needed" ;;
    none)
      fix="$(CFG_OPERATOR="$(cfg operator)" operator_fix 2>/dev/null | tr -s ' \n' ' ' | sed 's/^ //; s/ $//')"
      anfs_finding tailscale operator fail "$(id -un) is neither root nor tailscale's operator: tsm join is refused${fix:+; $fix}"
      ;;
  esac
}
