# Move your spaces and jobs to where anfs keeps them

So you set this machine up a while ago, and your spaces are in `~/spaces` and your agents' jobs in
`~/work`, two folders in your home directory you never asked for. anfs now keeps everything it
makes inside the standard folders for an app's files (the XDG folders: `~/.config`, `~/.local`,
`~/.cache`), so your home directory stays yours. You want your spaces and jobs moved there, with
every branch, change and worktree in them working as before.

At the end, your spaces are in `~/.local/share/anfs/spaces`, your jobs in
`~/.local/share/anfs/work`, beside the sources anfs already keeps in `~/.local/share/anfs/sources`,
and nothing points at the old folders any more.

## What you need

- wsm, the tool that keeps your spaces (folders made from your sources, with the repositories each
  one declares cloned into them). It is part of every install.
- The old folders and the new place on one disk, which they are unless you mounted something
  there yourself. A move is a rename, never a copy: it is instant and nothing is rewritten.
- No coding agent sessions open in them. A session started in `~/spaces` keeps that path: close
  it, move, and start it again in the new place.

A machine set up since this change already has its spaces and jobs in the new place: `wsm home ls`
says `default` for both, and there is nothing to move.

## See where they are

```
wsm home ls
```

```
HOME    STATUS  PATH
spaces  old     ~/spaces
work    old     ~/work
```

`old` means the files are still where anfs used to put them. Until you move them, the tools keep
using them there, so nothing breaks in the meantime. `default` means the new place; `setting`
means you chose another place yourself (below).

## Move them

Say what would happen first:

```
wsm home move -n
```

```
  spaces        move       ~/spaces -> ~/.local/share/anfs/spaces (one rename)
  work          move       ~/work -> ~/.local/share/anfs/work (one rename)
  ~/.local/share/anfs/spaces/acme/space.yml  link  -> ../../sources/acme/anfs/spaces/space.yml
  ~/.local/share/anfs/work/new-pages/website  repair  (a worktree: git worktree repair)
  ~/.local/share/anfs/work/new-pages/.job.yml  edit  (its paths)
  ...
```

Each line is one step:

- `move`: the folder moves in one rename, everything in it with it.
- `link`: a link that pointed out of the folder (your spaces' files, linked from your sources) is
  pointed at the same file from the new place; a link elsewhere that pointed into the folder (a
  tool's record of a trusted config) is pointed at the new place.
- `repair`: a git worktree (a job's checkout of a repository) and the repository it belongs to are
  told each other's new place, with git's own `git worktree repair`.
- `edit`: a record that names the old place (a job's list of its repositories, the dashboard's
  record of a space's settings) names the new one.
- A coding agent's own records of your projects (its history and memory of each folder) follow
  too, when the agent's anfs package knows how.

Then move them:

```
wsm home move
```

It is silent when it is done, as `mv` is; `-v` says each step as it does it. Open a new shell
afterwards: the one you ran it in knows the new place at once, the others when they start.

## Go back

The move is recorded. To put both folders back where they were, with everything pointed at them
again:

```
wsm home move --back
```

## A shorter path, or another place

The new place is not one you type often: `wsm cd <space>` goes to a space, `agm work cd <job>` to
a job. If you want a short path all the same, make a link of your own:

```
ln -s ~/.local/share/anfs/spaces ~/spaces
```

To keep your spaces somewhere else entirely, move them there and wsm remembers it (the
`WSM_SPACES_HOME` setting, `wsm config list` shows it):

```
wsm home move spaces --to /data/spaces
```

The jobs' folder follows `ANFS_WORK_HOME`, which only your environment sets: export it in your
shell's config, then `wsm home move work`.

## When you remove anfs

`anfs implode` removes everything anfs installed, but never your work: the spaces' and the jobs'
folders stay where they are, with your clones, files and worktrees in them, and implode says so.
