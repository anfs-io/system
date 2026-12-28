# hrm

hrm, the human resource manager: the people of an organisation, how to recognise them (their git
emails, GitHub and Tailscale logins), their level, and the seats they fill in its spaces.

```bash
hrm ls                                  # PERSON STATUS NAME LEVEL SEATS
hrm show jdoe                           # a record and the person's seats across spaces
hrm create --github JaneDoe --name "Jane Doe" --git jane@example.com
hrm seat list 'acme/*'                      # SPACE ROLE PERSON OWNER
hrm seat create acme/ops CEO jdoe --owner      # fill a seat; seat remove empties it
hrm show --identity jane@example.com            # an identity to a handle
hrm show                              # you, from ANFS_HRM_ME or your git user.email
hrm validate                            # the records against their rules (seat validate: the seats)
```

Every list and show takes `--json`; another tool reads hrm's lists that way, never the files.
The `hrm` skill (core's `skills/hrm`) tells agents how to write records and seats.

## People: `people/<handle>/person.yml`

A person's record is a resource of the type `people/`, in any source, found as every
resource is (core's "Sources and the catalog"): a bare handle is the highest-priority record of the
sources a bare name reaches (`resolve: auto`), the same handle in a lower source is `shadowed` (`hrm show source/handle` reads
it), an explicit source's (`resolve: explicit`) is `explicit`.

```yaml
# people/jdoe/person.yml (made up: core's docs and fixtures never name a real person)
name: Jane Doe
identities:
  git: [jane@example.com]         # a list; one string is read as a list of one
  github: janedoe
  tailscale: jane@example.com
level: employee                   # one of ANFS_HRM_LEVELS; left out, the first (the lowest)
timezone: Asia/Singapore
```

- The handle is the directory's name: `[a-z0-9]`, inner hyphens. `hrm create` with no handle takes
  `--github`'s login, lowered.
- Never a secret: `hrm validate` fails a key named like one (password, token, secret, api_key,
  private_key, credential, otp).
- Records belong in the organisation's own source (its root source, beside its spaces); real
  names only ever in a private one. A person in two organisations has a record in each.
- `hrm create` writes `<source>/people/<handle>/person.yml` (the person's own source unless
  `--source`), atomically, under hrm's run lock; `--commit` (or `ANFS_COMMIT=auto`) commits it
  there, that file alone, else it says where to commit it. A record there already: 73.

## Seats: `space.yml`'s `hrm.people`

```yaml
# hrm: the space's seats: who holds each role
hrm:
  people:
    - role: CEO        # the space's own word: organisational, it grants nothing
      person: jdoe     # a handle, or source/handle
      owner: true      # the seat accountable for the space: one per space
    - role: EA
      person: asmith
```

hrm reads every space from wsm (`wsm ls --json`: each space's id and `space.yml`) and owns its
`hrm:` block (anfs-98gdy: its schema is `section.schema.yml`, which `wsm validate` checks; hrm
seat validate checks the seats' records).

- A bare handle in a seat is the space's own source's record when it has one, else the
  highest-priority one; `source/handle` is that record.
- `hrm seat create <space> <role> <person> [--owner] [-f]` appends the seat to the space's `hrm.people`
  in its `space.yml` in its source: the `hrm:` block, added at the end of the file with its
  comment when there is none, rewritten alone (comments kept where yq keeps them), the rest of the
  file as it was. The person needs a record. The same seat
  again is `unchanged`; `--owner` where another seat is the owner is refused, `-f` moves it.
  A `space.yml` of two YAML documents is refused (`wsm migrate` makes it one).
- `hrm seat remove <space> <role> [person]` removes it; a role several people fill needs the person.
  The last seat gone, the `hrm:` block goes too.
- `--commit` commits the `space.yml` in its source (`seat create`, `seat remove`); without it, nothing is.

## Identities: `resolve`, `whoami`

`hrm show --identity <identity>`: `git:<email>`, `github:<login>`, `tailscale:<login>`, `human:<handle>`,
or a bare value matched against every kind and the handles; case is ignored. The detail is the
person's, `hrm show <person>`'s, with `Identity` and `Kind` saying what matched (`--json`:
`person`, the record's `source/handle`, `handle`, `identity`, `kind` and the rest). Exit 1 when no
record has it, or when two people's records do. `hrm show` with no person resolves `ANFS_HRM_ME` when it
is set, else `git config user.email` where you run it.

## Validate

`hrm validate [person...]` (the default: `hrm validate`) and `hrm seat validate
[space...]`: the validate group's rows, `THING RULE STATUS DETAIL` (`--json` adds `file`,
`field`, `fix`), exit 1 on a fail (`--strict`: a warn too). A person is a handle,
`<source>/<handle>` or a record's directory (a path); `--staged` and `--at <rev>` validate the
records as git's index or a commit holds them (`hrm git check pre-commit` runs `--staged`). An ok
row for each record and each space with seats that has nothing wrong. Static: the records and
the `space.yml` files wsm names.

| Rule | Status | Finding |
| --- | --- | --- |
| `record` | fail | a record that does not parse, is empty or is not a map; a name no source has |
| `handle` | fail | a directory name that is not a handle |
| `level` | fail | a level `ANFS_HRM_LEVELS` does not name |
| `secret` | fail | a key named like a secret (never its value) |
| `identities` | fail | `identities:` not a map |
| `identity` | fail | an identity two people's records claim (a row for each) |
| `name`, `key`, `timezone` | warn | no name; a key hrm does not read; a zone not in `/usr/share/zoneinfo` |
| `seats` | fail | `hrm.people` not a list; a seat not a map, with no role, or no person; a space wsm does not name |
| `person` | fail | a seat naming no record (fix: `hrm create <person>`) |
| `owner`, `owners` | fail | `owner:` not true or false; two owner seats in one space |
| `seats` | warn | the same role and person twice |

## Settings

`~/.config/anfs/tools/hrm/hrm.env` documents each; this machine's values go in `hrm.local.env` beside it
(`hrm config set NAME=value`).

| Setting | Default | What it does |
| --- | --- | --- |
| `ANFS_HRM_LEVELS` | `consultant employee trusted` | the levels a record may give, lowest first; the first is the default |
| `ANFS_HRM_ME` | (empty) | who you are for `whoami`: a handle or an identity; empty, your git `user.email` |

## Not built yet

Inviting and revoking (a person's GitHub access, tailnet grant and bus account in one step), and
the tools that will ask hrm: the reports' audience from a space's owner seat, the document store's
answers recorded by handle, the dashboard's signed-in person.

## Tests

`timeout 300 bats tests/<file>.bats </dev/null` (`hrm`, `seats`, `identity`, `validate`): a temp HOME
with every XDG directory in it, this checkout's anfs libraries and wsm, and the made-up
organisation in `tests/fixtures/acme` copied in as the source `acme`. `anfs tool validate hrm`
checks the tool against the standard.
