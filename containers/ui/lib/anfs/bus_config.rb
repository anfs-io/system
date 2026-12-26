# frozen_string_literal: true

module Anfs
  class Bus
    # The reader's credentials are missing or unreadable (Config#password): anfs/nats, which makes
    # them and which the ui depends on (container.yml depends:), is broken or half-installed. Not
    # unreachable: no retry fixes it until the package is put right.
    class Broken < Error; end

    # What to do about Broken: the ui reads the password at each connect, and looks for it again
    # every 60 s (Bus), so a reinstall is all it takes
    REINSTALL = "anfs/nats is broken or half-installed: reinstall it (ppm install -r anfs/nats); " \
                "the ui looks for it again every minute"

    # Where the bus is and who the ui is on it. ANFS_BUS_URL, ANFS_BUS_USER, ANFS_BUS_PASSWORD_FILE;
    # unset (or empty, as compose passes an unset variable), anfs/nats's own on this host: its port
    # file and users/reader.
    Config = Data.define(:url, :user, :password_file) do
      def self.from_env(env = ENV)
        nats = nats_dir(env)
        set = ->(key) { env[key] unless env[key].to_s.empty? }
        new(url: set["ANFS_BUS_URL"] || "nats://127.0.0.1:#{port(nats)}",
            user: set["ANFS_BUS_USER"] || "reader",
            password_file: set["ANFS_BUS_PASSWORD_FILE"] || File.join(nats, "users/reader"))
      end

      # The reader's password, read at each connect. anfs/nats makes the file when it is installed
      # (the ui depends on it), so none, or one that cannot be read, is Broken.
      def password
        File.read(password_file).strip
      rescue Errno::ENOENT
        raise Broken, "no reader password at #{password_file}: #{REINSTALL}"
      rescue SystemCallError => e
        why = e.class.name.split("::").last
        raise Broken, "cannot read the reader password at #{password_file} (#{why}): #{REINSTALL}"
      end

      # anfs/nats's STATE: $ANFS_STATE_HOME/tools/nats ($XDG_STATE_HOME/anfs/tools/nats)
      def self.nats_dir(env)
        anfs = env["ANFS_STATE_HOME"].to_s
        if anfs.empty?
          state = env["XDG_STATE_HOME"].to_s
          anfs = File.join(state.empty? ? File.join(Dir.home, ".local/state") : state, "anfs")
        end
        File.join(anfs, "tools", "nats")
      end

      def self.port(nats)
        File.read(File.join(nats, "port")).strip
      rescue SystemCallError
        "47222"
      end
    end
  end
end
