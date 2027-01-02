#!/usr/bin/env bash
# pcm library: the commands, declared (lib/anfs/cli.sh). Usage lines, help, the check of what was
# typed and tab completion all come from here. Sourced by ~/.local/bin/pcm, and by the tests.

# its first kind's noun (containers): `cli_cmd "container list"` is typed `pcm list`, the method
# pcm.container.list (set before the declarations: lib/anfs/cli.sh)
CLI_NOUN=container
# What starts a service (install, up, bind: an image pulled, its health waited for,
# ANFS_PCM_HEALTH_TIMEOUT) declares --timeout 600: a toolkit API call of it may ask for up to 10
# minutes (the request's timeout); the default limit (60 s) holds unless it asks
cli_cmd "container list" "Every service defined, and its state

Every resource and its state: CONTAINER STATUS VERSION. STATUS is
running, stopped (its containers exist), shadowed (a higher-priority source
defines the name), explicit (only an explicit source defines it: pcm up
<source>/<name>), undefined (the host has its data or containers, no source
defines it), or none (never started). FROM (source/<org> or local)
is --columns or --json only: CONTAINER says it. In a project (a
compose.yml here or above, or -f) only its services, <project>/<service>;
-a, the catalog too. Inside an organisation's folder with ANFS_SCOPE=directory,
only its sources' containers; -a, every one's. What runs is pcm ps" \
  --opt "-a --all: The catalog too, in a project; every organisation's" \
  --opt "--tag TAG: Only those with one of its tags (a comma list: any of), its container.yml's tags:" \
  --example "pcm ls --status=running" --example "pcm ls --columns=container,status,from" \
  --example "pcm ls --tag database" \
  --table "CONTAINER:container STATUS:status VERSION:version :from :description :upstream :license :url :memory :toolkit :tags[]"
# show's keys (--detail): PCM_SHOW_DETAIL, declared by lib/anfs/tools/pcm/inspect.sh, where cmd_show is
cli_cmd "container show" "A service: resource, images, data, containers, ports

Resource (container.yml), images, env names, dependencies, data,
containers, ports and mounts (declared ones when nothing is created)" --arg "container" \
  --example "pcm show postgres"
cli_cmd "container path" "Print a container's directory; none: the containers' directory" --arg "[container]" --example "pcm path postgres" --result text
cli_cmd "container cd" "Go to a container's directory; none: the containers' directory" --arg "[container]" --example "pcm cd postgres"
cli_cmd "container install" "Validate and start services

Validate (pcm validate) and start services; <org>/ is every
service that organisation defines (\`anfs source install\` uses this).
-n prints up's plan for them and changes nothing; a whole source/ asks
after it" \
  --opt "-n --dry-run: Print up's plan for them (ppm's for their packages too); change nothing" \
  --opt "-y --yes: Do not ask before installing a whole source/" --arg "container-spec..." \
  --organization "organization: Whose container a local one is (default: ANFS_SPACE's, else your own)" \
  --example "pcm install postgres" --example "pcm install anfs/  # every service anfs defines (asks)" --changes --host \
  --timeout 600
cli_cmd "container up" "Start services

Start services (detached) and what they depend on: a line for each, and
next: what to run. In a project, none named is the project; a name of its
file's is that compose service. What podman compose, varlock and the hooks
print goes to the run's log; -v shows it. -n prints the plan (the podman
machine, packages, networks, directories, edges, each service started and
each bind hook) and changes nothing. --service starts only those compose
services of the one named (and what they depend on). A compose service
its container.yml marks optional is started when it can: its failure is said,
not the service's. Other options go on to podman compose" \
  --opt "-n --dry-run: Print the plan: what starts, is made or bound, and why; change nothing" \
  --opt "-s --service NAME...: Only that compose service of the one named (once each)" \
  --passthrough --arg "[container...]" \
  --example "pcm up glitchtip  # and postgres, valkey: what it depends on" \
  --example "pcm up openbao -s openbao  # not its snapshots service" \
  --example "pcm up -v glitchtip  # show what podman compose prints" --changes --host \
  --timeout 600
cli_cmd "container build" "Build services' images

Build the images of services whose compose.yml has build: (podman compose
build), with pcm's env and override as up gives them; nothing is started. In
a project, none named is the project; a name of its file's is that compose
service. up and run build an image only when it is not there: build is how a
changed Containerfile reaches them. What podman compose prints goes to the
run's log; -v shows it. -n prints each image it would build and changes
nothing. Other options go on to podman compose build" \
  --opt "-n --dry-run: Print the images it would build; change nothing" \
  --passthrough --arg "[container...]" \
  --example "pcm build  # in a project: its services" \
  --example "pcm build -v myapp/tests --no-cache" --changes --host
cli_cmd "container down" "Stop services

Stop services; refuses if running services depend on them; in a
project, none named is the project. -n prints what stops (dependents
first) and changes nothing; other options go on to podman compose" --passthrough \
  --opt "-f --force: Stop the dependents first" \
  --opt "-n --dry-run: Print what stops and what it leaves; change nothing" --arg "[container...]" \
  --example "pcm down glitchtip" --example "pcm down -f postgres  # and what runs on it" --changes --host
cli_cmd "container remove" "Down, then delete everything pcm created for it

Down, then delete everything pcm created for it: containers,
networks, built images, its data (its organisation's containers/<name>/);
runs dependencies' unbind hooks; lets go of the packages its
container.yml depends: on (each removed once nobody else asks for it).
The resource is kept. The plan comes first; -n prints only it, with
ppm's plan for the packages it lets go of (ppm remove -n)." \
  --opt "-y --yes: Do not ask before deleting" --opt "-f --force: Stop running dependents" \
  --opt "-n --dry-run: Print the plan, ppm's for its packages too; change nothing" --arg "container..." --changes --host
cli_cmd "container bind" "Run a service's bind hook for a host-run consumer

Run the service's bind hook for a consumer that is not a pcm
resource (a host-run app), as up runs it for a dependent: starts the service
if it is not running, waits for it to be healthy; settings are key=value args.
Prints the hook's KEY=VALUE lines (secrets: never logged); --json, an object.
-n prints the plan (up's, when it is not running) and runs no hook" \
  --opt "--as NAME: ANFS_PCM_DEPENDENT, who it is for (default: external)" \
  --opt "-n --dry-run: Print the plan: its start, if needed, and the hook; change nothing" \
  --arg "container" --arg "[setting...]" --changes --host --timeout 600
cli_cmd "container unbind" "Run a service's unbind hook for that consumer

Run the service's unbind hook for that consumer, with the
same settings; a service that is not running is not started (what
it bound is left in place, exit 1). -n prints the hook it would run" \
  --opt "--as NAME: ANFS_PCM_DEPENDENT, who it was for (default: external)" \
  --opt "-n --dry-run: Print the hook it would run; change nothing" \
  --arg "container" --arg "[setting...]" --changes --host
cli_cmd "container ps" "Running containers: CONTAINER STATUS SERVICE IMAGE PORTS FROM

Running containers, a row each: CONTAINER (the service's) STATUS (podman's)
SERVICE (the compose service; a one-off's own name, which logs -s takes)
IMAGE PORTS FROM (as pcm list's). A project's are <project>/<service>; in a
project only its own, -a every one. Every resource, running or not, is
pcm list; podman's own view is podman ps --filter label=io.pcm.id" \
  --opt "-a --all: Every container, in a project too" \
  --table "CONTAINER:name STATUS:status SERVICE:service IMAGE:image PORTS:ports[] FROM:from :container :oneoff"
cli_cmd "container exec" "Run a command in a running service's container

Run a command in a running service's container: <service> -- <cmd>..." --passthrough \
  --example "pcm exec postgres -- psql -U postgres" \
  --opt "-u --user USER: As that user" --opt "-s --service NAME: In that compose service" \
  --arg "container" --arg "cmd..."
cli_cmd "container logs" "A service's logs

A service's logs (podman compose logs): every compose service's
containers, or -s NAME's; one-offs only when -s names one (pcm ps). Other
options, or any after --, go on to compose logs" --passthrough \
  --opt "-f --follow: Keep following" --opt "--tail N: The last N lines of each" \
  --opt "--since TIME: From then on (a timestamp, or 10m)" \
  --opt "-s --service NAME: Of that compose service, or that one-off" --arg "container" \
  --example "pcm logs glitchtip -f" --example "pcm logs glitchtip -s worker --tail 50" --grant read --result text --grant-write-if follow
cli_cmd "container run" "A one-off container of a service

A one-off container of a service (compose run): its image, env,
network, mounts and labels; removed on exit. No command runs what the service
runs. Starts what it requires (its depends_on, compose depends_on) as up
does. --setting NAME=VALUE sets one of its .env.schema's variables for this
run alone (a secret or one pcm sets is refused): through the toolkit API the
caller's environment never reaches the run, its settings are this param.
For a stock image, plain podman run --rm <image> is the tool" --passthrough \
  --opt "--keep: Keep the container when it exits" --opt "-u --user USER: As that user" \
  --opt "--setting NAME=VALUE...: A variable its .env.schema declares, for this run (once each)" \
  --opt "-s --service NAME: Of that compose service (needed when there are several)" \
  --arg "container" --arg "[cmd...]"
cli_cmd "container shell" "A login shell in a running service's container

A login shell in a running service's container, the user's own;
with -- <cmd>... it is exec" --passthrough \
  --opt "-u --user USER: As that user" --opt "-s --service NAME: In that compose service" \
  --arg "container" --arg "[cmd...]"
cli_group snapshot "Saved copies of a service: its containers' images and its data"
cli_cmd "snapshot list" "A service's snapshots: SNAPSHOT STATUS (active)

A service's snapshots: SNAPSHOT STATUS. active is the one it runs from,
until a plain pcm reset <container>" --arg "container" \
  --table "SNAPSHOT:name STATUS:status"
cli_cmd "snapshot create" "Save the service as it is

Save the service as it is: containers committed to images, its data
copied; with no name, named for the time. -n prints the plan and changes
nothing; replacing one of that name asks after it" \
  --opt "-n --dry-run: Print the plan: each image committed, the data copied; change nothing" \
  --opt "-y --yes: Do not ask before replacing a snapshot of that name" --arg "container" --arg "[snapshot]" --changes --host
cli_cmd "snapshot remove" "Delete a snapshot

Delete a snapshot: its images and its data. Not the active one (pcm
reset the service first). -n prints what goes and changes nothing; without
-y the same plan comes before the question" \
  --opt "-n --dry-run: Print the images, data and record that go; change nothing" \
  --opt "-y --yes: Do not ask before deleting" --arg "container" --arg "snapshot" --changes --host
cli_cmd "container reset" "Recreate the service from a snapshot or its resource

Recreate the service from a snapshot, or from its resource
with fresh data; replaces its data. -n prints the plan (its stop, the data
replaced, up's plan) and changes nothing; without -y the same plan comes
before the question" \
  --opt "-n --dry-run: Print the plan: its stop, the data replaced, up's plan; change nothing" \
  --opt "-y --yes: Do not ask before replacing its data" --arg "container" --arg "[snapshot]" --changes --host
cli_cmd "container upgrade" "Upgrade a container's image, carrying its data over

Upgrade a container to a newer image tag: the newest its dependents'
container.yml requires: allows (--to: that one). Pulls it, stops the
service, backs up its volume (\$ANFS_PCM_DATA_HOME/upgrades/<name>/), pins the
tag in its local.env, runs its upgrade hook (the data migration; a new
major needs one), starts it and waits healthy; on a failure, restores the
backup and the old pin. Refused while a dependent runs. One container.
-n changes nothing: a row per image tag of each named (none: every one),
from its registry: STATUS current, minor, major, blocked or unknown;
SUPPORT its release line's at endoflife.date (supported, ended, unknown),
kept in \$ANFS_PCM_STATE_HOME/outdated.json for pcm validate; with one
container, its upgrade_check's steps too" \
  --opt "-n --dry-run: Print the plan: each image tag's row (and one container's steps); change nothing" \
  --opt "-y --yes: Do not ask before stopping and upgrading it" \
  --opt "--to TAG: This tag, not the newest allowed" \
  --opt "--from DIR: The old data is DIR, moved aside (the volume does not hold it); with --from-tag" \
  --opt "--from-tag TAG: The version that left --from's data (17-alpine)" \
  --arg "[container...]" \
  --table "SERVICE:service STATUS:status SUPPORT:support PINNED:pinned TARGET:target NEXT:next SOURCE:source :source_behind? :variable :image :latest :dependents[] :blocked_by[] :product :cycle :eol" \
  --example "pcm upgrade -n" --example "pcm upgrade -n postgres" \
  --example "pcm upgrade postgres --from ~/pgdata-17.old --from-tag 17-alpine" --changes --host
# container validate's help (the validate group's, cli_standard; the rules are validate.sh's)
CLI_VALIDATE_HELP[container]="Containers against pcm's rules: the definition alone; up runs it first

Each container named (a name, <org>/<name>, or a checkout's by its
directory: /, ., ~), or every one pcm resolves (in a project, the
project): compose.yml (plain Compose, its volumes), container.yml (its
keys: privileges, mounts, overrides, depends_on, ingress), .env.schema's shape, the host ports
and hosts it shares with others (from the schema's plain defaults).
Static: no varlock, .env or podman (pcm installation validate has those).
up, install, build and run run it first and refuse on a fail."
CLI_VALIDATE_ARG[container]="[container...]"
CLI_VALIDATE_EXAMPLES[container]="pcm validate  # every container pcm resolves
pcm validate anfs/n8n
pcm validate ./containers/postgres --json  # a checkout's container"
cli_cmd init "Write a starter compose.yml here: one service, where pcm's keys go commented

Write a starter compose.yml here (or -f FILE before the command): one
service, where pcm's keys go (a container.yml beside it) commented. Any
Compose file is a pcm project:
pcm help projects" \
  --opt "--name NAME: The compose service's name (default: the image's)" --arg "[image]" \
  --opt "-n --dry-run: Print the file it would write; change nothing" \
  --example "pcm init docker.io/library/postgres:17" --changes --host
cli_group machine "The podman machine containers run in (macOS)"
cli_cmd "machine resize" "Stop, resize and start the podman machine

Stop, resize and start the podman machine; no size is what
runs needs (container.yml memory:) plus headroom. Confirms when containers
run, after the plan; -n prints the plan and changes nothing" \
  --opt "-n --dry-run: Print the plan: the stop, the size, the start; change nothing" \
  --opt "-y --yes: Do not ask before stopping running containers" --arg "[size]" --changes --host
cli_cmd "machine show" "Whether containers can run here (exit 69 when not)

Exit 0 when containers can run on this machine; 69, saying why,
on a Mac without hardware virtualization (a VM), where podman's
machine can't start. Linux: always 0" --detail text
cli_cmd implode "Delete every container, network, volume and directory pcm created

Delete every container, network, volume and directory pcm
created, whichever resource it came from. -n prints what goes and changes
nothing" --opt "-n --dry-run: Print what goes; change nothing" \
  --opt "-y --yes: Do not ask before imploding" --changes --host
anfs_config_declare
# core's git group: git diff's rows are what each container needs here (git.sh)
CLI_GIT_DIFF_TABLE="CONTAINER:container STATUS:status NOTE:note :files#"
_ANFS_GIT_NONE="running container"
cli_standard
