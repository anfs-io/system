# frozen_string_literal: true

# Loopback unless HOST says otherwise (HOST=0.0.0.0 for every interface).
# Every open page holds one thread for its page updates.
bind "tcp://#{ENV.fetch("HOST", "localhost")}:#{ENV.fetch("PORT", 9292)}"
threads 4, 32

# A page's updates never finish on their own, so do not wait for them on shutdown.
force_shutdown_after 1
