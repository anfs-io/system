# Resources

So you want to add something of your own to anfs, a container, a machine image, a skill for
your agents, or change one that ships with it, without forking anyone's repo. Everything anfs
installs is a **resource**: a folder in a source (see
[Sources and the catalog](sources-and-the-catalog.md)) that says what the thing is. Every kind of
resource works the same few ways, so once you know them for one, you know them for all. This
page is those ways, and which kinds have which today.

## One folder each

A resource is one folder, named for the thing, inside the folder for its kind, with one file
that marks it:

```
your-repo/
  containers/grafana/compose.yml     a container, for pcm (which runs containers for you)
  images/debian-13/image.yml         a machine image, for pmm (which builds and runs machines)
  skills/rails-conventions/SKILL.md  a skill your agents read, for psm (which installs skills)
```

For every kind, a folder without its marker file (the kind's manifest) is not a resource, so you
can keep notes or drafts beside them. Everything a resource needs sits in its folder.
`anfs kind list` lists every kind and its manifest; a package that brings a tool of its own
can add a kind to that list.

## Resources, records and state

When you add your own tool, or your own things for one, it helps to know which of three
places each piece belongs in:

- **A resource** says what something is or should be: you write it on purpose, it lives in a
  source with its manifest file (the marker above), and any space can use it. Packages,
  containers, images, skills and spaces are resources.
- **A record** says what happened or what is known: a tool or an agent writes it over time, in one
  space's document store, as Markdown with front matter. Today the record types are dsm's documents
  and items.
- **State** is a tool's working data on one machine, such as caches and run logs: it lives under
  your XDG state directory (`~/.local/state/anfs/tools/<tool>/`), and you can throw it away.

So if you would write it once and use it in many spaces, make it a resource; if it piles up as
work goes on, it is a record; if it can be rebuilt, it is state.

## The same name in two places: the higher source wins

Your sources are in a priority order, yours first. When two of them have a resource with the
same name, a plain name (`grafana`) means the one in the higher source; the other is
**shadowed**: still listed, never picked by the plain name. To pick one exactly, give its
organisation too: `anfs/grafana`.

So to change something that ships with anfs, put a resource of the same name in your own repo.
Packages are the one kind that layers instead: every source's copy of a package is installed,
yours first, so your repo can ship just one file of it.

## Extending one without copying it: `from:`

Sometimes you want what ships, plus a little. Machine images can say so: an image with
`from: debian-13` is that image with your own steps on top. Naming its own name is the next one
down, so `images/debian-13/image.yml` in your repo with `from: debian-13` is the shipped image plus
yours, and that is what `debian-13` means from then on. You keep up with the shipped one for free.
Today only images have `from:`; for other kinds, a resource of the same name replaces the
shipped one whole.

## Installing one from outside your sources

Skills can also come from a repo that is not one of your sources:
`psm install <account>/<repo>:<skill>`. psm fetches a copy, and writes down that you asked for it. If
the repo or the skill name turns out to be one of your sources', you get your source's instead.
Other kinds install only from your sources today.

## Live: edit it once, it changes everywhere

A resource from one of your sources is used where it is, never copied. A skill is linked into
each agent's skills folder; a space's files are linked into the space; a package's files are
linked into your home; a container runs from its folder. Edit it in the source and every place
that uses it sees the change at once. Something installed from outside your sources is a copy,
and changes only when you update it.

## Who asked for it

When something is installed, anfs writes down who asked: you, by hand, or a stack that needs it.
Removing it only lets go of that one request; it is taken away once nobody asks for it any more.
Packages and skills keep this record today: [Who asked for it](who-asked.md).

## A tool or a skill

A tool does the same thing every time: the same input gives the same result, so you and your
agents can rely on it. A skill is instructions an agent follows with its own judgment, so two runs
need not end alike. What must always happen the same way belongs in a tool, or in the work a
service declares; what needs judgment belongs in a skill. The best pairs are both, a tool for the
mechanism and a skill that teaches your agents to use it: pcm and `pcm-containers`, dsm and its
skill.

## Help for your agents

Some kinds come with a skill that teaches your agents how to write a good one:
`pcm-containers` for containers, `pmm-images` for machine images, `hrm` for the records of
the people you work with and `dvm` for joining your hosts to a hub. Install it with
`psm install pcm-containers` and ask your agent for the container you want.

## Which kinds have which

| Kind | Higher source wins | `from:` | From outside your sources | Live | Who asked | A skill for it |
| --- | --- | --- | --- | --- | --- | --- |
| Packages (ppm) | layered instead | no | no | files linked | yes | no |
| Containers (pcm) | yes | no | no | run in place | no | `pcm-containers` |
| Images (pmm) | yes | yes | no | built in place | no | `pmm-images` |
| Machines (pmm) | yes | no | no | read in place | no | no |
| Skills (psm) | yes | no | yes | linked | yes | no |
| Spaces (wsm) | yes | no | no | linked | no | no |
| People (hrm) | yes | no | no | read in place | not installed | `hrm` |
| Hosts' records (dvm's `devices/`) | yes | no | no | read in place | not installed | `dvm` |
| Blueprints (a tool outside core) | yes | no | no | read in place | not installed | its tool's |
| Targets (the same tool) | yes | no | no | read in place | not installed | no |

Each tool's README has the details: [Reference](../reference/README.md).
