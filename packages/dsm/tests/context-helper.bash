# Shared setup for dsm's context tests (dsm context gather|show|update|render: context/; cxm's
# helper moved, beret 1z8u88k7lm).
#
# The facts' helper first (facts-helper.bash: a HOME in the test's temp directory, this
# checkout's dsm, wim, quire, ppm and stm, the sources, the fixture acme: its store and a code repo,
# in the window 00:00 → 06:00 of 15 Dec 2026, +08). Then acme's space.yml in a source (~/src,
# linked into the space as wsm links it), with its AGENTS.md, committed. No agent, no model.

load facts-helper

context_setup() {
  facts_setup || return 1  # stopped: nothing of the caller's written (vjrs9p6vf0)
  acme || return 1
  local d="$HOME/spaces/acme"
  mkdir -p "$HOME/src/spaces/acme"
  { printf 'id: acmeid0001\n'; cat "$d/space.yml"; } > "$HOME/src/spaces/acme/space.yml"
  rm -f "$d/space.yml"
  ln -s "$HOME/src/spaces/acme/space.yml" "$d/space.yml"
  printf '# acme\n\nacme makes the API and the CLI that people use to reach it.\n\n## Rules\n\n- one\n' > "$HOME/src/spaces/acme/AGENTS.md"
  git init -q -b main "$HOME/src"
  git -C "$HOME/src" add -A
  git -C "$HOME/src" commit -q -m source
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

# The schemas as the test says: the catalog's source anfs/kernel made a copy of this checkout's
# schemas/, then anfs/context's <file> (schema.json or schema.yml) through the yq expression <expr>
context_schema_as() {
  local k="$HOME/kernel-copy" f="$1" expr="$2"
  if [[ ! -d "$k/schemas" ]]; then
    mkdir -p "$k"
    cp -R "$CORE/schemas" "$k/schemas"
    ln -sfn "$k" "$HOME/.local/share/anfs/sources/anfs/kernel"
  fi
  case "$f" in
    *.json) yq -p json -o json "$expr" "$CORE/schemas/context/$f" > "$k/schemas/context/$f" ;;
    *) yq "$expr" "$CORE/schemas/context/$f" > "$k/schemas/context/$f" ;;
  esac
}
