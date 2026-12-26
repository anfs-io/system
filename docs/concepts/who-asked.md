# Who asked for it

So you have installed things with anfs in more than one way: a package by hand, a stack that
brought twenty more, a container that needed a package of its own. Now you want to take one of
them away without breaking the others, or clean up what is left over. This page is how anfs
knows what it may remove: for each thing it installs, it writes down who asked for it, and it
takes the thing away only once nobody does. At the end you will know who can ask, what remove,
prune and implode each do, which kinds keep this today, and how to read it on your machine.

## Who can ask

Each thing keeps a list of who asked for it. Every entry in the list is a short label (a
command's help calls it a claim, as in `--by <CLAIM>`):

| Label | Who asked |
| --- | --- |
| `manual` | you, by hand: `ppm install node`, `psm install pmm-images` |
| `stack:<org>/<stack>` | a stack: `stm install system` asks as `stack:anfs/system` |
| `container:<org>/<name>` | a container that needs a package on the host (its `depends:`) |
| `dep:<org>/<package>` | an installed package that depends on this one |

The tool that installs the thing (ppm, which installs packages, or psm, which installs skills)
stores the label and matches it again on remove; it never reads anything into it. A stack, a
container and a package's dependencies all ask the same way, so one package can be asked for by
several of them at once:

```mermaid
flowchart LR
  Y["you: ppm install node"] -->|manual| N
  S["stm install system"] -->|stack:anfs/system| N
  P["psm, installed, depends on node"] -->|dep:anfs/psm| N
  N["anfs/node<br/>asked for by: manual, stack:anfs/system, dep:anfs/psm"]
```

A stack asks for everything in it, the stacks it builds on included, and each of those stacks
asks for its own as well. A package installed with no list at all counts as yours (`manual`), so
nothing is ever taken away that you did not let go of.

## Removing lets go of one ask

`ppm remove node` does not mean "delete node". It means "I no longer ask for node": ppm drops
your `manual` and removes the package only if the list is then empty. Otherwise it stays, and
ppm says why: `keep   anfs/node: still asked for by stack:anfs/system`. The others ask the same
way under their own name: `stm remove system` lets go of `stack:anfs/system` in ppm and psm, and
`pcm remove ui` lets go of `container:anfs/ui`. What you also installed by hand stays.

Two guards come with it. Removing by hand what an installed package still depends on, with
nothing else asking for it, is refused, naming the package that needs it; `-f` removes it anyway
and says what it breaks. And
`-n` on any remove prints the plan, what goes, what stays and why, and changes nothing.

## Pruning: what nobody asks for any more

When a package goes, its own asks go with it: the `dep:` labels it put on its dependencies are
dropped. Those dependencies are not removed then and there; they are now asked for by nobody.
`ppm prune` finds them and removes them, dependents first, after asking (`-n` lists them, `-y`
does not ask).

`psm prune` is narrower, because psm removes a skill as soon as nobody asks for it: it takes
away the skills the skills CLI installed that psm never wrote down, and links to skills no
source has any more.

## Removing everything: implode

`anfs implode` takes the toolkit off the machine whoever asked: the other installed stacks, last
installed first, then each tool's own implode (wsm, psm, pmm, pcm), then the `system` stack, then
ppm's implode, which removes every package that is left, then the sources. Your spaces' contents
are kept. `-n` prints the whole plan first.

## Which kinds keep this today

| Kind | Who asked is written down | Where |
| --- | --- | --- |
| Packages (ppm) | yes, a list per package | `~/.local/state/anfs/tools/ppm/installed/<org>/<package>.yml`, its `by:` |
| Skills (psm) | yes, a list per skill | `~/.local/state/anfs/tools/psm/skills.yml`, each skill's `by:` |
| Stacks (stm) | what each stack installed, and the stack that brought it in | `~/.local/state/anfs/stacks/<org>/<stack>.yml` |
| Containers (pcm) | no list of their own; they ask for packages | the containers themselves |
| Machines (pmm) | no | the machine itself |
| Spaces (wsm), and a space's skills | no | the space itself |

So packages and skills are the only kinds with a list of who asks. A stack does not ask for a
container or a machine; instead stm notes whether each was already there when the stack
installed it, and `stm remove` removes one only if the stack put it there and no other
installed stack holds it. A stack has no list of who asks for it either: `stm remove` removes
the stacks you name, and the stacks they build on stay installed. A space's skills are installed
by wsm into the space's own directory, not into psm's list (see
[Spaces](spaces.md)), and a space does not ask for packages.

## Reading it

| To see | Run |
| --- | --- |
| who asked for one package | `ppm show node` (its `Requested by:`) |
| every package and who asked | `ppm list --columns=package,by`, or `ppm list --json` |
| what one stack asked for | `ppm list --by='stack:anfs/system'` |
| every skill and who asked | `psm list` (its `BY` column) |
| one skill | `psm show pmm-images` |
| a stack's resources and the stack that brought each in | `stm show system` (its `FROM` column) |
| the packages a container depends on | `pcm show ui` (its `packages`) |
| what a remove would take, and what it keeps | `ppm remove -n node`, `stm remove -n ui` |

Each tool's full commands are in its README: [ppm](../../packages/ppm/README.md#who-asked-removing-and-pruning),
[psm](../../packages/psm/README.md#who-asks), [stm](../../packages/stm/README.md) and
[pcm](../../packages/pcm/README.md). How resources are written and found is
[Resources](resources.md).
