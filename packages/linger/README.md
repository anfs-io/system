# anfs/linger

systemd's linger for you, on Linux: your user services (the bus, anfsd, herdr-core's cores) keep
running when you are not logged in. On macOS it does nothing: launchd's user agents need no linger.

The first case of core's rule, every change to the machine is shown and reversible (kernel
AGENTS.md, anfs-fdl9a). anfs/nats, anfs/anfsd and anfs/herdr depend on it, so it is in their
install plans and in `ppm list`.

- **Install** turns linger on when it is off: `loginctl enable-linger` (polkit lets an active
  session's user), then `sudo -n`, else it prints the one line to run (`sudo loginctl
  enable-linger <you>`). It never prompts and never fails. `ppm install -n` shows it.
- **Remove** (`ppm remove anfs/linger`, `ppm implode`, `anfs implode`) turns linger off only when
  anfs turned it on; if it was on before anfs, it stays on. The same tries, else the line
  `sudo loginctl disable-linger <you>`.
- **`ANFS_LINGER=false`** (`~/.config/anfs/anfs.local.env`) leaves linger alone both ways.
- What was done is `~/.local/state/anfs/linger`: `enabled` (anfs turned it on), `refused`,
  `optout`; no file when it was on already. `anfs bus status` has a row for it.

The work is `lib/anfs/service.sh`'s `anfs_service_linger` and `anfs_service_linger_off`.
