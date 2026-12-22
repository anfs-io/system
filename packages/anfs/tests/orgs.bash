# The organisations a test sets up (load orgs): the machine's list in the files' shape
# (lib/anfs/sources.sh's header), bare remotes named as GitHub would name them, and checkouts at
# sources/<org>/<label>.
#
#   ORGS_LIST     the list org and src write (default: $GITSRC_LIST when a test sources the
#                 library, else ~/.config/anfs/organizations.yml); `ORGS_LIST=<file> org ...`
#                 writes another (the tool's own list a test names with ANFS_ORGS_DEFAULT)
#   ORGS_REMOTES  where remote makes bare repos (default $BATS_TEST_TMPDIR/remotes):
#                 orgs_github points ANFS_GITHUB and GITSRC_GITHUB at it, so an origin's URL
#                 (<github>/<owner>/<repo>) is a file:// one and nothing touches the network
#   ORGS_SOURCES  where checkout makes checkouts (default: $GITSRC_REPOS_DIR, else
#                 ~/.local/share/anfs/sources)

_orgs_list() {
  REPLY="${ORGS_LIST:-${GITSRC_LIST:-$HOME/.config/anfs/organizations.yml}}"
  [[ -f "$REPLY" ]] || { mkdir -p "${REPLY%/*}"; echo 'organizations: {}' > "$REPLY"; }
}

# _orgs_set <file> <yq path> <key>=<value>...: each key set at <path> (a number, true or false
# as one; anything else a string)
_orgs_set() {
  local f="$1" at="$2" kv k v
  shift 2
  for kv in "$@"; do
    k="${kv%%=*}" v="${kv#*=}"
    if [[ "$v" =~ ^([0-9]+|true|false)$ ]]; then
      K="$k" V="$v" yq -i "$at[strenv(K)] = env(V)" "$f"
    else
      K="$k" V="$v" yq -i "$at[strenv(K)] = strenv(V)" "$f"
    fi
  done
}

# org <name> [<key>=<value>...]: organisation <name> on the list, after the others (origin
# resolve priority ui)
org() {
  local name="$1"
  shift
  _orgs_list
  O="$name" yq -i '.organizations[strenv(O)] = (.organizations[strenv(O)] // {})' "$REPLY"
  O="$name" _orgs_set "$REPLY" '.organizations[strenv(O)]' "$@"
}

# src <org>/<label> [<key>=<value>...]: a source of <org> on the list (origin ref clone); the
# organisation's entry is made when there is none
src() {
  local o="${1%%/*}" l="${1#*/}"
  shift
  _orgs_list
  O="$o" S="$l" yq -i '.organizations[strenv(O)].sources[strenv(S)] = (.organizations[strenv(O)].sources[strenv(S)] // {})' "$REPLY"
  O="$o" S="$l" _orgs_set "$REPLY" '.organizations[strenv(O)].sources[strenv(S)]' "$@"
}

# orgs_github: ANFS_GITHUB and GITSRC_GITHUB at ORGS_REMOTES (file://)
orgs_github() {
  export ANFS_GITHUB="file://${ORGS_REMOTES:-$BATS_TEST_TMPDIR/remotes}"
  GITSRC_GITHUB="$ANFS_GITHUB"
}

# _orgs_git: git as the tests run it (an author, no global config, main)
_orgs_git() {
  GIT_CONFIG_GLOBAL=/dev/null git -c user.name=t -c user.email=t@t -c init.defaultBranch=main -c protocol.file.allow=always "$@"
}

# _orgs_files <dir>: the files on stdin ("<path><TAB><content>", content with \n) written in <dir>
_orgs_files() {
  local d="$1" p c
  [[ ! -t 0 ]] || return 0
  while IFS=$'\t' read -r p c; do
    [[ -n "$p" ]] || continue
    mkdir -p "$d/$(dirname "$p")"
    printf '%b\n' "$c" > "$d/$p"
  done
}

# remote <owner> <repo>: a bare repo at ORGS_REMOTES/<owner>/<repo> (no .git: as origin names it)
# with one commit holding a README and the files on stdin ("<path><TAB><content>"); prints its
# file:// URL. `remote anfs-io .anfs < /dev/null` for none but the README.
remote() {
  local r="${ORGS_REMOTES:-$BATS_TEST_TMPDIR/remotes}" w="$BATS_TEST_TMPDIR/remote-work/$1/$2"
  mkdir -p "$w" "$r/$1"
  _orgs_git -C "$w" init -q
  echo "$1/$2" > "$w/README"
  _orgs_files "$w"
  _orgs_git -C "$w" add -A
  _orgs_git -C "$w" commit -qm init
  _orgs_git clone -q --bare "$w" "$r/$1/$2"
  echo "file://$r/$1/$2"
}

# checkout <org>/<label>: a git repo at ORGS_SOURCES/<org>/<label> with one commit holding the
# files on stdin; prints its path
checkout() {
  local d="${ORGS_SOURCES:-${GITSRC_REPOS_DIR:-$HOME/.local/share/anfs/sources}}/$1"
  mkdir -p "$d"
  _orgs_git -C "$d" init -q
  [[ -e "$d/README" ]] || echo "$1" > "$d/README"
  _orgs_files "$d"
  _orgs_git -C "$d" add -A
  _orgs_git -C "$d" commit -qm init
  echo "$d"
}
