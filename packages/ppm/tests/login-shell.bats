#!/usr/bin/env bats
# ppm_login_shell (lib/ppm/platform.sh): a shell package makes its shell the login shell only when
# PPM_LOGIN_SHELL (ppm.env; default zsh) names it. chsh, dscl, getent, sudo and id are stubs that
# log; the real chsh is never run, and /etc/shells is a temp file (PPM_ETC_SHELLS).
# Run: bats packages/ppm/tests/login-shell.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
load ../../anfs/tests/not  # not <command>: tests/not.bash

setup() {
  local lib="$BATS_TEST_DIRNAME/../home/.local/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../anfs/home/.local/lib/anfs"
  local bin="$BATS_TEST_TMPDIR/bin" s
  mkdir -p "$BATS_TEST_TMPDIR/home" "$bin" "$BATS_TEST_TMPDIR/shells"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export ANFS_LOG=off
  unset PPM_LOGIN_SHELL SUDO_ASKPASS
  export LOG="$BATS_TEST_TMPDIR/calls.log"
  # The shells: real executables, so the helper's -x check and readlink -f see them
  SH="$(cd -P "$BATS_TEST_TMPDIR/shells" && pwd -P)"
  for s in zsh bash; do printf '#!/bin/sh\n' > "$SH/$s"; chmod +x "$SH/$s"; done
  # The account's current shell, and whether chsh and sudo succeed
  export CURRENT="$SH/bash" CHSH_RC=0 SUDO_OK=0
  printf '#!/bin/sh\necho "chsh $*" >> "$LOG"\nexit $CHSH_RC\n' > "$bin/chsh"
  printf '#!/bin/sh\necho "dscl $*" >> "$LOG"\necho "UserShell: $CURRENT"\n' > "$bin/dscl"
  printf '#!/bin/sh\necho "getent $*" >> "$LOG"\necho "me:x:1:1::/home/me:$CURRENT"\n' > "$bin/getent"
  printf '#!/bin/sh\necho me\n' > "$bin/id"
  # sudo: logs, then fails unless SUDO_OK=1; succeeds by running the command without its flags
  cat > "$bin/sudo" <<'EOF'
#!/bin/sh
echo "sudo $*" >> "$LOG"
[ "$SUDO_OK" = 1 ] || exit 1
while [ $# -gt 0 ]; do case "$1" in -*) shift ;; *) break ;; esac; done
[ $# -gt 0 ] || exit 0
[ "$1" = chsh ] && exit 0
exec "$@"
EOF
  chmod +x "$bin"/*
  PATH="$bin:$PATH"
  source "$anfs/log.sh"
  source "$BATS_TEST_DIRNAME/../home/.local/lib/ppm/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  os() { echo macos; }
  _system_terminal() { return 1; }
  brew_prefix() { echo "$BATS_TEST_TMPDIR/brew"; }
  PPM_ETC_SHELLS="$BATS_TEST_TMPDIR/etc-shells"
  printf '%s\n' "$SH/zsh" "$SH/bash" > "$PPM_ETC_SHELLS"
}

teardown() { rm -f "${PPM_MSG_FILE:-}"; }

chsh_calls() { grep -c '^chsh' "$LOG" 2>/dev/null || true; }

@test "unset: zsh is the default, so zsh's call changes the shell and bash's does nothing" {
  ppm_login_shell bash "$SH/bash"
  [ ! -e "$LOG" ]
  ppm_login_shell zsh "$SH/zsh"
  grep -qx "chsh -s $SH/zsh" "$LOG"
  grep -q "Login shell set to $SH/zsh" "$PPM_MSG_FILE"
}

@test "zsh: only the zsh package changes the shell" {
  PPM_LOGIN_SHELL=zsh ppm_login_shell bash "$SH/bash"
  [ ! -e "$LOG" ]
  PPM_LOGIN_SHELL=zsh ppm_login_shell zsh "$SH/zsh"
  [ "$(chsh_calls)" = 1 ]
}

@test "bash: only the bash package changes the shell" {
  CURRENT="$SH/zsh"
  PPM_LOGIN_SHELL=bash ppm_login_shell zsh "$SH/zsh"
  [ ! -e "$LOG" ]
  PPM_LOGIN_SHELL=bash ppm_login_shell bash "$SH/bash"
  grep -qx "chsh -s $SH/bash" "$LOG"
}

@test "none: neither package touches anything" {
  PPM_LOGIN_SHELL=none ppm_login_shell zsh "$SH/zsh"
  PPM_LOGIN_SHELL=none ppm_login_shell bash "$SH/bash"
  [ ! -e "$LOG" ]
  [ ! -s "$PPM_MSG_FILE" ]
}

@test "already the login shell: the account is read, chsh never runs, nothing is said" {
  CURRENT="$SH/zsh"
  ppm_login_shell zsh "$SH/zsh"
  grep -q '^dscl' "$LOG"
  [ "$(chsh_calls)" = 0 ]
  [ ! -s "$PPM_MSG_FILE" ]
}

@test "already the login shell by another path to the same file: a no-op" {
  ln -s "$SH/zsh" "$BATS_TEST_TMPDIR/zsh-link"
  CURRENT="$BATS_TEST_TMPDIR/zsh-link"
  ppm_login_shell zsh "$SH/zsh"
  [ "$(chsh_calls)" = 0 ]
}

@test "Linux reads the account with getent" {
  os() { echo linux; }
  CURRENT="$SH/zsh"
  ppm_login_shell zsh "$SH/zsh"
  grep -q '^getent passwd me' "$LOG"
  not grep -q '^dscl' "$LOG"
}

@test "a path that does not exist: nothing happens" {
  ppm_login_shell zsh "$SH/nope"
  [ ! -e "$LOG" ]
}

@test "chsh fails without sudo: it says the command to run" {
  CHSH_RC=1
  ppm_login_shell zsh "$SH/zsh"
  grep -q "Login shell unchanged (chsh needs your password). Run: chsh -s $SH/zsh" "$PPM_MSG_FILE"
}

@test "chsh fails with a warm sudo cache: sudo chsh <user> sets it" {
  CHSH_RC=1 SUDO_OK=1
  ppm_login_shell zsh "$SH/zsh"
  grep -qx "sudo -n chsh -s $SH/zsh me" "$LOG"
  grep -q "Login shell set to $SH/zsh" "$PPM_MSG_FILE"
}

@test "not in /etc/shells: added with sudo, then chsh" {
  printf '/bin/sh\n' > "$PPM_ETC_SHELLS"
  SUDO_OK=1
  ppm_login_shell zsh "$SH/zsh"
  grep -qx "$SH/zsh" "$PPM_ETC_SHELLS"
  grep -qx "chsh -s $SH/zsh" "$LOG"
}

@test "not in /etc/shells and no sudo: says both commands, chsh never runs" {
  printf '/bin/sh\n' > "$PPM_ETC_SHELLS"
  SUDO_ASKPASS=/bin/false run ppm_login_shell zsh "$SH/zsh"
  [ "$(chsh_calls)" = 0 ]
  grep -q "zsh is not your login shell yet" "$PPM_MSG_FILE"
  not grep -qx "$SH/zsh" "$PPM_ETC_SHELLS"
}
