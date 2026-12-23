# not <command> [args...]: succeeds when the command fails, fails when it succeeds. A bare
# `! command` in a bats test fails it only as the test's last line (bash's errexit ignores a
# negated command); a call to not is not negated, so errexit fails the test wherever it is. One
# simple command: a pipeline's last part goes through a process substitution
# (not grep -q x < <(a | b)). runner.bats flags a bare `!` at the start of a line.
not() { ! "$@"; }
