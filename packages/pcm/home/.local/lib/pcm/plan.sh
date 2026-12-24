#!/usr/bin/env bash
# pcm library: -n, --dry-run (core AGENTS.md, "Every change to the machine is shown and
# reversible"): the plan, nothing changed. A command that plans walks its own code with PCM_PLAN
# true: each step that would change the machine (podman's machine, a container, a network, a
# directory, a hook, ppm) prints its line instead (pcm_plan), and every question asked of podman,
# ppm and varlock is a read. Without -y the plan comes before the question, on stderr.
# Sourced by ~/.local/bin/pcm; defines functions only.

# True while a command plans: set by the command (-n), read by the steps (compose.sh, deps.sh,
# runtime.sh, manifest.sh, edges.sh, packages.sh, box.sh)
PCM_PLAN=false
# True once a plan's head is printed: a command run by another (install's up, reset's up, bind's
# up) adds its lines to the plan that is open
PCM_PLAN_OPEN=false
# What a plan said once already: "network:<name>", "mkdir:<path>", "up:<service>" (started by
# the plan: what is planned later finds it running), "down:<service>" (stopped by it: reset's)
PCM_PLAN_SAID=()

# A line of the plan: what would change, and why. Usage: pcm_plan <verb> <what>...
pcm_plan() {
  local verb="$1"
  shift
  printf '  %-9s %s\n' "$verb" "$*"
}

# 0 the first time a plan meets <key> (it is recorded), 1 after. Usage: pcm_plan_once <key>
pcm_plan_once() {
  [[ " ${PCM_PLAN_SAID[*]-} " != *" $1 "* ]] || return 1
  PCM_PLAN_SAID+=("$1")
}

# Whether the plan started service $1 already (it runs, for what is planned after)
pcm_plan_up() { [[ " ${PCM_PLAN_SAID[*]-} " == *" up:$1 "* ]]; }

# Whether this command plans (its -n, or a plan already open). Usage: pcm_planning
pcm_planning() { $PCM_PLAN || ${CLI_OPT[dry-run]:-false}; }

# The head of a plan for `pcm <line>`, unless one is open (then 1: the caller prints no foot).
# -n's: "Plan for pcm <line>; nothing is changed (-n):"; before a question: "pcm <line> will:"
# Usage: pcm_plan_head <line>...
pcm_plan_head() {
  ! $PCM_PLAN_OPEN || return 1
  PCM_PLAN_OPEN=true
  if ${CLI_OPT[dry-run]:-false}; then echo "Plan for pcm $*; nothing is changed (-n):"
  else echo "pcm $* will:"; fi
}

# The foot of an -n plan
pcm_plan_end() {
  PCM_PLAN_OPEN=false
  echo "Nothing is changed (-n)"
}

# Whether the plan comes first: -n's, or a question that -y does not answer
pcm_plan_first() { ${CLI_OPT[dry-run]:-false} || ! ${CLI_OPT[yes]:-false}; }

# The plan of `pcm <line>`: the head, what <function> <args> would do (run with PCM_PLAN true:
# it says each change, makes none), and under -n the foot. -n's goes to stdout; the plan before a
# question, to stderr (stdout stays the command's answer). Returns what <function> returns.
# Usage: _pcm_plan_show <line> <function> [args]...
_pcm_plan_show() {
  local line="$1" rc=0 head=false
  shift
  if ${CLI_OPT[dry-run]:-false}; then
    ! pcm_plan_head "$line" || head=true
    PCM_PLAN=true "$@" || rc=$?
    ! $head || pcm_plan_end
  else
    {
      ! pcm_plan_head "$line" || head=true
      PCM_PLAN=true "$@" || rc=$?
      ! $head || PCM_PLAN_OPEN=false
    } >&2
  fi
  PCM_PLAN_SAID=()
  return "$rc"
}
