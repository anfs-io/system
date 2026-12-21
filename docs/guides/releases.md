# Release a set of repos together

Say your work ships from more than one repository: a spec, a daemon, the toolkit that pins the
daemon. You want to release them together, as one version. That means every part gets tagged in
order, what one part publishes gets pinned by the next, and the release notes are checked
against what was actually done. **vrm**, the release manager, does this from a definition you
write once. If a release stops partway, it says exactly where, and running it again picks up
from that point.

**At the end** each part is tagged with the release's version and pushed, the pins are set to
what was published, and the notes are in the docs. The release's record sits in your docs store,
with the outcome of every step. Between releases, each push gives what changed the next
pre-release version (`0.51.0-dev.1`, `-dev.2`, and so on).

**What you need first:**

- A space with a docs store whose commits carry `Dsm-Item:`
  ([Keep your work in a docs store](dsm.md)), and rsm for the notes
  ([Get reports of what your space did](reports.md)).
- `ppm install core/vrm`.

The full reference is vrm's [README](../../packages/vrm/README.md).

```mermaid
flowchart LR
  DEF["releases/NAME/release.yml"] --> CUT["vrm cut<br/>the window, the version"]
  CUT --> GATE["vrm gate<br/>rsm checks the window"]
  GATE --> FREEZE["vrm freeze<br/>each part: versions, pins,<br/>notes, tag, push, artifacts,<br/>formula"]
  FREEZE --> REC["vrm record<br/>the record in the store"]
```

## 1. Write the definition

The definition goes in one of your sources, at `releases/<name>/release.yml`:

```yaml
version: 0.1.0
parts:
  - {name: spec, repo: you/spec}
  - {name: daemon, repo: you/daemon, publishes: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}}
  - {name: main, repo: you/main, pins: [packages/yourd/pins.yml]}
notes: {report: release-notes, publish: docs/releases/}
gate: {waits: blocking}
```

The parts are released in the order you list them. Each `repo:` is the address of a part's
remote, and vrm finds your checkout of it. Run `vrm show <name>` to see where each one is.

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

The gate stops the release if the window has blocking findings, such as an item marked done
that no commit backs. Fix them, or change what the gate waits on (`gate.waits`).

If the freeze stops, it says which part and step. Fix the cause and run `vrm freeze <name>`
again.

A part that publishes something is built by its tag, somewhere vrm does not know. Its
`publishes: {sums: ...}` says where the build's `SHA256SUMS` appears, as a URL such as
`{web}/releases/download/{tag}/SHA256SUMS` (`{web}` is the part's web address, from its remote).
vrm waits until that file appears, then pins its sums in the parts after it (`vrm help
publishes`).

A part people install with Homebrew can have its release set the formula in your tap. Its
`formula: {repo: you/homebrew-tap, file: Formula/main.rb, url: "{web}/archive/refs/tags/{tag}.tar.gz"}`
says which formula, in which tap repo, and where the tag's tarball is. Once the part's tag is
pushed, vrm fetches the tarball and takes its sha256, sets the formula's `url` and `sha256`, then
commits and pushes the tap. Only releases do this, never a pre-release. `vrm freeze <name> -n`
prints the formula as it would be (`vrm help formula`).

## 4. Between releases

Wire each part's repo to anfs's git hooks once:

```bash
anfs hooks install <repo>
```

After that, a push that changes something gets the next pre-release version committed for it,
and the push is refused with `bumped: push again`. Push again and it goes through.
