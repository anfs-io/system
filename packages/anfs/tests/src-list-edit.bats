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
  GITSRC_LIST="$XDG_CONFIG_HOME/anfs/sources.yml"
  GITSRC_DEFAULT_LIST=""
  GITSRC_REPOS_DIR="$XDG_DATA_HOME/anfs/sources"
  GITSRC_CACHE_DIR="$XDG_CACHE_HOME/anfs"
  GITSRC_LINK_LOCAL=false
  # a person's list, as rjayroach's is: comments, inline maps, unquoted git@ urls, an entry
  # commented out; a link into their repo
  cat > "$T/repo/sources.yml" <<'YML'
# Your anfs sources, highest priority first. One source a bare name reaches per machine: this one.
# The others are cloned and updated, reached only by full name (<alias>/<name>), never installed
# by a bare name (resolve: explicit). Add with: anfs src add [--explicit] <git-url> [alias]
sources:
  me: {url: git@github.com:me/anfs}
  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit}
  # roteoh: {url: git@github.com:maxcole/roteoh-anfs, resolve: explicit}
  cnfs: {url: "git@github.com:cnfs-io/anfs", resolve: explicit}  # quoted, with a comment
  blk:
    url: 'https://github.com/x/blk'
    resolve: explicit
  rws: {url: git@github.com:me/rws-anfs, resolve: explicit}
YML
  ln -s "$T/repo/sources.yml" "$GITSRC_LIST"
  cp "$T/repo/sources.yml" "$T/orig.yml"
}

# The list's diff against the original, without the header lines
changed() { diff "$T/orig.yml" "$T/repo/sources.yml" | grep '^[<>]' || true; }

@test "add then remove: byte-identical; the new entry is one line at the end (--top: the start)" {
  gitsrc_add --explicit git@github.com:j9/org.git j9p7org >/dev/null
  [ -L "$GITSRC_LIST" ]
  [ "$(changed)" = "> $(printf '  j9p7org: {url: git@github.com:j9/org.git, resolve: explicit}')" ]
  [ "$(tail -1 "$T/repo/sources.yml")" = "  j9p7org: {url: git@github.com:j9/org.git, resolve: explicit}" ]
  gitsrc_remove j9p7org >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
  gitsrc_add --top 'https://example.com/a b,c.git' top >/dev/null
  [ "$(sed -n 5p "$T/repo/sources.yml")" = '  top: {url: "https://example.com/a b,c.git"}' ]
  [ "$(gitsrc_read_list "$GITSRC_LIST"; echo "${GITSRC_E_NAMES[0]} ${GITSRC_E_URLS[0]}")" = "top https://example.com/a b,c.git" ]
  gitsrc_remove top >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
}

@test "remove: a block entry goes whole, the commented-out one and the rest stay" {
  gitsrc_remove blk >/dev/null
  [ "$(changed)" = "$(printf "< %s\n< %s\n< %s" '  blk:' "    url: 'https://github.com/x/blk'" '    resolve: explicit')" ]
}

@test "set-url: only the url changes, in its own quoting; back again is byte-identical" {
  gitsrc_set_url lgat git@github.com:lgat-io/other >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit}' '  lgat: {url: git@github.com:lgat-io/other, resolve: explicit}')" ]
  gitsrc_set_url lgat git@github.com:lgat-io/anfs >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
  gitsrc_set_url cnfs git@github.com:cnfs-io/x >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  cnfs: {url: "git@github.com:cnfs-io/anfs", resolve: explicit}  # quoted, with a comment' '  cnfs: {url: "git@github.com:cnfs-io/x", resolve: explicit}  # quoted, with a comment')" ]
  gitsrc_set_url cnfs git@github.com:cnfs-io/anfs >/dev/null
  gitsrc_set_url blk "https://github.com/x/it's" >/dev/null
  [ "$(changed)" = "$(printf "< %s\n> %s" "    url: 'https://github.com/x/blk'" "    url: 'https://github.com/x/it''s'")" ]
  gitsrc_set_url blk https://github.com/x/blk >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
}

@test "ssh: an https entry is rewritten in place, nothing else" {
  gitsrc_ssh_rewrite_in_file "$GITSRC_LIST" https://github.com/x/blk
  [ "$(changed)" = "$(printf "< %s\n> %s" "    url: 'https://github.com/x/blk'" "    url: 'git@github.com:x/blk'")" ]
}

@test "rename's list step: the key alone changes; back again is byte-identical" {
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/rename.sh"
  _rn_item() { :; }; _rn_disp() { echo "$1"; }
  RN_DRY=false RN_LIST=rename; export RN_OLD=lgat RN_NEW=lgat2
  _rn_step_list
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit}' '  lgat2: {url: git@github.com:lgat-io/anfs, resolve: explicit}')" ]
  RN_OLD=lgat2 RN_NEW=lgat _rn_step_list
  cmp "$T/orig.yml" "$T/repo/sources.yml"
  RN_LIST=drop RN_OLD=rws _rn_step_list
  [ "$(changed)" = "< $(printf '  rws: {url: git@github.com:me/rws-anfs, resolve: explicit}')" ]
}

@test "a list in another shape (a flow map) is still written, by yq" {
  printf 'sources: {a: {url: git@github.com:me/a}}\n' > "$T/repo/sources.yml"
  gitsrc_add git@github.com:me/b b >/dev/null
  [ "$(gitsrc_read_list "$GITSRC_LIST"; echo "${GITSRC_E_NAMES[*]}")" = "a b" ]
  [ -L "$GITSRC_LIST" ]
}

@test "set-priority, set-resolve, set-ref: one key of an inline entry changes; --unset back is byte-identical" {
  gitsrc_set_priority lgat 4 >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit}' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit, priority: 4}')" ]
  gitsrc_set_priority --unset lgat >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
  gitsrc_set_resolve lgat auto >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: explicit}' '  lgat: {url: git@github.com:lgat-io/anfs, resolve: auto}')" ]
  gitsrc_set_resolve lgat explicit >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
  gitsrc_set_ref me v1 >/dev/null
  [ "$(changed)" = "$(printf '< %s\n> %s' '  me: {url: git@github.com:me/anfs}' '  me: {url: git@github.com:me/anfs, ref: v1}')" ]
  gitsrc_set_ref --unset me >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
}

@test "an override of a lower layer's source is one line at the end, gone again when emptied" {
  GITSRC_DEFAULT_LIST="$T/default.yml"
  printf 'sources:\n  core: {url: https://github.com/anfs-io/system}\n' > "$GITSRC_DEFAULT_LIST"
  gitsrc_set_priority core 10 >/dev/null
  [ "$(changed)" = "> $(printf '  core: {priority: 10}')" ]
  gitsrc_set_ref core v2 >/dev/null
  [ "$(changed)" = "> $(printf '  core: {priority: 10, ref: v2}')" ]
  gitsrc_set_ref --unset core >/dev/null
  gitsrc_set_priority --unset core >/dev/null
  cmp "$T/orig.yml" "$T/repo/sources.yml"
}
