#!/usr/bin/env bats
# dsm's glossaries (FORMAT.md 2.13): the store's developers' GLOSSARY.md (type glossary, at its root,
# dsm document create --kind glossary), a consumers' glossary in a repository of its tree
# (docs/concepts/glossary.md, or glossary.consumers), [lint: glossary] (the shape, a term in one
# glossary only, an avoided word never a term, Decided and See resolve) and [lint: vocabulary] (an
# avoided word in an open item, a unit, a standard, a guide or a consumers' page; its severity
# glossary.vocabulary's, info listed with --info). The fixture is store acme's, its tree ~/kernel.
# Run: bats packages/dsm/tests/glossary.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/store.yml "format: \"5\"\n"
  file docs/records/u000000001-alpha.md "---\ntype: document\nkind: unit\nid: u000000001\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. The words\n\n*Decided 2026-12-01 by human:person.*\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: u000000001\nname: falcon\n" "# One\n\nThe words.\n"
  item acme-d0n3-old "id: acme-d0n3\ntitle: Old\nkind: plan\nstate: done\nunit_id: u000000001\n" "# Old\n\nThe Resource hub was here.\n"
  file docs/GLOSSARY.md "---\ntype: document\nkind: glossary\ntitle: Glossary\n---\n\n# Glossary\n\nFor developers.\n\n## The store\n\n### item\n\nOne piece of work, one file.\n\n- Old names: plan directory\n- Decided: [D1](records/u000000001-alpha.md#d1), acme-k3q7\n\n### voice\n\nA named agent. Each session is one sitting of it.\n\n- Avoid: agent instance\n"
  repo kernel
  file kernel/docs/README.md "# Docs\n\nThe Help pages.\n"
  file kernel/docs/concepts/sources.md "# Sources\n\nA source.\n"
  file kernel/docs/concepts/glossary.md "# Glossary\n\nThe words you meet.\n\n### Help\n\nThe documentation in the dashboard.\n\n- Avoid: Resource hub, resources page\n- See: [Sources](sources.md)\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/kernel]\nprefix: acme\n"
  # the open items and the units' decisions, as their tool answers (dsm reads neither itself)
  wim_stub
  cd "$HOME/docs"
}

@test "glossary: GLOSSARY.md at the root is a document of kind glossary; both glossaries validate clean" {
  run dsm document list --kind glossary
  [ "$status" -eq 0 ]
  [[ "$output" == *$'GLOSSARY.md\tglossary'* ]]
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *clean* ]]
}

@test "validate glossary: no definition, more than two sentences, more than a glossary holds, a consumers' term with history" {
  printf '\n### ensemble\n\n### section\n\nA machine. Its agents sit together. On one host.\n\nAnd a second paragraph.\n' >> GLOSSARY.md
  printf '\n### kind\n\nA resource'"'"'s type, e.g. a package.\n\n- Decided: acme-k3q7\n' >> "$HOME/kernel/docs/concepts/glossary.md"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'GLOSSARY.md\tglossary\tfail\tensemble: no definition'* ]]
  [[ "$output" == *$'glossary\twarn\tsection: its definition is 3 sentences: at most two'* ]]
  [[ "$output" == *$'glossary\twarn\tsection: more than its definition and its fields'* ]]
  # e.g. is no sentence's end
  [[ "$output" != *"kind: its definition"* ]]
  [[ "$output" == *$'~/kernel/docs/concepts/glossary.md\tglossary\twarn\tkind: Decided and Old names are history'* ]]
}

@test "validate glossary: a term twice, a term in both glossaries, an avoided word that is a term" {
  printf '\n### Item\n\nAgain.\n\n### help\n\nThe store'"'"'s help.\n\n### agent instance\n\nA run.\n' >> GLOSSARY.md
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'glossary\tfail\tItem again (line 13): a term is defined once'* ]]
  [[ "$output" == *$'glossary\tfail\tHelp is a term of GLOSSARY.md too'* ]]
  [[ "$output" == *$'glossary\tfail\tvoice: it avoids agent instance, which is a term (GLOSSARY.md:'* ]]
}

@test "validate glossary: Decided and See resolve" {
  printf '\n### unit\n\nA group of items.\n\n- Decided: [D7](records/u000000001-alpha.md#d7), acme-zzzz, records/none.md, other-abcd\n' >> GLOSSARY.md
  printf '\n### source\n\nA repo.\n\n- See: [nowhere](nowhere.md), [Sources](sources.md#x)\n' >> "$HOME/kernel/docs/concepts/glossary.md"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"unit: Decided: records/u000000001-alpha.md#d7 is no file or unit decision of the store"* ]]
  [[ "$output" == *"unit: Decided: acme-zzzz is no item"* ]]
  [[ "$output" == *"unit: Decided: records/none.md is no file"* ]]
  # another store's id is not this rule's
  [[ "$output" != *other-abcd* ]]
  [[ "$output" == *"source: See: nowhere.md: no such file"* ]]
  [[ "$output" != *"sources.md#x"* ]]
}

@test "validate vocabulary: an avoided word in an open item, a unit, a guide and a consumers' page; not in code, links, quotes, a done item" {
  item acme-n3w0-new "id: acme-n3w0\ntitle: New\nkind: idea\nstate: draft\nname: heron\n" "# New\n\nOpen the resource hub.\n\nNot \`Resource hub\`, nor [Resource hub](../README.md), nor \"the resource hub\".\n\n> the resource hub, quoted\n\n\`\`\`\nresource hub\n\`\`\`\n"
  printf '\nEach agent instance works.\n' >> records/u000000001-alpha.md
  file docs/records/gde0000001-words.md "---\ntype: document\nkind: guide\nid: gde0000001\ntitle: Words\n---\n\n# Words\n\nTwo agent instances.\n"
  printf '\nOpen the Resources page.\n' >> "$HOME/kernel/docs/README.md"
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'records/acme-n3w0-new.md\tvocabulary\twarn\tresource hub: a glossary avoids it (the term is Help)'* ]]
  [ "$(grep -c 'acme-n3w0.*vocabulary' <<< "$output")" -eq 1 ]
  [[ "$output" == *$'records/u000000001-alpha.md\tvocabulary\twarn\tagent instance'* ]]
  [[ "$output" == *$'records/gde0000001-words.md\tvocabulary\twarn\tagent instance'* ]]
  [[ "$output" == *$'~/kernel/docs/README.md\tvocabulary\twarn\tresources page'* ]]
  [[ "$output" != *acme-d0n3* ]]
}

@test "validate vocabulary: glossary.vocabulary info is an ok row (on a terminal with -a), never an exit; off reads nothing; a wrong value is a fail" {
  item acme-n3w0-new "id: acme-n3w0\ntitle: New\nkind: idea\nstate: draft\nname: heron\n" "# New\n\nOpen the resource hub.\n"
  printf 'glossary:\n  vocabulary: info\n' >> store.yml
  # the units' generated lists current (the work's rules are dsm validate's too)
  git add -A && git commit -qm new && dsm document render >/dev/null
  run dsm validate --strict
  [ "$status" -eq 0 ]
  [[ "$output" == *"clean"* ]]
  [[ "$output" == *$'vocabulary\tok\tresource hub'* ]]
  # on a terminal: the rows not ok (none), the counts; -a every row
  run env _ANFS_TABLE=aligned "$DSM" validate
  [[ "$output" != *"resource hub"* && "$output" == *"dsm validate: 3 ok"* ]]
  run env _ANFS_TABLE=aligned "$DSM" validate -a
  [[ "$output" == *"resource hub"* ]]
  sed -i.bak 's/vocabulary: info/vocabulary: off/' store.yml && rm -f store.yml.bak
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"info"* ]]
  sed -i.bak 's/vocabulary: off/vocabulary: loud/' store.yml && rm -f store.yml.bak
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"glossary: vocabulary: warning, info or off"* ]]
}

@test "glossary.consumers: the tree's consumers' glossary elsewhere" {
  mkdir -p "$HOME/kernel/guide"
  mv "$HOME/kernel/docs/concepts/glossary.md" "$HOME/kernel/guide/words.md"
  sed -i.bak 's|(sources.md)|(../docs/concepts/sources.md)|' "$HOME/kernel/guide/words.md" && rm -f "$HOME/kernel/guide/words.md.bak"
  printf '\n### Help\n\nAgain.\n' >> GLOSSARY.md
  run dsm validate
  [[ "$output" != *"a term of"* ]]
  printf 'glossary:\n  consumers: guide/words.md\n' >> store.yml
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'~/kernel/guide/words.md\tglossary\tfail\tHelp is a term of GLOSSARY.md too'* ]]
}

@test "validate doc-type: kind glossary elsewhere than GLOSSARY.md, and GLOSSARY.md of another kind" {
  file docs/records/note000006-words.md "---\ntype: document\nkind: glossary\nid: note000006\ntitle: Words\n---\n\n# Words\n"
  sed -i.bak 's/^kind: glossary/kind: note/' GLOSSARY.md && rm -f GLOSSARY.md.bak
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'records/note000006-words.md\tdoc-type\tfail\tkind: glossary: a store'"'"'s glossary is GLOSSARY.md at its root'* ]]
  [[ "$output" == *$'GLOSSARY.md\tdoc-type\tfail\tkind: note: GLOSSARY.md is the store'"'"'s glossary'* ]]
}

@test "new doc --kind glossary: GLOSSARY.md at the root, its shape's first lines; a second is refused" {
  git rm -q GLOSSARY.md && git commit -qm gone
  run dsm document create --kind glossary "Glossary"
  [ "$status" -eq 0 ]
  [[ "$output" == *"/docs/GLOSSARY.md"* ]]
  run cat GLOSSARY.md
  # its id the store engine's, its name glossary (thistle, anfs-mdzl4)
  [[ "$output" =~ $'type: document\nkind: glossary\nid: '[0-9a-z]{10}$'\nname: glossary\ntitle: "Glossary"' ]]
  [[ "$output" == *"### <term>"* && "$output" == *"- Avoid:"* ]]
  run dsm document create --kind glossary "Glossary"
  [ "$status" -eq 73 ]
}
