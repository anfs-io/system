# vrm: the release manager

A release freezes a reconciled state: its parts, each one a repo, are versioned and tagged
together, in order. Between releases, each part's main branch carries the next minor's
pre-release, `X.Y.0-dev.N`. ("vrm" is a placeholder name.)

A release goes through four stages. vrm writes each one to the release's state as it happens
(`$XDG_STATE_HOME/anfs/tools/vrm/<release>/current.json`, shown by `vrm status`):

1. **Cut.** Pick the window and the version. The window runs from where the last release ended
   to each part's branch now. The last release's end is its record in the document store or, failing
   that, the parts' last release tags.
2. **Gate.** One table, the validate family's rows (THING RULE STATUS DETAIL; `vrm gate -n
   --json` is it whole). First each part's repo at the cut's commit: `anfs source validate` on
   its tree then (core's layering, ownership and calls rules, where the repo declares them),
   each installed tool's `validate <noun> --at <commit>` for the kinds the commit holds
   (`ppm validate`, ...), and its git hooks path (`anfs installation validate`: none, or one
   not there, fails). A fail there stops the release, past no `-y`: fix it, cut again. Then the
   window's facts and their reconcile (`dsm fact list`), a row a finding: of the release's
   items only, those whose commits touch its parts' repos or whose `repo_names` name one (dsm's
   `--repos`, the parts' checkouts), never the whole store's. A part's `check:` runs with the
   family, and published notes must hold only items tagged `public` (`notes.items`). Blocking findings
   stop the release. That is a setting: the resource's `gate.waits`. The person may go on past
   them: the gate asks at a terminal, and `-y` goes on without one; the release's record names the
   override and the findings it passed. When the gate passes, its `notes` row names the release
   notes the store holds for the window (a report of the notes' entry, as `dsm fact list` reads
   them), which freeze publishes; the gate writes none. The person writes them before the gate
   (the release-notes skill over `dsm fact list --entry release-notes --since ... --until ...`), or,
   after the record, the routine does (`agm routine run release-notes --input release='<name>
   <version>'`).
3. **Freeze.** vrm goes through the parts in order. For each one it first reads the part's last
   CI run at the commit the cut found (GitHub Actions'): a failure stops the freeze before the
   part is changed, asked first at a terminal, and `-y` tags anyway (the step `waived`, in the
   record). Then it sets the versions, sets the pins, publishes the notes, makes the tag and
   pushes it. For a part that releases something, it then watches the run its tag started,
   stopping at once when it fails (its job, step and link), and waits for the artifacts. For a part with a formula, it then sets the tap's formula to
   the tag's tarball and pushes the tap. A failure stops the freeze at that part and step, and says
   which. Running `vrm freeze` again resumes there. Nothing that was pushed is ever undone. A
   part's branch that moved since the cut (a fix after its tag) stops it: put the branch back, or
   record its new head with `vrm part update <release> <part> head=<commit>`.
   When no part holds the release.yml (it lives in a source of its own), freeze then sets its
   `version:` where it is, committed there alone and not pushed (the step `resource`).
4. **Record.** vrm writes the release's record, a document in the document store
   (`type: document, kind: release`: the release schema, `anfs/release` 1.1.0, the kind whose
   `generated` capability names vrm), with the outcome of every step. Its fields and the ones it
   requires are the schema's, as dsm gives it (`dsm schema show anfs/release`), checked before it
   is written: a record that breaks one is refused, naming the field. Its parts (`part`, `repo`,
   `tag`, `commit`), the gate (`passed`, `blocking`, `minor`), `frozen_at` and `recorded_at`. The
   next release's window starts from it.

vrm publishes `release.frozen` and `release.recorded` on the bus. Both have the subject
`<release>/<version>`.

## Install

```bash
ppm install anfs/vrm
```

It depends on anfs/core and anfs/dsm, and reads the document store through dsm. Its package
declares the release schema (`meta.schemas: [anfs/release]`), which a store names in its
`store.yml` `schemas:` (`dsm schema add <store> anfs/release`).

## Commands

| Command | What it does |
| --- | --- |
| `vrm release definition list` | The release resources in the sources: `RELEASE VERSION PARTS`, the release its `<org>/<name>` (`--json`: `release`, `version`, `parts`, `path`, `shadowed`) |
| `vrm release definition show <release>` | One resource: its parts, notes and gate, and where each part's checkout is |
| `vrm status <release>` | The release under way: `STAGE PART STEP OUTCOME DETAIL` |
| `vrm cut <release> [-n] [-f] [--version X.Y.Z]` | Start a release: its window and its version (default: the resource's, without its pre-release) |
| `vrm gate <release> [-n] [-y] [--json]` | The validate family on each part at the cut (`anfs source validate`, each tool's `validate <noun> --at`, the hooks path from `anfs installation validate`: a fail stops it), then the reconcile of the window (`dsm fact list`): blocking findings stop it, unless the person goes on past them (asked; `-y`); then perf. One table, THING RULE STATUS DETAIL. A part whose repo runs no git hooks fails it, naming the fix: its `core.hooksPath` at core's runner (`git config core.hooksPath ~/.local/lib/anfs-git-hooks`; a source's is set by `anfs source pull`) |
| `vrm freeze <release> [-n] [-y]` | Check each part's CI, version, tag and push it in order, watch its tag's run and wait for what it releases, set a tap's formula. `-n` lists the steps left, and prints the formula as it would be; `-y` goes on past a failed CI or a stopped gate |
| `vrm perf list <release> [--last] [--host=H]` | The performance history: `RELEASE DATE HOST BENCHMARK SIZE MS`, `--last` the last release's rows (of `--host`'s host when it names one) |
| `vrm perf list <release> --now [package...]` | The benchmark set timed here, by hand: its rows on stdout and only they, `BENCHMARK SIZE MS` (piped, TSV to redirect; `--header` a first line of the keys; `--json`); on stderr each row against the history's last release of this host (the resource's `perf.warn`, `perf.fail`, `perf.floor`): over +20% warns, over +100% fails (exit 1). No package: the packages of the checkout that holds the release (minutes; `--sizes 1000` for a quick one); a package or a source's directory: its. Writes nothing but its fixtures (`~/.cache/anfs/bench`) |
| `vrm part update <release> <part> head=<commit>` | Record a part's new head (default: its branch's now) in the release under way, once its freeze has begun |
| `vrm record <release> [--no-commit]` | Write the release's record in the document store, and commit it with the notes' report when left uncommitted |
| `vrm migrate [-n] [--item id] [--no-commit]` | Move the store's release records written at `anfs/release` 1.0.0 to 1.1.0 (`frozen` to `frozen_at`, a part's `name` to `part`, the gate's `passed`, `recorded_at`), their bodies as they were; one commit. `vrm cut` stops on one not moved, naming this |
| `vrm release definition validate [release...] [--json]` | Each release's rules: its resource (`release.yml`), then its records in the document store against the release schema (`dsm schema show anfs/release`: each field, the required ones; one written at the schema's 1.0.0 a fail, moved by `vrm migrate`). Under `--at` and `--staged` (the gate's, a hook's) the resource only |
| `vrm config list \| set NAME=value` | vrm's settings |

`vrm help releases`, `vrm help releases-to`, `vrm help formula` and `vrm help freeze` are the manual.

`cut -n` changes nothing. It prints the window of each part and every step that freeze would
take.

The document store is chosen like dsm's: `--store <store>` (any of its names), `--space`, else the current
directory's store, else the only one.

Exit codes:

- 0: done.
- 1: not found; stopped by the gate or by a step.
- 64: usage.
- 69: unavailable (no dsm).
- 73: a release is already under way (`cut -f` replaces it, but only before its freeze begins).

## Resources

A release is a source resource, `releases/<name>/release.yml`. It is data only, and it works
like every other resource (core's lib/anfs/resource.sh). If two sources have a release of
the same name, the higher-priority source's wins, and `vrm release definition show <source>/<name>` reads the
shadowed one. A release is read where it is and never installed.

```yaml
version: 0.50.0            # the release's: freeze sets X.Y.Z; nothing raises it between releases
parts:                     # in order: each part is tagged after the one before it
  - {name: events, repo: anfs-io/events}
  - {name: runtime, repo: anfs-io/runtime,
     releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
  - {name: extensions, repo: anfs-io/anfs-extensions, versions: own}   # tagged, its packages' own versions
  - {name: core, repo: anfs-io/system, pins: [packages/anfsd/pins.yml],
     version_file: distro/lib/anfs/VERSION,
     formula: {repo: anfs-io/homebrew-tap, file: [Formula/anfs-core.rb, Formula/anfs-agents.rb, Formula/anfs-fleet.rb],
               url: "{web}/archive/refs/tags/{tag}.tar.gz"}}
notes: {report: release-notes, publish: docs/releases/}
gate: {waits: blocking}    # none, blocking (the default) or all
tag: v{version}            # the form of the tags (the default)
perf: {}                   # the gate's benchmark set and history (see below)
steps: {}                  # plugins by stage: not yet (see below)
```

| Field | Meaning |
| --- | --- |
| `parts[].repo` | `owner/name`. The part's checkout is the one whose remote (`origin`, or the part's `remote:`) has that address. vrm looks among the sources, the document store's repos and `ANFS_VRM_CHECKOUTS` |
| `parts[].branch` | Defaults to the remote's default branch |
| `parts[].releases_to.sums` | Where the sums of what the part's tag builds appear, as a URL template (below). vrm waits for it after the push |
| `parts[].pins` | Pin files in this part. Each pin whose `repo:` is an earlier releasing part's gets that part's tag and its released sums |
| `parts[].versions` | `release` (the default): freeze's `versions` step sets the part's resources to the release's version. `own`: the part is tagged with the release (in its order, even when unchanged) and pushed, but its resources keep their own versions: no `versions` step, and no `version_file` |
| `parts[].version_file` | A file in the part's repo that carries the release's version, one line, for readers that do not parse YAML (anfs's `distro/lib/anfs/VERSION`, which `anfs --version` reads). Freeze's `versions` step sets it with the resources, in the same commit |
| `parts[].check` | A command the gate runs with bash in the part's checkout, which must be at the cut's commit with no changes of its own (a Go repo's `go test ./... && go vet ./...`): its exit fails the gate, as a family's fail does. Its output is kept beside the release's state (`check-<part>.log`); `gate -n` does not run it |
| `parts[].ci` | `required`: no CI run found at the cut's commit (or a forge vrm does not read) stops the freeze's `ci` step as a failed run does (asked at a terminal, `-y` goes on, waived). `optional` (the default): unknown, said |
| `parts[].formula` | A Homebrew formula the part's release sets to its tag's tarball: `repo` (the tap, `owner/name`, found like a part's checkout), `file` (one, or a list: several formulas from the one tarball), `url` (a template, as `releases_to.sums`); `remote:` and `branch:` as a part's (below) |
| `notes.report` | The entry of the store's reports the gate takes as the notes (default `release-notes`) |
| `notes.publish` | Where freeze publishes the notes in the notes' part, as `<major>-<minor>.md`. A page already there that vrm did not write is kept |
| `notes.part` | The part that holds the notes (default: the last part) |
| `notes.items` | What published notes may hold: `public` (the default) only items tagged `public` (an item's `tags:`), else the gate stops, naming each; `all` every item of the release (a public store's). Notes not published (no `notes.publish`) are not checked |

The parts of the resource standard:

| Part | vrm's |
| --- | --- |
| 1. A folder, one marker | `releases/<name>/release.yml` |
| 2. Found by priority | lib/anfs/resource.sh: `vrm release definition list --json`'s `shadowed` |
| 3. Read where it is | never installed (`anfs_tool_dir vrm`: `releases`) |
| 4. Its own version | its `version:` is the release's |
| 5. Checked | `vrm release definition show` checks the fields |
| 6. Its manifest | the file itself |

## Waiting for what a part releases: `releases_to.sums`

When a part releases something, its tag builds it somewhere that vrm does not know about. The
part's resource says where the build's sums appear, as a URL template:

```yaml
# GitHub, Gitea and Forgejo
- {name: runtime, repo: anfs-io/runtime, releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
# GitLab
- {name: runtime, repo: acme/runtime, releases_to: {sums: "{web}/-/releases/{tag}/downloads/SHA256SUMS"}}
```

vrm fills in:

- `{web}`: the part's web address, from its checkout's remote (`git remote get-url origin`, or
  the part's `remote:`). `git@host:owner/name.git`, `ssh://git@host/owner/name.git` and
  `https://host/owner/name.git` all give `https://host/owner/name`. A remote that is a path has
  none: write the URL out in full instead.
- `{tag}`: the release's tag, `v0.51.0`.
- `{version}`: the release's version, `0.51.0`.

Once the tag is pushed, vrm asks for the URL over plain HTTP (curl) every `ANFS_VRM_WAIT_INTERVAL`
seconds, until the file appears or `ANFS_VRM_WAIT_TIMEOUT` runs out. The file is in `sha256sum`'s form,
one `<sha256>  <file>` per line. Its sums go into the later parts' pins. A timeout, or a file with
no sums, stops the freeze at that part, and running freeze again waits again.

vrm names no forge: the template is in the forge's own form. Only public files can be read this
way.

## A tap's formula: `formula`

A part installed from a Homebrew tap says which formula its release sets, in which tap repo, and
where its tag's tarball is:

```yaml
- {name: core, repo: anfs-io/system,
   formula: {repo: anfs-io/homebrew-tap, file: [Formula/anfs-core.rb, Formula/anfs-agents.rb, Formula/anfs-fleet.rb],
             url: "{web}/archive/refs/tags/{tag}.tar.gz"}}
```

`file` is one formula or a list: one release, several formulas from the same tarball, each
installing its part of it (anfs's: anfs-core, distro's bin and lib; anfs-agents and anfs-fleet,
the doors' layer setup files, depending on anfs-core). Each is set to the same `url` and `sha256`, in one commit; a
formula the tap does not have stops the step before any is written.

The tap's checkout is found the way a part's is: the one whose `origin` (or `formula.remote`) is
`formula.repo`. It must be on its remote's default branch (or `formula.branch`), with no changes
of its own to the formula. After the part's tag is pushed, the freeze's `formula` step:

1. Fetches `url` (`{web}`, `{tag}` and `{version}` filled in as for `releases_to.sums`) every
   `ANFS_VRM_WAIT_INTERVAL` seconds. It stops when two fetches in a row give the same sha256, because
   a forge makes a tag's tarball on the first ask. If `ANFS_VRM_WAIT_TIMEOUT` runs out first, the step
   stops and says what it got (an HTTP error, a file that is no gzipped tar, a sum that changed).
   Running `vrm freeze` again tries again.
2. Sets the formula's top-level `url "..."` and `sha256 "..."` lines, and its `version "..."`
   line when it has one (Homebrew reads the version from the url otherwise).
3. Commits that file alone in the tap (`release <release> <version>: <file>`) and pushes the
   tap's branch. The tap is not tagged.

Only a release sets a formula: a pre-release (`X.Y.Z-dev.N`) is refused. `vrm freeze -n` (and
`vrm cut -n`) prints the formula as it would be, and the commands. The sum is the tarball's when
it can be fetched already, and a placeholder before the tag is pushed.

## Settings

| Setting | Default | What it does |
| --- | --- | --- |
| `ANFS_VRM_WAIT_TIMEOUT` | 3600 | Seconds a freeze waits for a part's sums, or its formula's tarball, to appear before it stops there |
| `ANFS_VRM_WAIT_INTERVAL` | 30 | Seconds between asks for them, and between reads of a part's CI runs |
| `ANFS_VRM_RUN_APPEAR` | 120 | Seconds the artifacts step waits for the run a tag started to show, before it waits for the sums alone |
| `ANFS_VRM_GITHUB_HOST` | github.com | A part whose remote is on this host has its CI runs read |
| `ANFS_VRM_GITHUB_API` | https://api.github.com | Where they are read; no login for a public repo, `GH_TOKEN` (else `GITHUB_TOKEN`) sent when set |
| `ANFS_VRM_CHECKOUTS` | (none) | More directories, colon-separated, where a part's checkout may be |

## Versions: at the release only

Versions change at a release, never between (anfs-0iq1y): freeze's `versions` step sets every
resource of each part (and the part's `version_file`) to the release's version, in one commit. A
part with `versions: own` (anfs's extensions, from 0.52.0) is only tagged: its packages keep the
versions they have. anfs's release puts it before core, so core, last, ends the release: its
notes and the tap's formulas come once every part is tagged.
Nothing bumps them on a commit or a push. The version `cut` takes is `--version`'s, else the
resource's without its pre-release, the next minor when that one is released already.

## Performance: `perf`

With `perf:` in the resource (`{}` for the defaults; `warn:` and `fail:` in percent, `floor:` in
ms: 20, 100, 10), the gate times the benchmark set of the part that holds the resource, after the
reconcile passes. The set is core's `lib/anfs/bench.sh`: each package's tools' `-h` (the best
wall-clock time of three, `anfs tool validate`'s help-time) and the rows its `bench/run` prints
(the package's own tools timed with their `--time` on fixtures of known size: dsm's stores of
1k, 5k and 20k items, wsm's spaces). Each time is compared with the history's last release of the
same host (`mac-arm64`, `linux-x86_64`: the machine's kind and arch, never its name):

- over `+warn%`: the gate's perf step is `warned`, and the release goes on
- over `+fail%`: `failed`, and the release stops (freeze refuses it). The person goes on past it
  with `vrm gate <release> --perf-why "<why>"` (`waived`, the reason in the record and the notes)
- a change under `floor` ms is `ok` whatever its percent; a benchmark the last release did not
  have is `new`

The timings are kept in the release's state, so a gate again compares them again without timing
them again (`--perf-again` times them again). The freeze's `perf` step, in the part that holds
the resource, after `versions`, appends them to `releases/<name>/perf.tsv` (`release date host
benchmark size ms`, tab-separated, a header; `#` lines are notes) in one commit. A row is never
rewritten, so any two releases compare, and nothing but the release writes it: the set prints
its rows (`benchmark size ms`), and the release appends them, adding the release, date and host
columns. The notes and the record get a Performance section with the table. `vrm perf list <release>`
reads the history; `vrm perf list <release> --now` runs the same set by hand, printing the same rows
on stdout (`--header` a first line, `--json`), with its compare against the history's last
release of this host on stderr.

## Plugins

A resource's `steps:` names plugins by stage. vrm runs none yet, because the plugin contract
comes in the next slice. Until then, a resource that names a plugin stops at that stage and
says so.
