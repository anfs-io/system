#!/usr/bin/env bats
# dsm's glossaries (FORMAT.md 2.13): the store's developers' GLOSSARY.md (type glossary, at its root,
# dsm new doc --type glossary), a consumers' glossary in a repository of its tree
# (docs/concepts/glossary.md, or glossary.consumers), [lint: glossary] (the shape, a term in one
# glossary only, an avoided word never a term, Decided and See resolve) and [lint: vocabulary] (an
# avoided word in an open item, a unit, a standard, a guide or a consumers' page; its severity
# glossary.vocabulary's, info listed with --info). The fixture is store acme's, its tree ~/kernel.
# Run: bats packages/dsm/tests/glossary.bats </dev/null

load helper

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/.anfs/store.yml "format: \"2.1\"\n"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. The words\n\n*Decided 2026-12-01 by human:person.*\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\n" "# One\n\nThe words.\n"
  item acme-d0n3-old "id: acme-d0n3\ntitle: Old\nkind: plan\nstate: done\nunit: alpha\n" "# Old\n\nThe Resource hub was here.\n"
  file docs/GLOSSARY.md "---\ntype: glossary\ntitle: Glossary\n---\n\n# Glossary\n\nFor developers.\n\n## The store\n\n### item\n\nOne piece of work, one file.\n\n- Old names: plan directory\n- Decided: [D1](units/alpha.md#d1), acme-k3q7\n\n### voice\n\nA named agent. Each session is one sitting of it.\n\n- Avoid: agent instance\n"
  repo kernel
  file kernel/docs/README.md "# Docs\n\nThe Help pages.\n"
  file kernel/docs/concepts/sources.md "# Sources\n\nA source.\n"
  file kernel/docs/concepts/glossary.md "# Glossary\n\nThe words you meet.\n\n### Help\n\nThe documentation in the dashboard.\n\n- Avoid: Resource hub, resources page\n- See: [Sources](sources.md)\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/kernel]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm unit sync >/dev/null
  git -C "$HOME/docs" commit -qam sync
}

@test "glossary: GLOSSARY.md at the root is a document of type glossary; both glossaries lint clean" {
  run dsm doc --type glossary
  [ "$status" -eq 0 ]
  [[ "$output" == *$'GLOSSARY.md\tglossary'* ]]
  run dsm lint
  [ "$status" -eq 0 ]
  [[ "$output" == *clean* ]]
}

@test "lint glossary: no definition, more than two sentences, more than a glossary holds, a consumers' term with history" {
  printf '\n### ensemble\n\n### section\n\nA machine. Its agents sit together. On one host.\n\nAnd a second paragraph.\n' >> GLOSSARY.md
  printf '\n### kind\n\nA resource'"'"'s type, e.g. a package.\n\n- Decided: acme-k3q7\n' >> "$HOME/kernel/docs/concepts/glossary.md"
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *$'GLOSSARY.md\t'*$'\tglossary\terror\tensemble: no definition'* ]]
  [[ "$output" == *$'glossary\twarning\tsection: its definition is 3 sentences: at most two'* ]]
  [[ "$output" == *$'glossary\twarning\tsection: more than its definition and its fields'* ]]
  # e.g. is no sentence's end
  [[ "$output" != *"kind: its definition"* ]]
  [[ "$output" == *$'~/kernel/docs/concepts/glossary.md\t'*$'\tglossary\twarning\tkind: Decided and Old names are history'* ]]
}

@test "lint glossary: a term twice, a term in both glossaries, an avoided word that is a term" {
  printf '\n### Item\n\nAgain.\n\n### help\n\nThe store'"'"'s help.\n\n### agent instance\n\nA run.\n' >> GLOSSARY.md
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *$'glossary\terror\tItem again (line 12): a term is defined once'* ]]
  [[ "$output" == *$'glossary\terror\tHelp is a term of GLOSSARY.md too'* ]]
  [[ "$output" == *$'glossary\terror\tvoice: it avoids agent instance, which is a term (GLOSSARY.md:'* ]]
}

@test "lint glossary: Decided and See resolve" {
  printf '\n### unit\n\nA group of items.\n\n- Decided: [D7](units/alpha.md#d7), acme-zzzz, units/none.md, other-abcd\n' >> GLOSSARY.md
  printf '\n### source\n\nA repo.\n\n- See: [nowhere](nowhere.md), [Sources](sources.md#x)\n' >> "$HOME/kernel/docs/concepts/glossary.md"
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *"unit: Decided: units/alpha.md#d7 is no file or unit decision of the store"* ]]
  [[ "$output" == *"unit: Decided: acme-zzzz is no item"* ]]
  [[ "$output" == *"unit: Decided: units/none.md is no file"* ]]
  # another store's id is not this rule's
  [[ "$output" != *other-abcd* ]]
  [[ "$output" == *"source: See: nowhere.md: no such file"* ]]
  [[ "$output" != *"sources.md#x"* ]]
}

@test "lint vocabulary: an avoided word in an open item, a unit, a guide and a consumers' page; not in code, links, quotes, a done item" {
  item acme-n3w0-new "id: acme-n3w0\ntitle: New\nkind: idea\nstate: draft\n" "# New\n\nOpen the resource hub.\n\nNot \`Resource hub\`, nor [Resource hub](../README.md), nor \"the resource hub\".\n\n> the resource hub, quoted\n\n\`\`\`\nresource hub\n\`\`\`\n"
  printf '\nEach agent instance works.\n' >> units/alpha.md
  file docs/guides/words.md "---\ntype: guide\ntitle: Words\n---\n\n# Words\n\nTwo agent instances.\n"
  printf '\nOpen the Resources page.\n' >> "$HOME/kernel/docs/README.md"
  run dsm lint
  [ "$status" -eq 2 ]
  [[ "$output" == *$'items/acme-n3w0-new.md\t11\tvocabulary\twarning\tresource hub: a glossary avoids it (the term is Help)'* ]]
  [ "$(grep -c 'acme-n3w0.*vocabulary' <<< "$output")" -eq 1 ]
  [[ "$output" == *$'units/alpha.md\t'*$'\tvocabulary\twarning\tagent instance'* ]]
  [[ "$output" == *$'guides/words.md\t'*$'\tvocabulary\twarning\tagent instance'* ]]
  [[ "$output" == *$'~/kernel/docs/README.md\t'*$'\tvocabulary\twarning\tresources page'* ]]
  [[ "$output" != *acme-d0n3* ]]
}

@test "lint vocabulary: glossary.vocabulary info is counted and listed with --info only, never an exit; off reads nothing; a wrong value is an error" {
  item acme-n3w0-new "id: acme-n3w0\ntitle: New\nkind: idea\nstate: draft\n" "# New\n\nOpen the resource hub.\n"
  printf 'glossary:\n  vocabulary: info\n' >> .anfs/store.yml
  run dsm lint
  [ "$status" -eq 0 ]
  [[ "$output" == *"clean"*"1 info: dsm lint --info"* ]]
  [[ "$output" != *$'\tvocabulary\t'* ]]
  run dsm lint --info
  [ "$status" -eq 0 ]
  [[ "$output" == *$'vocabulary\tinfo\tresource hub'* ]]
  sed -i.bak 's/vocabulary: info/vocabulary: off/' .anfs/store.yml && rm -f .anfs/store.yml.bak
  run dsm lint
  [ "$status" -eq 0 ]
  [[ "$output" != *"info"* ]]
  sed -i.bak 's/vocabulary: off/vocabulary: loud/' .anfs/store.yml && rm -f .anfs/store.yml.bak
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *"glossary: vocabulary: warning, info or off"* ]]
}

@test "glossary.consumers: the tree's consumers' glossary elsewhere" {
  mkdir -p "$HOME/kernel/guide"
  mv "$HOME/kernel/docs/concepts/glossary.md" "$HOME/kernel/guide/words.md"
  sed -i.bak 's|(sources.md)|(../docs/concepts/sources.md)|' "$HOME/kernel/guide/words.md" && rm -f "$HOME/kernel/guide/words.md.bak"
  printf '\n### Help\n\nAgain.\n' >> GLOSSARY.md
  run dsm lint
  [[ "$output" != *"a term of"* ]]
  printf 'glossary:\n  consumers: guide/words.md\n' >> .anfs/store.yml
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *$'~/kernel/guide/words.md\t5\tglossary\terror\tHelp is a term of GLOSSARY.md too'* ]]
}

@test "lint doc-type: type glossary elsewhere than GLOSSARY.md, and GLOSSARY.md typed otherwise" {
  file docs/notes/words.md "---\ntype: glossary\ntitle: Words\n---\n\n# Words\n"
  sed -i.bak 's/^type: glossary/type: note/' GLOSSARY.md && rm -f GLOSSARY.md.bak
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *$'notes/words.md\t1\tdoc-type\terror\ttype: glossary: a store'"'"'s glossary is GLOSSARY.md at its root'* ]]
  [[ "$output" == *$'GLOSSARY.md\t1\tdoc-type\terror\ttype: note: GLOSSARY.md is the store'"'"'s glossary'* ]]
}

@test "new doc --type glossary: GLOSSARY.md at the root, its shape's first lines; a second is refused" {
  git rm -q GLOSSARY.md && git commit -qm gone
  run dsm new doc --type glossary "Glossary"
  [ "$status" -eq 0 ]
  [[ "$output" == *"/docs/GLOSSARY.md"* ]]
  run cat GLOSSARY.md
  [[ "$output" == *$'type: glossary\ntitle: "Glossary"'* ]]
  [[ "$output" == *"### <term>"* && "$output" == *"- Avoid:"* ]]
  run dsm new doc --type glossary "Glossary"
  [ "$status" -eq 73 ]
}
