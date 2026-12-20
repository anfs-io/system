# vrm: the release manager

A release freezes a reconciled state: its parts, each one a repo, are versioned and tagged
together, in order. Between releases, each part's main branch carries the next minor's
pre-release, `X.Y.0-dev.N`. ("vrm" is a placeholder name.)

A release goes through four stages. vrm writes each one to the release's state as it happens
(`$XDG_STATE_HOME/vrm/<release>/current.json`, shown by `vrm status`):

1. **Cut.** Pick the window and the version. The window runs from where the last release ended
   to each part's branch now. The last release's end is its record in the docs store or, failing
   that, the parts' last release tags.
2. **Gate.** rsm reconciles the window, using the notes' report definition. Blocking findings
   stop the release. That is a setting: the definition's `gate.waits`. When the gate passes, rsm
   writes the release notes into the store.
3. **Freeze.** vrm goes through the parts in order. For each one it sets the versions, sets the
   pins, publishes the notes, makes the tag and pushes it. For a part that publishes something,
   it then waits for the artifacts. A failure stops the freeze at that part and step, and says
   which. Running `vrm freeze` again resumes there. Nothing that was pushed is ever undone.
4. **Record.** vrm writes the release's record, a document in the docs store
   (`releases/<release>-<version>.md`, type `release`), with the outcome of every step. The next
   release's window starts from it.

vrm publishes `release.frozen` and `release.recorded` on the bus. Both have the subject
`<release>/<version>`.

## Install

```bash
ppm install core/vrm
```

It depends on core/anfs and core/rsm, and reads the docs store through dsm.

## Commands

| Command | What it does |
| --- | --- |
| `vrm list` | The release definitions in the sources: `RELEASE SOURCE VERSION PARTS` |
| `vrm show <release>` | One definition: its parts, notes and gate, and where each part's checkout is |
| `vrm status <release>` | The release under way: `STAGE PART STEP OUTCOME DETAIL` |
| `vrm cut <release> [-n] [-f] [--version X.Y.Z]` | Start a release: its window and its version (default: the definition's, without its pre-release) |
| `vrm gate <release> [-n]` | Reconcile the window (`rsm run`). Blocking findings stop it |
| `vrm freeze <release> [-n]` | Version, tag and push each part in order, and wait for what a part publishes. `-n` lists the steps left |
| `vrm record <release> [--no-commit]` | Write the release's record in the docs store, and commit it with the notes report |
| `vrm bump [-n] [--pre-push]` | In a part's checkout: raise what its branch changed to the next pre-release |
| `vrm config list \| set NAME=value` | vrm's settings |

`vrm help releases`, `vrm help artifacts` and `vrm help freeze` are the manual.

`cut -n` changes nothing. It prints the window of each part and every step that freeze would
take.

The docs store is chosen like rsm's: `--store <label>`, `--space`, `--repo`, else the current
directory's store, else the only one.

Exit codes:

- 0: done.
- 1: not found; stopped by the gate or by a step; or a push refused after a bump.
- 64: usage.
- 69: unavailable (no rsm, no dsm).
- 73: a release is already under way (`cut -f` replaces it, but only before its freeze begins).

## Definitions

A release is a source definition, `releases/<name>/release.yml`. It is data only, and it works
like every other definition (core's lib/anfs/definition.sh). If two sources have a release of
the same name, the higher-priority source's wins, and `vrm show <source>/<name>` reads the
shadowed one. A release is read where it is and never installed.

```yaml
version: 0.51.0-dev.3      # the release's: vrm bump raises it, freeze sets X.Y.Z
parts:                     # in order: each part is tagged after the one before it
  - {name: events, repo: anfs-io/events}
  - {name: runtime, repo: anfs-io/runtime, publishes: anfsd}
  - {name: core, repo: anfs-io/system, pins: [packages/anfsd/pins.yml]}
notes: {report: release-notes, publish: docs/releases/}
gate: {waits: blocking}    # none, blocking (the default) or all
tag: v{version}            # the form of the tags (the default)
steps: {}                  # plugins by stage: not yet (see below)
```

| Field | Meaning |
| --- | --- |
| `parts[].repo` | `owner/name`. The part's checkout is the one whose remote (`origin`, or the part's `remote:`) has that address. vrm looks among the sources, the docs store's repos and `VRM_CHECKOUTS` |
| `parts[].branch` | Defaults to the remote's default branch |
| `parts[].publishes` | What the part's tag builds and publishes. vrm waits for it after the push |
| `parts[].pins` | Pin files in this part. Each one gets the version of the earlier part that publishes the pinned thing, and that part's published sums |
| `notes.report` | The rsm report definition that the gate runs (default `release-notes`) |
| `notes.publish` | Where freeze publishes the notes in the notes' part, as `<major>-<minor>.md`. A page already there that vrm did not write is kept |
| `notes.part` | The part that holds the notes (default: the last part) |

The parts of the definition standard:

| Part | vrm's |
| --- | --- |
| 1. A folder, one marker | `releases/<name>/release.yml` |
| 2. Found by priority | lib/anfs/definition.sh: `vrm list --json`'s `shadowed` |
| 3. Read where it is | never installed (`anfs_tool_dir vrm`: `releases`) |
| 4. Its own version | its `version:` is the release's |
| 5. Checked | `vrm show` checks the fields |
| 6. Its manifest | the file itself |

## Waiting for artifacts: `VRM_ARTIFACTS`

When a part publishes something, its tag builds it somewhere that vrm does not know about.
`VRM_ARTIFACTS` names the command that does know: a shell command line, run with `sh -c` once
the tag is pushed.

The command gets these variables in its environment:

- `VRM_RELEASE`, `VRM_VERSION` and `VRM_PART`.
- `VRM_REPO`: the part's repo, as `owner/name`.
- `VRM_TAG` and `VRM_PUBLISHES`.
- `VRM_TIMEOUT`: how many seconds it has, from `VRM_ARTIFACTS_TIMEOUT` (default 3600).

The command waits until the tag's artifacts are published. Then it prints their sums, one
`<sha256>  <file>` per line (the form `sha256sum` prints), and exits 0. Any other exit, or no
sums, stops the freeze at that part. Running freeze again runs the command again.

vrm names no provider. A provider's package ships the command, and you set it once:

```bash
vrm config set VRM_ARTIFACTS='<the adapter a provider package ships>'
```

## Settings

| Setting | Default | What it does |
| --- | --- | --- |
| `VRM_ARTIFACTS` | (none) | The command that waits for a part's artifacts. With none, the freeze stops at the first part that publishes, and says so |
| `VRM_ARTIFACTS_TIMEOUT` | 3600 | Seconds that command may take |
| `VRM_CHECKOUTS` | (none) | More directories, colon-separated, where a part's checkout may be |

## Between releases: `vrm bump`

After a release, the next push to a part bumps the versions:

- The definition that holds the release moves to the next minor's first pre-release
  (`0.51.0-dev.1`), and every later push raises `N`.
- Every definition that the push changed takes that same version.
- A version raised by hand is kept.

All of this goes into one commit, `versions: ...`, and the push is refused with "bumped: push
again". Pushing again goes through.

A repo that no release names as a part is left alone.

vrm's piece of core's git hook runner does this on pre-push
(`~/.local/lib/anfs.d/vrm/hooks/pre-push`). `anfs hooks install <repo>` wires a repo to the
runner, and `git config vrm.bump off` turns the piece off in a repo.

## Plugins

A definition's `steps:` names plugins by stage. vrm runs none yet, because the plugin contract
comes in the next slice. Until then, a definition that names a plugin stops at that stage and
says so.
