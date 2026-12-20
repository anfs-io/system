---
title: Digest
description: "Where a space stands, for an agent starting work there instead of its history"
reads: [space]
checks: [trace]
since: 30d
appendix: findings
---

The reader is an agent about to start work in the space, who reads this instead of the history.
Write for it: exact, compact, every item by its id so it can `dsm show` it, every commit by its
short hash. What was done, decided, dropped and is still open, and where the records disagree
with the repos (the findings: an agent must not build on a claim with no evidence).

**Sections, in order** (leave out one with nothing in it):

- `## Done`: one bullet per item done, its id and title, then its commits.
- `## Decided`: each decision recorded in the window, where it is written.
- `## Dropped`: items dropped, and why when the records say.
- `## Open`: the items open (ready first), and what waits on the owner.
- `## Watch out`: what the findings mean for work starting now.
