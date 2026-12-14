#!/usr/bin/env bash
# pcm library: the commands, declared (lib/anfs/cli.sh). Usage lines, help, the check of what was
# typed and tab completion all come from here. Sourced by ~/.local/bin/pcm, and by the tests.

cli_cmd list "Every definition and its state: CONTAINER STATUS VERSION FROM

Every definition and its state: CONTAINER STATUS VERSION FROM. STATUS
is running, stopped (its containers exist), shadowed (a higher-priority
source defines the name), or none (never started). FROM is source/<alias>
or local. What runs is pcm ps" --alias ls \
  --table "CONTAINER:container STATUS:status VERSION:version FROM:from :description :upstream :license :url :memory :toolkit"
cli_cmd show "A service: its definition, images, data, containers and ports

Definition (container.yml), images, env names, dependencies, data,
containers, ports and mounts (declared ones when nothing is created)" --arg "service"
cli_cmd path "Print the definition directory" --arg "service"
cli_cmd cd "Change to a service definition (requires the pcm shell function)" --arg "[service]"
cli_cmd install "Validate and start services

Validate and start services; source/ is every service that
source defines (\`anfs install\` uses this)" \
  --opt "-y --yes: Do not ask before installing a whole source/" --arg "service-spec..."
cli_cmd up "Start services

Start services, detached unless -d/--detach is given; other
options go on to podman compose" --passthrough --arg "service..."
cli_cmd down "Stop services

Stop services; refuses if running services depend on them;
other options go on to podman compose" --alias stop --passthrough \
  --opt "-f --force: Stop the dependents first" --arg "service..."
cli_cmd remove "Down, then delete everything pcm created for it

Down, then delete everything pcm created for it: containers,
networks, built images, its data under \${PCM_VOLUMES_HOME}/<name>/;
runs dependencies' deprovision hooks. The definition is kept." --alias rm \
  --opt "-y --yes: Do not ask before deleting" --opt "-f --force: Stop running dependents" --arg "service..."
cli_cmd provision "Run a service's provision hook for a host-run consumer

Run the service's provision hook for a consumer that is not a pcm
definition (a host-run app), as up runs it for a dependent: starts the service
if it is not running, waits for it to be healthy; settings are key=value args.
Prints the hook's KEY=VALUE lines (secrets: never logged); --json, an object" \
  --opt "--as NAME: PCM_DEPENDENT, who it is for (default: external)" --arg "service" --arg "[setting...]"
cli_cmd deprovision "Run a service's deprovision hook for that consumer

Run the service's deprovision hook for that consumer, with the
same settings; a service that is not running is not started (what it
provisioned is left in place, exit 1)" \
  --opt "--as NAME: PCM_DEPENDENT, who it was for (default: external)" --arg "service" --arg "[setting...]"
cli_cmd ps "Running containers: NAME STATUS SERVICE IMAGE PORTS FROM

Running containers, a row each: NAME (the service's) STATUS (podman's)
SERVICE (the compose service; a one-off's own name, which logs -s takes)
IMAGE PORTS FROM (as pcm list's). Every definition, running or not, is
pcm list; podman's own view is podman ps --filter label=io.pcm.id" \
  --table "NAME:name STATUS:status SERVICE:service IMAGE:image PORTS:ports[] FROM:from :container :oneoff"
cli_cmd exec "Run a command in a running service's container: <service> -- <cmd>..." --passthrough \
  --opt "-u --user USER: As that user" --opt "-s --service NAME: In that compose service" \
  --arg "service" --arg "cmd..."
cli_cmd logs "A service's logs

A service's logs (podman compose logs): every compose service's
containers, or -s NAME's; one-offs only when -s names one (pcm ps). Other
options, or any after --, go on to compose logs" --passthrough \
  --opt "-f --follow: Keep following" --opt "--tail N: The last N lines of each" \
  --opt "--since TIME: From then on (a timestamp, or 10m)" \
  --opt "-s --service NAME: Of that compose service, or that one-off" --arg "service"
cli_cmd run "A one-off container of a service

A one-off container of a service (compose run): its image, env,
network, mounts and labels; removed on exit. No command runs what the service
runs. Starts what it requires (x-pcm.depends_on, compose depends_on) as up
does. For a stock image, plain podman run --rm <image> is the tool" --passthrough \
  --opt "--keep: Keep the container when it exits" --opt "-u --user USER: As that user" \
  --opt "-s --service NAME: Of that compose service (needed when there are several)" \
  --arg "service" --arg "[cmd...]"
cli_cmd shell "A login shell in a running service's container

A login shell in a running service's container, the user's own;
with -- <cmd>... it is exec" --passthrough \
  --opt "-u --user USER: As that user" --opt "-s --service NAME: In that compose service" \
  --arg "service" --arg "[cmd...]"
cli_group snapshot "Saved copies of a service: its containers' images and its data"
cli_cmd "snapshot list" "A service's snapshots: NAME STATUS (active)

A service's snapshots: NAME STATUS. active is the one it runs from,
until a plain pcm reset <service>" --alias ls --arg "service" \
  --table "NAME:name STATUS:status"
cli_cmd "snapshot create" "Save the service as it is

Save the service as it is: containers committed to images, its data
copied; with no name, named for the time" \
  --opt "-y --yes: Do not ask before replacing a snapshot of that name" --arg "service" --arg "[snapshot]"
cli_cmd "snapshot remove" "Delete a snapshot

Delete a snapshot: its images and its data. Not the active one (pcm
reset the service first)" --alias rm --opt "-y --yes: Do not ask before deleting" --arg "service" --arg "snapshot"
cli_cmd reset "Recreate the service from a snapshot or its definition

Recreate the service from a snapshot, or from its definition
with fresh data; replaces its data" --opt "-y --yes: Do not ask before replacing its data" --arg "service" --arg "[snapshot]"
cli_cmd validate "Check definitions (all if none given); up runs it first

Check definitions against pcm conventions (all if none given);
\`up\` runs it before starting anything" --arg "[service...]"
cli_group machine "The podman machine containers run in (macOS)"
cli_cmd "machine resize" "Stop, resize and start the podman machine

Stop, resize and start the podman machine; no size is what
runs needs (container.yml memory:) plus headroom. Confirms when containers run" \
  --opt "-y --yes: Do not ask before stopping running containers" --arg "[size]"
cli_cmd "machine supported" "Whether containers can run here (exit 69 when not)

Exit 0 when containers can run on this machine; 69, saying why,
on a Mac without hardware virtualization (a VM), where podman's
machine can't start. Linux: always 0"
cli_cmd implode "Delete every container, network, volume and directory pcm created

Delete every container, network, volume and directory pcm
created, whichever definition it came from" --opt "-y --yes: Do not ask before imploding"
anfs_config_declare
cli_standard
