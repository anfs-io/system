---
name: hrm
description: "How to write and read people with hrm - a person's record (people/<handle>/person.yml in a source: name, identities, level, timezone, never a secret), a space's seats (space.yml's people:, a role and a person, one owner), and resolving a git email, GitHub or Tailscale login to a handle. Use when asked to add a person, give someone a seat or role in a space, make someone a space's owner, find who a commit's author or a login is, say who you are working for, or fix what `hrm validate` reports; not for granting access (invite and revoke are not built)."
---

# hrm: people and the seats they fill

**hrm** (the human resource manager) owns two things, both in the sources:

- **A person's record**: `people/<handle>/person.yml` in a source, a resource like any other:
  found across the sources by priority, a bare handle the highest-priority source's, a lower one
  shadowed and reached by `source/handle`.
- **A space's seats**: the `people:` key of a `space.yml`, each seat a role and the person in it.

Every other tool asks hrm (its lists' `--json`), never reads the records or `people:` itself; so
do you. `hrm --help` and `hrm <command> --help` have every option.

## Reading

```bash
hrm ls                      # PERSON STATUS NAME LEVEL SEATS (--json: identities, timezone, path)
hrm show jdoe               # the record and every seat the person fills
hrm seat list 'acme/*'          # SPACE ROLE PERSON OWNER (--json: the record each resolves to)
hrm show --identity jane@example.com          # an identity to a handle (git:, github:, tailscale:)
hrm show                  # who you are: ANFS_HRM_ME, else your git user.email
hrm validate                # what is wrong with the records (seat validate: the seats); exit 1 on a fail
```

Use `resolve`, not a grep of the records, to turn a commit author, a GitHub login or a Tailscale
login into a person: it is case-blind, knows every kind, and refuses an identity two people
claim.

## Writing a record

```bash
hrm create --github JaneDoe --name "Jane Doe" --git jane@example.com --timezone Asia/Singapore
hrm create asmith --source acme --level employee --github asmith
```

What it writes (and what you may write by hand, then check with `hrm validate`):

```yaml
# people/jdoe/person.yml
name: Jane Doe
identities:
  git: [jane@example.com]        # the emails they commit with: a list (one string is read too)
  github: janedoe                # their GitHub login
  tailscale: jane@example.com    # their Tailscale login
level: employee                  # one of ANFS_HRM_LEVELS; left out, the lowest (consultant)
timezone: Asia/Singapore
```

- **The handle** is the directory's name: lower case letters, digits and inner hyphens. With no
  handle given, `hrm create` takes the GitHub login, lowered. Never rename one: seats and other
  records name it.
- **The level** is the person's, for the whole organisation (`consultant`, `employee`,
  `trusted` by default; the setting `ANFS_HRM_LEVELS` lists them, lowest first). Never raise someone's
  level unasked: a level is what they may reach, and the lowest is the default on purpose.
- **Never a secret**: no password, token or key, in any field. `hrm validate` fails a key
  named like one. A secret goes in the person's own vault.
- **Never a real person in a fixture, an example or core's docs.** Use made-up names and
  `example.com`. A real organisation's records live in its own (private) source, usually its
  root source, where its spaces are.
- `hrm create` writes the file; `--commit` commits it in the source, that file alone (without it,
  commit it there as you would any resource).

## Writing seats

```bash
hrm seat create acme/ops CEO jdoe --owner     # the owner seat: the one accountable for the space
hrm seat create acme/ops EA asmith
hrm seat remove acme/ops EA asmith
```

What it writes in the space's `space.yml` (in the source, comments kept):

```yaml
people:
  - role: CEO
    person: jdoe
    owner: true
  - role: EA
    person: asmith
```

- **The role is the space's own word** (CEO, EA, maintainer): organisational, free text. It
  grants nothing: what a person may reach is their record's `level`, never their role.
- **One owner per space.** `--owner` where another seat is the owner is refused; `-f` moves it,
  and says so. Ask the person before moving an owner.
- **The person must have a record** first (`hrm create`). A bare handle is the space's own source's
  record when it has one (the organisation's), else the highest-priority one; `source/handle`
  names one exactly.
- A child space is separate work with its own seats; a seat is not inherited.
- **Agents are not people**: never seat an agent. An agent acts for a seat.
- `--commit` commits the `space.yml` in its source; without it, commit it there yourself.

## Checking

`hrm validate` (`hrm validate [person...]`; `--json` for a program, `--status=fail` for
the fails only) reports, as `THING RULE STATUS DETAIL`: a record that does not parse or is not a
map, a bad handle, an unknown level, a key that names a secret, an identity two people claim
(fail); no name, an unknown key, an unknown timezone (warn). `hrm seat validate [space...]`: a
seat naming no record, a seat with no role or no person, `people:` not a list, `owner:` not true
or false, two owners (fail); the same seat twice (warn). Run both after every hand edit; exit 1
means a fail is left (`--strict`: a warn too). Core's pre-commit hook, where a repository runs
it, validates the staged records (`hrm validate --staged`).

## Not yet

Inviting someone (their GitHub access, the tailnet, the bus) and revoking it are not built: hrm
records who people are and where they sit, and grants nothing. Do not try to grant access
through a record or a seat.
