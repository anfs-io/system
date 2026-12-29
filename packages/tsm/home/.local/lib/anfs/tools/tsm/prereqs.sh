# tsm's prerequisites: the credential a tailnet join takes, made by hand once per tailnet (tsm help
# prereqs, a help topic), and what can be checked from here (tsm installation validate, the
# validate family's rows). The tailnet's policy file (tag owners, SSH grants) is the tailnet's deployment's, not tsm's
# (anfs-zob9x Q8).

topic_prereqs() {
  local bold='' dim='' nc=''
  if [[ -t 1 ]]; then bold=$'\033[1m'; dim=$'\033[2m'; nc=$'\033[0m'; fi

  cat <<EOF
${bold}The credential a tailnet join takes${nc}
Made once per tailnet, in the Tailscale admin console: nothing on this host can
make it.

${bold}1. Create an OAuth client${nc}
   Settings -> OAuth clients -> Generate. Scope ${bold}auth_keys${nc} (write), and select
   the tags this host advertises. Copy the secret: it is shown once.

   ${dim}Why not a plain auth key: Tailscale caps auth keys at 90 days and offers no
   non-expiring option, so a key parked in a vault breaks onboarding four times a
   year. An OAuth client does not expire, and nodes it creates are tagged, which
   disables their key expiry too.${nc}

${bold}2. Store the secret where your secrets tool reads it${nc}
   Under the name TS_AUTHKEY, in a vault your tool can read. tsm asks the tool named by
   ANFS_TSM_SECRETS_CMD (tsm config get ANFS_TSM_SECRETS_CMD): \`get TS_AUTHKEY\`, or it runs itself
   under the tool's \`exec\` when a file of ANFS_TSM_SECRETS_FILES sits beside your config.

   ${dim}Without one, export TS_AUTHKEY by hand before joining.${nc}

The tailnet's policy file is not tsm's: its tag owners (a tag it does not list is
refused at the join) and its SSH grants are the tailnet's deployment's (the
anfs/tailnet blueprint).

What can be checked from this host: tsm installation validate.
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
    anfs_finding "$cfg" tags ok "$tags: each must be in the tailnet's policy file's tag owners (the anfs/tailnet deployment's)" file="$_TSM_CONFIG" field=tags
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
