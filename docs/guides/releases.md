# Release a set of repos together

Say your work ships from more than one repository: a spec, a service, the toolkit that pins the
service. You want to release them together, as one version. That means every part gets tagged in
order, what one part releases gets pinned by the next, and the release notes are checked
against what was actually done. **vrm**, the release manager, does this from a resource you
write once. If a release stops partway, it says exactly where, and running it again picks up
from that point.

**At the end** each part is tagged with the release's version and pushed, the pins are set to
what was published, and the notes are in the docs. The release's record sits in your document store,
with the outcome of every step. Between releases, each push gives what changed the next
pre-release version (`0.51.0-dev.1`, `-dev.2`, and so on).

**What you need first:**

- A space with a document store whose commits carry `Dsm-Item:`
  ([Keep your work in a document store](dsm.md)), and the release-notes skill for the notes
  ([Get reports of what your space did](reports.md)): the gate writes none, it publishes the
  ones you have written for the window.
- `ppm install anfs/vrm`.

The full reference is vrm's [README](../../packages/vrm/README.md).

```mermaid
flowchart LR
  DEF["releases/NAME/release.yml"] --> CUT["vrm cut<br/>the window, the version"]
  CUT --> GATE["vrm gate<br/>the window's facts checked"]
  GATE --> FREEZE["vrm freeze<br/>each part: versions, pins,<br/>notes, tag, push, artifacts,<br/>formula"]
  FREEZE --> REC["vrm record<br/>the record in the store"]
```

## 1. Write the resource

The resource goes in one of your sources, at `releases/<name>/release.yml`:

```yaml
version: 0.1.0
parts:
  - {name: spec, repo: you/spec}
  - {name: service, repo: you/service, releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
  - {name: main, repo: you/main, pins: [packages/yourd/pins.yml]}
notes: {report: release-notes, publish: docs/releases/}
gate: {waits: blocking}
```

The parts are released in the order you list them. Each `repo:` is the address of a part's
remote, and vrm finds your checkout of it. Run `vrm release definition show <name>` to see where each one is.

## 2. See what it would do

```bash
vrm cut <name> -n
```

This prints each part's window (from your last release to now) and every step the freeze would
take. Nothing is changed.

## 3. Release

```bash
vrm cut <name>
vrm gate <name>
vrm freeze <name>
vrm record <name>
```

The gate prints one table: what it checked, a row each, THING RULE STATUS DETAIL. It first
validates each part's repo as the cut found it: anfs's repository rules (`anfs source validate`),
each tool's rules for what the repo holds (`ppm validate`, ...), and that the repo runs
anfs's git hooks. A fail there stops the release: fix it, then cut and gate again. Then it stops
the release if the window has blocking findings, such as an item marked done that no commit
backs. Fix them, or change what the gate waits on (`gate.waits`). `vrm gate <name> -n --json`
gives every row and changes nothing.

The notes are yours to have written before the gate: ask an agent for the release notes of the
window the cut printed (the release-notes skill). The gate names them, and the freeze publishes
them. Written after the record instead, `agm routine run release-notes --input release='<name>
<version>'` writes them from the release's own record.

With `perf: {}` in the resource, the gate also times the benchmark set of the part that holds
the resource: each tool's `-h`, and what a package's `bench/run` times on fixtures of known size.
It compares each time with the last release's on the same kind of machine, kept in
`releases/<name>/perf.tsv` beside the resource. A benchmark over +20% is a warning; one over
+100% stops the release. To release past it, give the reason: `vrm gate <name> --perf-why
"..."`. The freeze appends the times to the history (rows are never rewritten), and the notes
and the record get the table. `vrm perf list <name>` shows the history; `vrm perf list <name> --now` runs
the same set by hand before you merge, against the last release's rows, and writes nothing.

If the freeze stops, it says which part and step. Fix the cause and run `vrm freeze <name>`
again.

A part that releases something is built by its tag, somewhere vrm does not know. Its
`releases_to: {sums: ...}` says where the build's `SHA256SUMS` appears, as a URL such as
`{web}/releases/download/{tag}/SHA256SUMS` (`{web}` is the part's web address, from its remote).
vrm waits until that file appears, then pins its sums in the parts after it (`vrm help
releases-to`).

A part people install with Homebrew can have its release set the formula in your tap. Its
`formula: {repo: you/homebrew-tap, file: Formula/main.rb, url: "{web}/archive/refs/tags/{tag}.tar.gz"}`
says which formula, in which tap repo, and where the tag's tarball is. Once the part's tag is
pushed, vrm fetches the tarball and takes its sha256, sets the formula's `url` and `sha256`, then
commits and pushes the tap. Only releases do this, never a pre-release. `vrm freeze <name> -n`
prints the formula as it would be (`vrm help formula`).

## 4. Between releases

Nothing is bumped between releases: the freeze sets every version, once, at the release. A
commit or a push changes no version. The gate checks that each part's repo runs anfs's git
hooks. A part that is one of your sources is wired by `anfs source pull`; wire any other once:

```bash
git -C <repo> config core.hooksPath ~/.local/lib/anfs-git-hooks
```
