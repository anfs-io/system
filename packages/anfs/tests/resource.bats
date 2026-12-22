#!/usr/bin/env bats
# lib/anfs/resource.sh: the resource standard's type-free parts, for a made-up type (widgets/,
# widget.yml, the tool wgm): addresses across sources, live links, the install record with --by.
# Temp HOME, sources in the test's temp directory; no network.
# Run: timeout 300 bats packages/anfs/tests/resource.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's
load not  # not <command>: tests/not.bash

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home" ANFS_LOG=off
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_SOURCES_HOME
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources"
  source "$LIB/paths.sh"
  source "$LIB/log.sh"
  source "$LIB/sources.sh"
  source "$LIB/resolve.sh"
  source "$LIB/resource.sh"
  anfs_gitsrc_env
  anfs_res_type widgets widget.yml wgm
  REC="$T/state/widgets.yml"
}

# The organisation <name> (resolve: auto), its default source at $T/srcs/<name>, checked out
# (linked) at sources/<name>/anfs; its origin <url> when given, else that directory
src() {
  local f="$HOME/.config/anfs/organizations.yml"
  mkdir -p "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1"
  ln -sfn "$T/srcs/$1" "$HOME/.local/share/anfs/sources/$1/anfs"
  [[ -s "$f" ]] || echo 'organizations: {}' > "$f"
  O="$1" U="${2:-$T/srcs/$1}" yq -i '.organizations[strenv(O)] = {"resolve": "auto", "sources": {"anfs": {"origin": strenv(U)}}}' "$f"
}
# A widget <name> in organisation <org>
w() { mkdir -p "$T/srcs/$1/widgets/$2"; echo "name: $2" > "$T/srcs/$1/widgets/$2/widget.yml"; }

@test "type: the word for messages is the kind less its s, or given; an undeclared kind is refused" {
  [ "${_ANFS_RES_WORD[widgets]}" = widget ]
  anfs_res_type people person.yml hrm person
  [ "${_ANFS_RES_WORD[people]} ${_ANFS_RES_TOOL[people]} ${_ANFS_RES_MARKER[people]}" = "person hrm person.yml" ]
  not anfs_res_parse gadgets top/a
  [ "$ANFS_RES_ERR" = "not a declared resource type: 'gadgets'" ]
  run anfs_res_type "" x y
  [ "$status" -eq 64 ]
  # sourced again, the table stays
  source "$LIB/resource.sh"
  [ "${_ANFS_RES_MARKER[widgets]}" = widget.yml ]
}

@test "parse: source/name and a bare name are a source's; repo[:name] is an address; the interception" {
  src top git@github.com:org/top.git
  src low
  w top a
  w low a
  w low b
  mkdir -p "$T/srcs/low/widgets/nomarker"
  anfs_res_parse widgets top/a
  [ "$ANFS_RES_HOW $ANFS_RES_NAME $ANFS_RES_SRC $ANFS_RES_ADDR $ANFS_RES_SHADOWED" = "link a top top/a low" ]
  [ "$ANFS_RES_DIR" = "$T/srcs/top/widgets/a" ]
  anfs_res_parse widgets a
  [ "$ANFS_RES_ADDR $ANFS_RES_SHADOWED" = "top/a low" ]
  anfs_res_parse widgets low/a
  [ "$ANFS_RES_ADDR|$ANFS_RES_SHADOWED" = "low/a|" ]
  anfs_res_parse widgets b
  [ "$ANFS_RES_HOW $ANFS_RES_ADDR" = "link low/b" ]
  anfs_res_parse widgets owner/repo
  [ "$ANFS_RES_HOW|$ANFS_RES_NAME|$ANFS_RES_REPO|$ANFS_RES_ADDR|$ANFS_RES_SRC" = "address|*|owner/repo|owner/repo|" ]
  anfs_res_parse widgets git@gitlab.com:o/r:one
  [ "$ANFS_RES_HOW|$ANFS_RES_NAME|$ANFS_RES_REPO" = "address|one|git@gitlab.com:o/r" ]
  # intercepted: the repo is a source's, or the name is one a source has
  anfs_res_parse widgets https://github.com/org/top.git:a
  [ "$ANFS_RES_HOW $ANFS_RES_ADDR $ANFS_RES_REPO" = "link top/a " ]
  anfs_res_parse widgets someone/else:b
  [ "$ANFS_RES_HOW $ANFS_RES_ADDR" = "link low/b" ]
  # what names nothing, in the type's words
  not anfs_res_parse widgets org/top
  [ "$ANFS_RES_ERR" = "org/top is the source top: name its widgets (top/<name>, or wgm install top/)" ]
  not anfs_res_parse widgets org/top:zz
  [ "$ANFS_RES_ERR" = "no widget 'zz' in top (the source org/top:zz names)" ]
  not anfs_res_parse widgets top/nope
  [ "$ANFS_RES_ERR" = "no widget 'nope' in top" ]
  not anfs_res_parse widgets nomarker
  [ "$ANFS_RES_ERR" = "no source has a widget 'nomarker' (anfs source list)" ]
  not anfs_res_parse widgets "a b"
  [ "$ANFS_RES_ERR" = "not a widget address: 'a b'" ]
  not anfs_res_parse widgets ""
}

@test "parse and list keep the caller's sources (its own kind loaded)" {
  src top
  w top a
  mkdir -p "$T/srcs/top/gadgets/g"
  anfs_sources gadgets
  local before="${ANFS_SRC_KIND} ${ANFS_SRC_KDIRS[*]}"
  anfs_res_parse widgets a
  anfs_res_list widgets >/dev/null
  [ "${ANFS_SRC_KIND} ${ANFS_SRC_KDIRS[*]}" = "$before" ]
}

@test "list: every source's resources in priority order, the shadowed listed again; by source" {
  src top
  src low
  w top a
  w low a
  w low b
  mkdir -p "$T/srcs/low/widgets/nomarker"
  run anfs_res_list widgets
  [ "$output" = "top|a|$T/srcs/top/widgets/a"$'\n'"low|a|$T/srcs/low/widgets/a"$'\n'"low|b|$T/srcs/low/widgets/b" ]
  run anfs_res_list widgets low
  [ "${#lines[@]}" -eq 2 ]
}

@test "link, state, unlink: one relative link per place, live; in the way stays; unlink only its own" {
  src acme
  w acme a
  local d="$T/srcs/acme/widgets/a" p1="$HOME/.widgets" p2="$HOME/.other/widgets"
  [ "$(anfs_res_link_state a "$d" "$p1" "$p2")" = missing ]
  anfs_res_link a "$d" "$p1" "$p2"
  [ ${#ANFS_RES_MADE[@]} -eq 2 ]
  [[ "$(readlink "$p1/a")" != /* ]]
  [ "$(cd -P "$p2/a" && pwd)" = "$d" ]
  echo more > "$d/extra"
  [ -f "$p1/a/extra" ]
  [ "$(anfs_res_link_state a "$d" "$p1" "$p2")" = ok ]
  # again: nothing made
  anfs_res_link a "$d" "$p1" "$p2"
  [ ${#ANFS_RES_MADE[@]} -eq 0 ]
  rm "$p2/a"
  [ "$(anfs_res_link_state a "$d" "$p1" "$p2")" = partial ]
  # something else at the first place: replaced, and a link there fails
  rm "$p1/a"; mkdir "$p1/a"
  [ "$(anfs_res_link_state a "$d" "$p1" "$p2")" = replaced ]
  not anfs_res_link a "$d" "$p1" "$p2"
  [[ "${ANFS_RES_BLOCKED[0]}" == "$p1/a"$'\t'"in the way" ]]
  [ -L "$p2/a" ]
  anfs_res_unlink widgets a "$d" "$p1" "$p2"
  [ "${ANFS_RES_GONE[*]}" = "$p2/a" ]
  [ -d "$p1/a" ]
  # without a dir: any link into a source's widgets/<name>, dangling too; another link stays
  anfs_res_link a "$d" "$p2"
  mkdir -p "$T/elsewhere/a" "$HOME/.third"
  ln -s "$T/elsewhere/a" "$HOME/.third/a"
  rm -rf "$d"
  [ "$(anfs_res_link_state a "$d" "$p2")" = "missing src" ]
  anfs_res_unlink widgets a "" "$p2" "$HOME/.third"
  [ ! -L "$p2/a" ] && [ -L "$HOME/.third/a" ]
  not anfs_res_link ../x "$T" "$p1"
}

@test "a dangling link (the resource moved) is replaced by link" {
  src acme
  w acme a
  w acme b
  local p="$HOME/.widgets"
  anfs_res_link a "$T/srcs/acme/widgets/b" "$p"
  rm -rf "$T/srcs/acme/widgets/b"
  anfs_res_link a "$T/srcs/acme/widgets/a" "$p"
  [ "$(cd -P "$p/a" && pwd)" = "$T/srcs/acme/widgets/a" ]
}

@test "claim: --by as one claim word, manual when not given" {
  declare -gA CLI_OPT=()
  anfs_res_claim
  [ "$ANFS_RES_CLAIM" = manual ]
  CLI_OPT[by]=stack:anfs/system
  anfs_res_claim
  [ "$ANFS_RES_CLAIM" = stack:anfs/system ]
  CLI_OPT[by]=""
  run anfs_res_claim
  [ "$status" -eq 2 ]
  CLI_OPT[by]="two words"
  not anfs_res_claim
  [ "$ANFS_RES_ERR" = "--by takes one word (letters, digits, : / . _ @ + -), not 'two words'" ]
}

@test "record: put, who asks, asked addresses; unclaim keeps it while someone asks; del" {
  anfs_res_rec_put "$REC" widgets acme/a a link /d/a manual acme/a abc123 user
  [ "$(yq -r '.widgets[0] | keys | join(",")' "$REC")" = "address,asked,name,how,scope,dir,by,installed_at,ref" ]
  # each put writes the entry whole, from what it is given
  anfs_res_rec_put "$REC" widgets acme/a a link /d/a stack:x/y org/acme:a abc123
  [ "$(yq -r '.widgets[0] | keys | join(",")' "$REC")" = "address,asked,name,how,dir,by,installed_at,ref" ]
  anfs_res_rec_put "$REC" widgets owner/repo '*' fetch owner/repo manual "" v1
  [ "$(yq -r '.widgets[1] | keys | join(",")' "$REC")" = "address,asked,name,how,repo,by,installed_at,version" ]
  run anfs_res_rec_rows "$REC" widgets
  [ "${lines[0]}" = "acme/a|a|link|/d/a|manual,stack:x/y" ]
  [ "${lines[1]}" = "owner/repo|*|fetch|owner/repo|manual" ]
  run anfs_res_rec_rows "$REC" widgets full
  [ "${lines[0]}" = "acme/a|a|link|/d/a|manual,stack:x/y|acme/a,org/acme:a|abc123" ]
  [ "$(anfs_res_rec_unclaim "$REC" widgets acme/a manual)" = stack:x/y ]
  [ -z "$(anfs_res_rec_unclaim "$REC" widgets acme/a stack:x/y)" ]
  anfs_res_rec_del "$REC" widgets acme/a
  not anfs_res_rec_get "$REC" widgets acme/a
  anfs_res_rec_get "$REC" widgets owner/repo
  # a missing record: no rows, nothing to unclaim
  [ -z "$(anfs_res_rec_rows "$T/none.yml" widgets)" ]
  not anfs_res_rec_rows "$REC" 'x | del(.)'
}

@test "record: installed_at stays the first; the legacy hand reads and is dropped as manual" {
  mkdir -p "${REC%/*}"
  printf 'widgets:\n  - {address: acme/a, name: a, how: link, dir: /d, by: [hand], installed_at: "2020-01-01T00:00:00Z"}\n' > "$REC"
  [ "$(anfs_res_rec_get "$REC" widgets acme/a)" = "acme/a|a|link|/d|manual" ]
  anfs_res_rec_put "$REC" widgets acme/a a link /d manual
  [ "$(yq -r '.widgets[0] | [.installed_at, (.by | join(","))] | join(" ")' "$REC")" = "2020-01-01T00:00:00Z manual" ]
  [ -z "$(anfs_res_rec_unclaim "$REC" widgets acme/a hand)" ]
}

@test "record: find by address, an asked address, the tool's canonical form, or the name; move" {
  anfs_res_rec_put "$REC" widgets acme/a a link /d/a manual org/acme:a
  canon() { [[ "$1" == "A" ]] && echo acme/a; }
  [ "$(anfs_res_rec_find "$REC" widgets acme/a)" = "acme/a|a|link|/d/a|manual" ]
  [ "$(anfs_res_rec_find "$REC" widgets org/acme:a | cut -d'|' -f1)" = acme/a ]
  [ "$(anfs_res_rec_find "$REC" widgets A canon | cut -d'|' -f1)" = acme/a ]
  not anfs_res_rec_find "$REC" widgets A
  [ "$(anfs_res_rec_find "$REC" widgets a | cut -d'|' -f1)" = acme/a ]
  anfs_res_rec_move "$REC" widgets acme/a other/a /d2/a def456
  [ "$(yq -r '.widgets[0] | [.address, .dir, .ref, (.asked | join(","))] | join(" ")' "$REC")" = "other/a /d2/a def456 acme/a,org/acme:a" ]
  [ "$(anfs_res_rec_find "$REC" widgets acme/a | cut -d'|' -f1)" = other/a ]
}

@test "ref: the commit of the checkout a resource is in; nothing outside one" {
  src acme
  w acme a
  git -C "$T/srcs/acme" init -q
  git -C "$T/srcs/acme" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x
  [ "$(anfs_res_ref "$T/srcs/acme/widgets/a")" = "$(git -C "$T/srcs/acme" rev-parse --short HEAD)" ]
  mkdir -p "$T/plain"
  [ -z "$(anfs_res_ref "$T/plain")" ]
  [ -z "$(anfs_res_ref "$T/none")" ]
}
