# frozen_string_literal: true

require "fileutils"
require "securerandom"

module Anfs
  module UIKit
    # The secret an app's sessions are signed and encrypted with (Roda's sessions; the CSRF token
    # each session holds is only as good as it), kept in one file of the app's state (anfs-iwhln):
    # made once, read at every start, so a restart keeps every open page's session and its token.
    # A secret of the process alone broke every open page's next write with a 403 on each restart.
    #
    # The file is the app's own: a regular file, this user's, 0600, exactly BYTES random bytes.
    # Made atomically (written to a file of its own beside it, then linked into place, which fails
    # when another start made one first: that one is read). A file that is not this user's regular
    # file (a link, a directory, another user's) is refused; one that others could read, or of the
    # wrong size, is replaced with a new one (every open page then reloads once). Its bytes are
    # never printed: an error names the path alone.
    module SessionSecret
      BYTES = 64
      NAME = "session.secret"

      # A secret file that cannot be used, and why
      class Error < StandardError; end

      module_function

      # The secret file of the app called name (Anfs::UIKit.name) in the state home the paths
      # register gives a tool: $ANFS_STATE_HOME/tools/<name>, else XDG's state home's anfs
      def default_file(name, env = ENV)
        state = env["ANFS_STATE_HOME"].to_s
        if state.empty?
          xdg = env["XDG_STATE_HOME"].to_s
          state = File.join(xdg.empty? ? File.join(Dir.home, ".local", "state") : xdg, "anfs")
        end
        File.join(state, "tools", name, NAME)
      end

      # The secret in path, made there first when there is none
      def load(path)
        read(path) || create(path)
      end

      # The secret path holds (a new one when the one there may not be used), nil when there is
      # none; raises Error for a file that is not this user's own
      def read(path)
        File.open(path, File::RDONLY | File::NOFOLLOW) do |file|
          next replaced(path, "others could read it") unless own?(path, file.stat)

          bytes = file.read(BYTES + 1)
          bytes&.bytesize == BYTES ? bytes : replaced(path, "not #{BYTES} bytes")
        end
      rescue Errno::ENOENT
        nil
      rescue Errno::ELOOP
        raise Error, "#{path}: a symbolic link, not the app's own file"
      end

      # Whether the file open at path is this user's alone: raises Error for one that is not this
      # user's regular file; false for one others may read
      def own?(path, stat)
        raise Error, "#{path}: not a regular file" unless stat.file?
        raise Error, "#{path}: not this user's (uid #{stat.uid})" unless stat.uid == Process.euid

        stat.mode.nobits?(0o077)
      end

      # A new secret in path, unless another start made one first (then that one)
      def create(path)
        tmp, bytes = write_new(path)
        begin
          File.link(tmp, path)
        rescue Errno::EEXIST
          return read(path) || raise(Error, "#{path}: made by another start, and unusable")
        ensure
          File.unlink(tmp)
        end
        bytes
      end

      # The file at path cannot be used: a new secret takes its place (renamed over it, atomically),
      # and is the one returned
      def replaced(path, why)
        warn "anfs-ui-kit: #{path}: #{why}; a new session secret replaces it (open pages reload once)"
        tmp, bytes = write_new(path)
        File.rename(tmp, path)
        bytes
      end

      # BYTES new random bytes in a file of their own beside path (0600, made exclusively, on disk):
      # [its path, the bytes]
      def write_new(path)
        FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
        tmp = File.join(File.dirname(path), ".#{File.basename(path)}.#{Process.pid}.#{SecureRandom.hex(6)}")
        bytes = SecureRandom.random_bytes(BYTES)
        File.open(tmp, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |file|
          file.chmod(0o600)
          file.write(bytes)
          file.fsync
        end
        [tmp, bytes]
      end
    end
  end
end
