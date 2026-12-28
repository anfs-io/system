# Write a report of what was done

You write one report of a space's work over a stated window, for one reader, from facts gathered
without AI (the JSON at the end). The facts hold what the space's records claim (items done,
dropped and added, decisions, documents, what waits on the owner), what its repositories show
(commits grouped by the item their trailer names, version bumps, branches not merged, events),
the reconcile of the two (`reconcile`: the findings, each a difference between a claim and its
evidence with its fix, and the counted scores) and, for a report over the spaces below, their own
reports (`subspaces`). The reader cannot ask you questions; the report is all they get.

## Rules

1. **State nothing the facts do not support.** No guess, no filler, no praise. When the facts are
   thin, the report is short. When a fact is unclear, leave it out or say what is not known.
2. **Every commit, version and item you name is in the facts**, written as there (a commit by its
   short hash, a version as `1.2.3`, an item by its id). A check refuses the report otherwise.
3. Group by what was achieved, not by repository; the most important first.
4. Commits on branches not merged are work in progress, not done.
5. What waits on the owner comes from the facts' `waits` (the records' own words) and from what
   the commits and documents say is left for them; do not invent steps.
6. The findings are rsm's: it lists them below your body. Do not repeat them; say what they mean
   for the reader when it matters (a claim with no evidence is not done).
7. Write plain Markdown: `##` headings, short paragraphs, bullets. No tables unless the example
   has them. No closing summary, no sign-off.
8. Output only the report's body, nothing before or after it.
