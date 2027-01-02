#!/usr/bin/env bats
# dsm attachment show (anfs-7hf2x, padlock Q15): one file of a record's attachment or of a
# document's directory (FORMAT.md 1, 2.9), inside the store only: its media type from its
# extension, its size, capped (ANFS_DSM_ATTACHMENT_MAX), and its bytes base64 in --json. The ui serves
# a document's images from it. The fixture is project acme's (prefix acme).
# Run: bats packages/dsm/tests/attachments.bats </dev/null

load helper

# A 1x1 PNG (70 bytes), the test's own image
PNG_B64="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

png() { mkdir -p "$(dirname "$HOME/$1")"; printf '%s' "$PNG_B64" | base64 -d > "$HOME/$1"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/README.md "# Docs\n"
  file docs/store.yml "format: \"3.1\"\n"
  file docs/records/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\n---\n\n# One\n"
  file docs/records/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\n---\n\n# Research\n\n![flow](acme-k3q7-build-the-one.research/flow.png)\n"
  png docs/records/acme-k3q7-build-the-one.research/flow.png
  png docs/records/acme-k3q7-build-the-one.sketch.png
  file docs/records/acme-k3q7-build-the-one.research/plan.svg '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>\n'
  file docs/records/acme-k3q7-build-the-one.research/notes.txt "not an image\n"
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n"
  png docs/records/alpha.map.png
  file docs/records/note000001-idea.md "---\ntype: document\nkind: note\nid: note000001\ntitle: An idea\n---\n\n# An idea\n"
  png docs/records/note000001-idea/one.PNG
  png docs/notes/loose.png
  png docs/.anfs/hidden.png
  png outside.png
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "attachment show: an attachment directory's image, its type, size and bytes (base64 in --json)" {
  run dsm attachment show records/acme-k3q7-build-the-one.research/flow.png --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.path) \(.type) \(.size)"')" = "records/acme-k3q7-build-the-one.research/flow.png image/png 70" ]
  [ "$(jf "$output" '.content')" = "$PNG_B64" ]
  # the bytes are the file's
  cmp <(jf "$output" '.content' | base64 -d) records/acme-k3q7-build-the-one.research/flow.png
  # the text: what it is, never its bytes
  run dsm attachment show records/acme-k3q7-build-the-one.research/flow.png
  [ "$status" -eq 0 ]
  [[ "$output" == *"Path: records/acme-k3q7-build-the-one.research/flow.png"* ]]
  [[ "$output" == *"Type: image/png"* && "$output" == *"Size: 70"* ]]
  [[ "$output" != *"$PNG_B64"* ]]
}

@test "attachment show: an item's or a unit's attachment, a document's directory; an absolute path in the store; svg" {
  run dsm attachment show records/acme-k3q7-build-the-one.sketch.png --json
  [ "$status" -eq 0 ]
  run dsm attachment show records/alpha.map.png --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.type')" = image/png ]
  # beside records/note000001-idea.md, its directory's; the extension's case is not the type's
  run dsm attachment show records/note000001-idea/one.PNG --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.path) \(.type)"')" = "records/note000001-idea/one.PNG image/png" ]
  run dsm attachment show "$HOME/docs/records/alpha.map.png" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.path')" = records/alpha.map.png ]
  run dsm attachment show records/acme-k3q7-build-the-one.research/plan.svg --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.type')" = image/svg+xml ]
  # from anywhere, the store by --store
  cd "$HOME"
  run dsm attachment show records/alpha.map.png --store acme/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.size')" = 70 ]
}

@test "attachment show: never outside the store, nor a file no record or document has; a type it does not read" {
  run dsm attachment show ../outside.png
  [ "$status" -eq 1 ]
  [[ "$output" == *"../outside.png: no attachment"* ]]
  run dsm attachment show "$HOME/outside.png"
  [ "$status" -eq 1 ]
  run dsm attachment show records/../../outside.png
  [ "$status" -eq 1 ]
  # a link that leads out of the store
  ln -s "$HOME/outside.png" records/acme-k3q7-build-the-one.research/out.png
  run dsm attachment show records/acme-k3q7-build-the-one.research/out.png
  [ "$status" -eq 1 ]
  [[ "$output" == *"no attachment"* ]]
  # a dot-directory's, and a file beside no document of its name
  run dsm attachment show .anfs/hidden.png
  [ "$status" -eq 1 ]
  run dsm attachment show notes/loose.png
  [ "$status" -eq 1 ]
  run dsm attachment show records/acme-k3q7-build-the-one.research/nope.png
  [ "$status" -eq 1 ]
  run dsm attachment show records/acme-k3q7-build-the-one.research
  [ "$status" -eq 64 ]
  run dsm attachment show records/acme-k3q7-build-the-one.research/notes.txt
  [ "$status" -eq 64 ]
  [[ "$output" == *"not a type dsm reads"* ]]
}

@test "attachment show: over ANFS_DSM_ATTACHMENT_MAX bytes it is refused, its size said" {
  ANFS_DSM_ATTACHMENT_MAX=69 run dsm attachment show records/alpha.map.png --json
  [ "$status" -eq 1 ]
  [[ "$output" == *"70 bytes, over ANFS_DSM_ATTACHMENT_MAX (69)"* ]]
  ANFS_DSM_ATTACHMENT_MAX=70 run dsm attachment show records/alpha.map.png --json
  [ "$status" -eq 0 ]
}
