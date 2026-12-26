# Reorganise your spaces

So your spaces have grown. One space holds every repository your organisation works on, and you
want to split it: the website and its marketing pages in a marketing space, the code in a
technical one. You have work in progress in those repositories (a branch not pushed yet, changes
not committed, a worktree an agent is using) and none of it may be lost on the way.

At the end, each repository is declared in the space it belongs to, its folder is in that space's
folder, and everything in it is exactly as you left it.

## What you need

- The space it goes to. If it is new, create it first: `wsm create marketing`, run inside your
  organisation's folder (`wsm cd <org>`), makes the space `<org>/marketing` and installs it.
  wsm is the tool that keeps your spaces: folders made from your sources, with the repositories
  each one declares cloned into them.
- The repository and the space on one disk. A move is a rename, never a copy, so it is instant
  and nothing in the repository is rewritten.

## Move a repository

From your organisation's folder, say what would happen first:

```
wsm cd acme
wsm repo move website marketing -n
```

```
repo     acme/website -> acme/marketing/website
edit     ~/.local/share/anfs/sources/acme/anfs/spaces/space.yml: its entry out (1 line)
edit     ~/.local/share/anfs/sources/acme/anfs/spaces/marketing/space.yml: the entry in
move     ~/.local/share/anfs/spaces/acme/website -> ~/.local/share/anfs/spaces/acme/marketing/website (one rename: its changes, stashes and branches with it)
repair   ~/.local/share/anfs/jobs/new-pages/website (a worktree of it: git worktree repair)
commit   ~/.local/share/anfs/sources/acme/anfs (not committed: --commit does it)
```

Each line is one step:

- `edit`: the repository's entry leaves the old space's `space.yml` and joins the new one's,
  with the comments written above it and its other keys (`path:`, `name:`). Nothing else in
  either file changes.
- `move`: its folder moves into the new space's folder in one rename.
- `repair`: a worktree of it somewhere else (a job's) is pointed at the new place.
- `job`: a job that records the repository's folder gets the new one.
- `note`: something else in the old `space.yml` names the repository (the docs store, the
  guard's exceptions). It is yours to edit if it should follow; it is never edited for you.
- `commit`: the sources whose `space.yml` changed. Nothing is committed for you, unless you pass
  `--commit`.

Then run it without `-n`. As `mv`, it says nothing when it is done (only where to commit, below);
`-v` says each step as it is done (`moved`, `edited`, `repaired`), and `-i` asks before it starts.
A move is undone by moving it back, so it does not ask otherwise.
With names that follow the folder you are in (`anfs config set ANFS_SCOPE=directory`), they are
short inside your organisation's folder (`website`, `marketing`); anywhere else,
name them in full: `wsm repo move acme/website acme/marketing`. A repository that is one of your
sources (a `source:` entry, linked into the space) is `anfs source`'s, not wsm's: `wsm repo` leaves
it out, and naming it says so (`anfs source ls`).

Afterwards `wsm repo ls` lists it as `acme/marketing/website`, and `wsm show acme/marketing`
shows it among the space's repositories. Commit the changed `space.yml` files in the sources the
`next:` lines name (or move with `--commit`).

## When it says no

Nothing is changed when the move is refused, and the message says why:

- Something is already at the new place: move it away first.
- The new space is not installed here: `wsm install <space>`, then move.
- The repository is on another disk than the new space: move the folder yourself, then edit both
  `space.yml` files.
- A `space.yml` writes its repositories on one line (`repositories: [{url: ...}]`): write one
  entry a line (`- url: ...`), then move.

A program that has files open in the old folder (an editor, a dev server, a shell) keeps them
open at the new place; restart it there so it shows the new path.
