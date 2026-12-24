# frozen_string_literal: true

# pcm's pages in a ui on the toolkit (anfs's ui, the fleet's: anfs-k61py): its kind, Containers
# (pcm list), shown only when anfs/pcm is installed (pcm mounts an installed package's ui plugin;
# package.yml meta: ui.plugin, fleet.plugin). The app lists it as its own kinds: its page, a row's
# Up and Down (pcm up, pcm down through the toolkit API's write methods), its rail entry and count.
Anfs::Plugin.define("pcm", label: "Containers") do
  kind key: "containers", label: "Containers", tool: "pcm", args: %w[container list], id: "container",
       subjects: { "up" => :container, "down" => :container },
       unset: "not created",
       columns: { "Container" => "container", "Version" => "version", "Description" => "description" },
       action: Anfs::Kind.toggle("container"),
       statuses: {
         good: { "running" => "Running: Down stops it." },
         warn: {
           "shadowed" => "A source higher in your lists defines the same name: that one is the service, " \
                         "this resource is only listed.",
           "running, shadowed" => "Running from this resource, but a higher source now defines the name: " \
                                  "pcm remove it in a terminal when it is not wanted.",
           "stopped, shadowed" => "Stopped, from this resource, and a higher source now defines the name."
         },
         mute: {
           "stopped" => "Its container is there and not running: Up starts it.",
           "not created" => "No container (never started, or removed), or podman was not reachable: " \
                            "Up creates and starts it."
         }
       }
end
