#!/usr/bin/env bats
# A skill's skill.yml schemas: (beret, 1z8u88k7lm, Decided 7): the schemas of the records it
# writes. When the skill is installed into a space (its psm.skills, wsm install), psm has dsm add
# each one the space's store lacks (psm __schemas <space>: dsm schema add); removing the skill
# removes nothing. psm validate checks each resolves (dsm schema resolve). dsm is a stub here, a
# log of what it is asked (its own suite, store-schemas.bats, holds what schema add does).
# Run: timeout 300 bats packages/psm/tests/schemas.bats </dev/null

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  PSM="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.local/bin/psm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  HOME="$T/home"
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME _ANFS_SOURCES_DIR
  unset ANFS_PSM_CONFIG_HOME ANFS_PSM_DATA_HOME ANFS_PSM_STATE_HOME ANFS_PSM_CACHE_HOME ANFS_PPM_STATE_HOME
  export HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  export ANFS_LOG=off
  [[ "$HOME" == "$T"/* ]] || return 1
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$T/bin"
  export ANFS_LIB="$(cd "$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)" && pwd)"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && { echo "[]"; exit 0; }\n' > "$T/bin/skills"
  # dsm: a log of its calls; schema list --store answers $DSM_HAVE (the store's schemas),
  # schema resolve refuses anfs/missing
  cat > "$T/bin/dsm" <<'STUB'
#!/usr/bin/env bash
echo "dsm $*" >> "$DSM_LOG"
case "$1 $2" in
  "schema list") printf '%s\n' "${DSM_HAVE:-[]}" ;;
  "schema resolve") for a in "${@:3}"; do [[ "$a" != anfs/missing ]] || { echo "dsm: anfs/missing: no source has it" >&2; exit 1; }; done ;;
  "schema add") echo "dsm: added ${*:4}" >&2 ;;
esac
STUB
  chmod +x "$T/bin/skills" "$T/bin/dsm"
  export DSM_LOG="$T/dsm.log" PATH="$T/bin:$PATH"
  mkdir -p "$T/srcs/acme" "$HOME/.local/share/anfs/sources/acme"
  ln -sfn "$T/srcs/acme" "$HOME/.local/share/anfs/sources/acme/anfs"
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$T/srcs/acme" > "$HOME/.config/anfs/machine.yml"
  skill weekly 'kind: original\nversion: 0.1.0\nschemas: [anfs/report]\nsettings: {reads: [space], since: 7d}\n'
  skill digest 'kind: original\nversion: 0.1.0\nschemas: [anfs/report, acme/digest]\n'
  skill plain 'kind: original\nversion: 0.1.0\n'
}

skill() {
  mkdir -p "$T/srcs/acme/skills/$1"
  printf -- '---\nname: %s\ndescription: test\n---\n' "$1" > "$T/srcs/acme/skills/$1/SKILL.md"
  printf '%b' "$2" > "$T/srcs/acme/skills/$1/skill.yml"
}

psm() { "$PSM" "$@"; }

@test "__schemas: the skills' schemas the store lacks, added by dsm at once; each named with its skills" {
  export DSM_HAVE='[{"schema":"anfs/item","status":"ok"}]'
  run --separate-stderr psm __schemas acme/technical <<< $'acme/weekly\nacme/digest\nacme/plain'
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$output" = $'anfs/report\tacme/weekly acme/digest\nacme/digest\tacme/digest' ]
  grep -qxF 'dsm schema list --store acme/technical --json' "$DSM_LOG"
  grep -qxF 'dsm schema add acme/technical anfs/report acme/digest' "$DSM_LOG"
}

@test "__schemas: the store has them: dsm adds nothing; a skill that names none asks dsm nothing" {
  export DSM_HAVE='[{"schema":"anfs/report","status":"ok"},{"schema":"acme/digest","status":"ok"}]'
  run --separate-stderr psm __schemas acme/technical <<< $'acme/digest'
  [ "$status" -eq 0 ]
  ! grep -q 'schema add' "$DSM_LOG"
  rm -f "$DSM_LOG"
  run --separate-stderr psm __schemas acme/technical <<< $'acme/plain\nowner/repo:other'
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ ! -e "$DSM_LOG" ]
}

@test "__schemas -n: dsm's plan (schema add -n); a usage error without a space" {
  run --separate-stderr psm __schemas -n acme/technical <<< acme/weekly
  [ "$status" -eq 0 ]
  grep -qxF 'dsm schema add acme/technical anfs/report -n' "$DSM_LOG"
  run --separate-stderr psm __schemas < /dev/null
  [ "$status" -eq 64 ]
}

@test "removing a skill removes nothing from the store: remove never asks dsm" {
  psm install -y acme/weekly >/dev/null 2>&1
  rm -f "$DSM_LOG"
  run --separate-stderr psm remove -y acme/weekly
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ ! -e "$DSM_LOG" ] || ! grep -q 'schema remove' "$DSM_LOG"
}

@test "validate: schemas: and settings: as skill.schema.yml says; each schema resolved by dsm; one it refuses fails" {
  run --separate-stderr psm validate acme/weekly --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '.[] | select(.rule == "schemas") | .status' <<< "$output")" = ok ]
  [ "$(jq -r '[.[] | select(.rule == "skill.yml") | .status] | unique | join(" ")' <<< "$output")" = ok ]
  skill bad 'kind: original\nschemas: [anfs/missing]\n'
  run --separate-stderr psm validate acme/bad --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '.[] | select(.rule == "schemas") | .status' <<< "$output")" = fail ]
  skill worse 'kind: original\nschemas: [report]\n'
  run --separate-stderr psm validate acme/worse --json
  [ "$status" -eq 1 ]
  [[ "$(jq -r '.[] | select(.rule == "skill.yml") | .detail' <<< "$output")" == *"schemas"* ]]
}
