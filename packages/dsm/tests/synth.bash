# A synthetic docs store of N items (anfs-9v6kv: what two years of docs do to
# dsm), for the tests (a store big enough that a read which walks every file differs from one
# that does not) and for bench/scale (the timing curve at 1k, 5k, 20k items). Sourced after
# helper.bash, in a test's HOME (dsm_setup's stubs).
#
#   synth_store <n> [seed]   ~/syn/docs (store syn, prefix syn) and ~/syn/code (its code repo)
#
# What it makes, the shape of a store two years on (anfs/docs, 2026-12: 858 items, 47 units,
# ~2 commits an item, ~6 KB an item):
#   - n items in n/18 units (at least 3): kinds and states mixed (55% done, 20% ready, 20% draft,
#     5% dropped), a third blocked_by_ids: one or two earlier items of their unit, priorities, closed times,
#     a needs: person with its marker now and then, bodies of ~2 KB naming other items in prose and
#     by a link to their file, ## Tasks with boxes
#   - an attachment (.findings.md, typed) for one item in ten; notes/ (n/50) and adr/ (n/200)
#     naming items; a glossary with avoided words; the store declares format 3
#   - the docs store's history: each item added (as a draft), then written as it is now, in
#     ~2n commits; the units' generated lists in the last (synth_render, when the caller has one:
#     wim's tests, wim render)
#   - the code repo: each done item two commits with its Dsm-Item trailer, a ready one in three
#     one, on main; five branches named for open items with an unmerged commit each
# Every file is made by one awk, every history by git fast-import: 20k items in under a minute.
# The same <n> and <seed> make the same store, byte for byte.

synth_store() {
  local n="$1" seed="${2:-1}" d="$HOME/syn/docs" c="$HOME/syn/code"
  mkdir -p "$d" "$c"
  git init -q -b main "$d"
  git init -q -b main "$c"
  # the files and both histories' fast-import streams, from one awk
  LC_ALL=C awk -v N="$n" -v SEED="$seed" -v D="$d" -v DS="$d/.synth.docs" -v CS="$d/.synth.code" '
  function b36(x, w,   s, k) { s = ""; for (k = 0; k < w; k++) { s = substr(A, x % 36 + 1, 1) s; x = int(x / 36) } return s }
  function rnd(m) { R = (R * 1103515245 + 12345) % 2147483648; return int(R / 65536) % m }
  function idof(i) { return "syn-" b36((i * 2654435761 + 7 * SEED) % 2176782336, 6) }
  function slugof(i) { return W[i % NW + 1] "-" W[(i * 7) % NW + 1] "-" i }
  function para(k,   s, j) { s = ""; for (j = 0; j < k; j++) s = s (j ? " " : "") W[rnd(NW) + 1]; return s "." }
  function blob(text) { MK++; printf "blob\nmark :%d\ndata %d\n%s\n", MK, length(text), text > DS; return MK }
  function commit(stream, msg, ops,   t) {
    TS += 600
    printf "commit refs/heads/main\ncommitter t <t@example.com> %d +0000\ndata %d\n%s\n%s\n", TS, length(msg), msg, ops > stream
  }
  BEGIN {
    A = "0123456789abcdefghijklmnopqrstuvwxyz"; R = SEED; TS = 1700000000; MK = 0
    NW = split("store index item unit after graph search list show lint git branch commit trailer " \
      "front matter body task plan idea bug ready draft done dropped person glossary record " \
      "decision catalog feature query cache sqlite schema refresh incremental path link space " \
      "repo source machine package tool command option table field value column page view", W, " ")
    split("done done done done done done done done done done done ready ready ready ready draft draft draft draft dropped", ST, " ")
    split("task task task plan plan bug idea", KD, " ")
    U = int(N / 18); if (U < 3) U = 3
    system("mkdir -p " D "/items " D "/units " D "/notes " D "/adr " D "/.anfs")
    # the store: its settings, its glossary
    printf "prefix: syn\nformat: \"3.1\"\nglossary:\n  vocabulary: info\n" > (D "/.anfs/store.yml")
    printf "syn0store1\n" > (D "/.anfs/id")
    printf "---\ntype: document\nkind: glossary\ntitle: Glossary\ndescription: The words of the synthetic store\n---\n\n# Glossary\n\n## Words\n\n### store\n\nWhere the items are.\n\n- Avoid: repository of docs, the backlog database\n\n### unit\n\nA part of the work.\n\n- Avoid: epic, workstream\n" > (D "/GLOSSARY.md")
    close(D "/.anfs/store.yml"); close(D "/.anfs/id"); close(D "/GLOSSARY.md")
    ops = "M 100644 :" blob("prefix: syn\nformat: \"3.1\"\nglossary:\n  vocabulary: info\n") " .anfs/store.yml\n"
    ops = ops "M 100644 :" blob("syn0store1\n") " .anfs/id\n"
    commit(DS, "the store", ops)
    for (u = 1; u <= U; u++) {
      f = D "/units/u" u ".md"
      printf "---\ntype: unit\nid: u%d\nobjective: The %s of part %d\nstate: active\n---\n\n# u%d\n\n%s\n\n%s\n", u, W[u % NW + 1], u, u, para(40), para(30) > f
      close(f)
      UB[u] = rnd(1000) "x"
    }
    for (i = 1; i <= N; i++) {
      id = idof(i); ID[i] = id; u = rnd(U) + 1; UN[i] = u
      st = ST[rnd(20) + 1]; S[i] = st; kd = KD[rnd(7) + 1]
      after = ""
      if (i > 3 && rnd(3) == 0) {
        a1 = i - 1 - rnd(i - 1 < 40 ? i - 1 : 40); after = ID[a1]
        if (rnd(3) == 0) { a2 = i - 1 - rnd(i - 1 < 80 ? i - 1 : 80); if (a2 != a1) after = after ", " ID[a2] }
      }
      needs = (st != "done" && st != "dropped" && rnd(30) == 0)
      created = sprintf("2025-%02d-%02d", int((i - 1) * 12 / N) + 1, rnd(28) + 1)
      fm = "---\ntype: item\nid: " id "\ntitle: \"" toupper(substr(W[i % NW + 1], 1, 1)) substr(W[i % NW + 1], 2) " " W[(i * 3) % NW + 1] " of item " i "\"\nkind: " kd "\n"
      tail = "unit_id: u" u "\n" (after != "" ? "blocked_by_ids: [" after "]\n" : "") (needs ? "needs: person\n" : "") "created_at: \"" created "T09:00:00+00:00\"\n"
      if (rnd(2)) tail = tail "priority: " rnd(5) "\n"
      body = "\n# Item " i "\n\n" para(60) "\n\n"
      if (needs) body = body "**Needs the person:** a decision on " W[rnd(NW) + 1] ".\n\n"
      if (i > 1) body = body "It builds on " ID[rnd(i - 1) + 1] " and " para(25) "\n\n"
      if (i > 2 && rnd(5) == 0) { j = rnd(i - 1) + 1; body = body "See [the earlier one](" ID[j] "-" slugof(j) ".md).\n\n" }
      body = body "## Tasks\n\n- [x] " para(6) "\n- [" (st == "done" ? "x" : " ") "] " para(8) "\n\n## Notes\n\n" para(90) "\n\n" para(70) "\n"
      # the name of an active item: a word of a-z, its number in letters
      nm = ""; for (q = i; q > 0; q = int((q - 1) / 26)) nm = substr("abcdefghijklmnopqrstuvwxyz", (q - 1) % 26 + 1, 1) nm
      final = fm "state: " st "\n" tail (st == "done" || st == "dropped" ? "closed_at: \"2026-01-" sprintf("%02d", rnd(28) + 1) "T10:00:00+00:00\"\n" : "name: syn" nm "\n") "---\n" body
      draft = fm "state: draft\n" tail "name: syn" nm "\n---\n" body
      path = "items/" id "-" slugof(i) ".md"; P[i] = path
      printf "%s", final > (D "/" path); close(D "/" path)
      ops = "M 100644 :" blob(draft) " " path "\n"
      if (rnd(10) == 0) {
        ap = "items/" id "-" slugof(i) ".findings.md"
        at = "---\ntype: document\nkind: findings\ncreated_at: \"" created "T11:00:00+00:00\"\ndescription: What item " i " found\n---\n\n# Findings of item " i "\n\n" para(80) "\n"
        printf "%s", at > (D "/" ap); close(D "/" ap)
        ops = ops "M 100644 :" blob(at) " " ap "\n"
      }
      commit(DS, "new item " id "\n\nDsm-Item: " id, ops)
      if (i > 3) { k = i - 3; commit(DS, "item " ID[k] ": " S[k] "\n\nDsm-Item: " ID[k], "M 100644 :" FB[k] " " P[k] "\n") }
      FB[i] = blob(final)
      # its code commits
      if (st == "done") { CC[++NC] = id; CC[++NC] = id }
      else if (st == "ready" && rnd(3) == 0) CC[++NC] = id
      if (st != "done" && st != "dropped" && NBR < 5 && rnd(10) == 0) BR[++NBR] = id
    }
    for (k = (N > 3 ? N - 2 : 1); k <= N; k++) commit(DS, "item " ID[k], "M 100644 :" FB[k] " " P[k] "\n")
    # notes and ADRs, naming items
    ops = ""
    for (k = 1; k <= int(N / 50) + 1; k++) {
      f = "notes/note-" k ".md"
      t = "---\ntype: document\nkind: note\ntitle: Note " k "\ndescription: On " W[k % NW + 1] "\n---\n\n# Note " k "\n\n" para(50) " See " ID[rnd(N) + 1] " and [an item](../" P[rnd(N) + 1] ").\n\n" para(60) "\n"
      printf "%s", t > (D "/" f); close(D "/" f)
      ops = ops "M 100644 :" blob(t) " " f "\n"
    }
    for (k = 1; k <= int(N / 200) + 1; k++) {
      f = sprintf("adr/syn-%03d-decision-%d.md", k, k)
      t = "---\ntype: document\nkind: adr\ntitle: Decision " k "\ncreated_at: \"2026-01-01T09:00:00+00:00\"\nstatus: accepted\ndecision_makers: [person]\nitem_ids: [" ID[rnd(N) + 1] "]\n---\n\n# Decision " k "\n\n## Context\n\n" para(40) "\n\n## Decision\n\n" para(30) "\n"
      printf "%s", t > (D "/" f); close(D "/" f)
      ops = ops "M 100644 :" blob(t) " " f "\n"
    }
    commit(DS, "notes and decisions", ops)
    # the code repo: trailered commits on main, then the branches
    TS = 1700000000
    for (k = 1; k <= NC; k++) commit(CS, "work on " CC[k] "\n\nDsm-Item: " CC[k], "")
    for (k = 1; k <= NBR; k++) {
      TS += 600
      msg = "wip " BR[k] "\n\nDsm-Item: " BR[k]
      printf "commit refs/heads/%s-wip\ncommitter t <t@example.com> %d +0000\ndata %d\n%s\nfrom refs/heads/main\n\n", BR[k], TS, length(msg), msg > CS
    }
  }' || return 1
  git -C "$d" fast-import --quiet < "$d/.synth.docs" || return 1
  git -C "$c" fast-import --quiet < "$d/.synth.code" || return 1
  rm -f "$d/.synth.docs" "$d/.synth.code"
  git -C "$d" reset -q --hard main 2>/dev/null || git -C "$d" read-tree -um main
  git -C "$c" reset -q --hard main
  # what the units' and the glossary's files are now (the history wrote the items): the last commits
  git -C "$d" add -A && git -C "$d" commit -q -m "units and glossary"
  project syn "source: {type: docs, path: ~/syn/docs}\nrepos:\n  - ~/syn/code\nprefix: syn\n"
  # the units' generated lists: their tool's (a caller's synth_render, run in the store: wim's)
  if declare -F synth_render >/dev/null; then
    (cd "$d" && synth_render >/dev/null) || return 1
    git -C "$d" add -A && git -C "$d" commit -q -m "unit render"
  fi
}
