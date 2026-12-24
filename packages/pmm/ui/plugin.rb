# frozen_string_literal: true

# pmm's pages in a ui on the toolkit (anfs's ui, the fleet's: anfs-k61py): its kinds, Images (pmm
# image list) and Machines (pmm list), shown only when anfs/pmm is installed (pcm mounts an
# installed package's ui plugin; package.yml meta: ui.plugin, fleet.plugin). The app lists them as
# its own kinds: their pages, a row's Build, Up and Down (through the toolkit API's write methods),
# their rail entries and counts.
Anfs::Plugin.define("pmm", label: "Machines") do # rubocop:disable Metrics/BlockLength -- two kinds' declarations
  kind key: "images", label: "Images", tool: "pmm", args: %w[image list], id: "image",
       subjects: { "build" => :image },
       columns: { "Image" => "image", "Arch" => "arch", "Backend" => "backend", "Built" => "built" },
       # A plain name's resource is gone: nothing to build it from.
       action: lambda { |row|
         ["build", row.image] if %w[unbuilt stale].include?(row.status) && row.image.include?("/")
       },
       statuses: {
         good: { "built" => "Built from this resource, and nothing it is built from has changed since." },
         warn: {
           "stale" => "Built, but what it was built from changed since: its image.yml, answer file, steps " \
                      "or files/, its ISO, the image it builds on (rebuilt), or which source defines it. " \
                      "Build makes it again. A plain name has no resource left: pmm image prune.",
           "shadowed" => "A source higher in your lists defines the same name: that one is built, not this."
         },
         mute: { "unbuilt" => "Not built, or its disk is gone: Build builds it." }
       }

  kind key: "machines", label: "Machines", tool: "pmm", args: %w[machine list], id: "machine",
       subjects: { "up" => :machine, "down" => :machine },
       columns: { "Machine" => "machine", "Image" => "image", "Address" => "address" },
       action: Anfs::Kind.toggle("machine"),
       statuses: {
         good: { "running" => "Running: Down stops it." },
         warn: {
           "shadowed" => "A source higher in your lists defines the same name: that one is the machine.",
           "orphan" => "A project's machine whose pmm.yml is gone, moved or no longer has it: pmm remove it " \
                       "in a terminal when it is not wanted.",
           "running, orphan" => "Running, and its project's pmm.yml is gone, moved or no longer has it: " \
                                "Down stops it.",
           "renamed" => "A project's machine made under its pre-0.5 name: Up adopts it under the new one.",
           "running, renamed" => "Running, made under its pre-0.5 name: its next Up adopts it under the new one."
         },
         mute: {
           "stopped" => "Made, not running: Up starts it.",
           "defined" => "Defined, never made: Up makes and starts it."
         }
       }
end
