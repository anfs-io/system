#!/usr/bin/env bats
# The source-list writers (lib/anfs/sources.sh's _gitsrc_list_edit: src add, remove, set-url, ssh,
# and rename.sh's list step) change only the entry they touch: the rest of the file (comments,
# quoting, inline {url: ...} maps, order, a commented-out entry) stays byte for byte, so a list
# that is a link into your repo is not left dirty by a round trip (anfs-lssr). A list in a shape
# the line edit does not know is still written, by yq.
# Run: bats packages/anfs/tests/src-list-edit.bats

unset ANFS_WORK ANFS_WORK_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p "$XDG_CONFIG_HOME/anfs" "$XDG_DATA_HOME/anfs/sources" "$XDG_CACHE_HOME" "$T/repo"
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh"
  GITSRC_TOOL=anfs
  GITSRC_USER_LIST="$XDG_CONFIG_HOME/anfs/user.yml"
  GITSRC_SYSTEM_LIST="$XDG_CONFIG_HOME/anfs/system.yml"
  GITSRC_REPOS_DIR="$XDG_DATA_HOME/anfs/sources"
  GITSRC_CACHE_DIR="$XDG_CACHE_HOME/anfs"
  GITSRC_LINK_LOCAL=false
  # a person's list, as rjayroach's is: comments, inline maps, unquoted git@ urls, an entry
  # commented out; a link into their repo
  cat > "$T/repo/user.yml" <<'YML'
# Your anfs sources, highest priority first. One active user source per machine: this one.
# The others are cloned and updated, reached only by full name (<alias>/<name>), never installed
# by a bare name (active: false). Add with: anfs src add [--inactive] <git-url> [alias]
sources:
  me: {url: git@github.com:me/anfs}
  lgat: {url: git@github.com:lgat-io/anfs, active: false}
  # roteoh: {url: git@github.com:maxcole/roteoh-anfs, active: false}
  cnfs: {url: "git@github.com:cnfs-io/anfs", active: false}  # quoted, with a comment
  blk:
    url: 'https://github.com/x/blk'
    active: false
  rws: {url: git@github.com:me/rws-anfs, active: false}
YML
  ln -s "$T/repo/user.yml" "$GITSRC_USER_LIST"
  cp "$T/repo/user.yml" "$T/orig.yml"
}

# The list's diff against the original, without the header lines
changed() { diff "$T/orig.yml" "$T/repo/user.yml" | grep '^[<>]' || true; }

@test "add then remove: byte-identical; the new entry is one line at the end (--top: the start)" {
  gitsrc_add --inactive git@github.com:j9/org.git j9p7org >/dev/null
  [ -L "$GITSRC_USER_LIST" ]
  [ "$(changed)" = "> $(printf '  j9p7org: {url: git@github.com:j9/org.git, active: false}')" ]
  [ "$(tail -1 "$T/repo/user.yml")" = "  j9p7org: {url: git@github.com:j9/org.git, active: false}" ]
  gitsrc_remove j9p7org >/dev/null
  cmp "$T/orig.yml" "$T/repo/user.yml"
  gitsrc_add --top 'https://example.com/a b,c.git' top >/dev/null
  [ "$(sed -n 5p "$T/repo/user.yml")" = '  top: {url: "https://example.com/a b,c.git"}' ]
  [ "$(gitsrc_read_list "$GITSRC_USER_LIST"; echo "${GITSRC_E_NAMES[0]} ${GITSRC_E_URLS[0]}")" = "top https://example.com/a b,c.git" ]
  gitsrc_remove top >/dev/null
  cmp "$T/orig.yml" "$T/repo/user.yml"
}

@test "remove: a block entry goes whole, the commented-out one and the rest stay" {
  gitsrc_remove blk >/dev/null
  [ "$(changed)" = "$(printf "< %s\n< %s\n< %s" '  blk:' "    url: 'https://github.com/x/blk'" '    active: false')" ]
}

@test "set-url: only the url changes, in its own quoting; back again is byte-identical" {
  gitsrc_set_url lgat git@github.com:lgat-io/other >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, active: false}' '  lgat: {url: git@github.com:lgat-io/other, active: false}')" ]
  gitsrc_set_url lgat git@github.com:lgat-io/anfs >/dev/null
  cmp "$T/orig.yml" "$T/repo/user.yml"
  gitsrc_set_url cnfs git@github.com:cnfs-io/x >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  cnfs: {url: "git@github.com:cnfs-io/anfs", active: false}  # quoted, with a comment' '  cnfs: {url: "git@github.com:cnfs-io/x", active: false}  # quoted, with a comment')" ]
  gitsrc_set_url cnfs git@github.com:cnfs-io/anfs >/dev/null
  gitsrc_set_url blk "https://github.com/x/it's" >/dev/null
  [ "$(changed)" = "$(printf "< %s\n> %s" "    url: 'https://github.com/x/blk'" "    url: 'https://github.com/x/it''s'")" ]
  gitsrc_set_url blk https://github.com/x/blk >/dev/null
  cmp "$T/orig.yml" "$T/repo/user.yml"
}

@test "ssh: an https entry is rewritten in place, nothing else" {
  gitsrc_ssh_rewrite_in_file "$GITSRC_USER_LIST" https://github.com/x/blk
  [ "$(changed)" = "$(printf "< %s\n> %s" "    url: 'https://github.com/x/blk'" "    url: 'git@github.com:x/blk'")" ]
}

@test "rename's list step: the key alone changes; back again is byte-identical" {
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/rename.sh"
  _rn_item() { :; }; _rn_disp() { echo "$1"; }
  RN_DRY=false RN_LIST=rename; export RN_OLD=lgat RN_NEW=lgat2
  _rn_step_list
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, active: false}' '  lgat2: {url: git@github.com:lgat-io/anfs, active: false}')" ]
  RN_OLD=lgat2 RN_NEW=lgat _rn_step_list
  cmp "$T/orig.yml" "$T/repo/user.yml"
  RN_LIST=drop RN_OLD=rws _rn_step_list
  [ "$(changed)" = "< $(printf '  rws: {url: git@github.com:me/rws-anfs, active: false}')" ]
}

@test "a list in another shape (a flow map) is still written, by yq" {
  printf 'sources: {a: {url: git@github.com:me/a}}\n' > "$T/repo/user.yml"
  gitsrc_add git@github.com:me/b b >/dev/null
  [ "$(gitsrc_read_list "$GITSRC_USER_LIST"; echo "${GITSRC_E_NAMES[*]}")" = "a b" ]
  [ -L "$GITSRC_USER_LIST" ]
}
