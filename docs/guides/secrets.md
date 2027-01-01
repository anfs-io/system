# Keep your organisation's secrets in its own repo

You want your agents and your tools to read the keys and tokens your organisation uses without a
password manager asking you each time, on every host (a computer running anfs) that works for it,
and without the secrets ever being readable in git. This is how anfs keeps an organisation's
secrets: each value is encrypted in a file of the organisation's own repository (its `.anfs`),
and each host that may read them has its own key, which never leaves it.

- **This host's key**: one per host, for every organisation, a file only you can read
  (`~/.local/state/anfs/tools/vsm/age.key`). Its public half (`age1...`) is what you share.
- **The organisation's secrets**: `secrets/secrets.toml` in its `.anfs`. The names are readable,
  the values are not: each is encrypted to every host on its list of readers.
- **A reader**: a host on that list. Every reader decrypts with its own key alone; adding or
  removing one encrypts every value again.

It needs three packages: `anfs/age` (makes the key), `anfs/fnox` (encrypts and decrypts) and
`anfs/vsm` (the commands).

```sh
ppm install anfs/age anfs/vsm
```

## The first host: make its key and the organisation's file

```sh
anfs secret setup anfs --commit   # this host's key, the file, this host its first reader
```

`anfs secret setup <org>` (vsm's `vsm secret init <org>`) does both at once (`vsm key create`,
then `anfs secret reader add <org>`) and does nothing when both are there. A machine's first setup
runs it for the organisation whose fleet it starts, and `fleet join` for the one it joins. `--commit`
commits the new file in the organisation's repository; push it as you push any change there.

## Set a secret

```sh
printf %s "$TOKEN" | anfs secret set anfs/push-token --commit   # from a pipe
anfs secret set anfs/push-token --commit                        # or typed, hidden, twice
```

The value is never an argument (so never in your shell's history or a process list), never shown
and never logged. Setting a secret needs no key: it is encrypted with the readers' public keys.

## Read one

```sh
anfs secret get anfs/push-token                       # the value alone, for a program
anfs secret exec anfs/push-token -- ./deploy          # PUSH_TOKEN in deploy's environment
anfs secret exec TOKEN=anfs/push-token -- ./deploy    # named TOKEN instead
```

A bare name (`anfs secret get GH_TOKEN`) is one of your own secrets, from your password manager,
not the organisation's.

Your coding agents and tools get the organisation's secrets without asking: in a session in one of
the organisation's spaces, a command your shell wraps for its keys (`gh`, `pi`, `opencode`,
`claude`) takes the organisation's value first (`<COMMAND>__<NAME>`, else `<NAME>`), and yours
from your password manager for what the organisation does not hold. It asks once for them all:

```sh
anfs secret export GH_TOKEN CLAUDE__ANTHROPIC_API_KEY   # NAME=value and a NUL each, for a program
```

An organisation with none of them here is quiet, and is not asked again for a minute
(`ANFS_FNOX_ORG_TTL`).

`anfs secret` never asks and never waits: when it cannot answer it says why and exits with a
code a program can act on.

| Exit | Means | What to do |
|---|---|---|
| 0 | the value | |
| 1 | not found, or this host is not one of its readers | `anfs secret reader list <org>`; a reader adds this one |
| 64 | the name is not one (`<org>/<name>`: letters, digits, `-`, `_`) | |
| 69 | unavailable: no secrets manager here, or the organisation's repo is not on this host | `ppm install anfs/vsm`; `anfs source pull <org>/anfs` |
| 77 | locked: no key on this host, or it waited on a person (stopped after 20 seconds) | `vsm key create` |

## Add a second host (Sapphire)

On the new host, make its key and print its public half:

```sh
ppm install anfs/age anfs/vsm
vsm key create
vsm key show                   # Key: age1...
```

On a host that is already a reader, add it by that key, then push:

```sh
anfs secret reader add anfs age1... --name sapphire --commit
```

Every secret is encrypted again, to both hosts. Pull the organisation's repository on the new
host (`anfs source pull anfs/anfs`), and it reads them:

```sh
anfs secret reader list anfs   # mac and sapphire; CURRENT yes for this one
anfs secret get anfs/push-token
```

Only a reader can add another while the file has secrets in it (it must decrypt them to encrypt
them again). When the file is still empty, a new host may add itself: `anfs secret reader add
anfs` there.

## Remove a host

```sh
anfs secret reader remove anfs sapphire --commit
```

Every secret is encrypted again to the readers left; the last reader stays. What the removed
host read before is not taken back (git keeps the old file): change those secrets' values too
(`anfs secret set`).

## What is where

| | Where | Shared |
|---|---|---|
| This host's key | `~/.local/state/anfs/tools/vsm/age.key`, 0600 | never: it does not leave this host |
| Its public half | `vsm key show` | with a reader, to be added |
| The organisation's secrets | `secrets/secrets.toml` in its `.anfs` | in git, encrypted |
| Which hosts read them | the file's `recipients`, a name beside each key | in git |

A lost key is a new one: `vsm key create` after moving the old file away, then a reader adds the
new public key and removes the old one. With no other reader left, the secrets are gone with it:
set them again.
