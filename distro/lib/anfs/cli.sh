#!/usr/bin/env bash
# anfs: the command line every tool shares
#
# A tool declares each command once, and everything a person meets comes from that declaration:
# the usage line, help, the check of what was typed, and tab completion. Nothing is written twice,
# so nothing can disagree.
#
#   CLI_TOOL=pcm  CLI_VERSION=0.3.0
#   cli_cmd remove "Down, then delete everything pcm created for it" \
#     --opt "-y --yes: Do not ask" \
#     --opt "-f --force: Also remove what depends on it" \
#     --arg "service..."
#   cli_group repo "The repos skills come from"
#   cli_cmd "repo remove" "Remove a repo's config" --arg "dir"
#   cli_standard                                    completion and help, the same in every tool
#   cli_dispatch "$@"
#
# DECLARING
#   cli_cmd <name> "<summary>" [--alias <name>]... [--opt "<spec>"]... [--arg "<spec>"]... [--passthrough] [--asks]
#           [--grant read [--grant-write-if <option>] | --grant terminal] [--stable] [--writes-source]
#           [--changes] [--host | --bus] [--space ["<KIND>: <help>"]] [--organization ["<KIND>: <help>"]]
#           [--result text|messages|records]
#           [--table "<HEADER:key>..."] [--detail "<key[shape][:Label]>..." [--detail-json array|records]]
#   cli_group <name> "<summary>"       a command that only holds sub-commands
#     [--default <sub>]                options with no sub-command go to <name> <sub>
#                                      (`<tool> git history -n 5` is `<tool> git history list -n 5`)
#     [--default-args]                 and a word that is no sub-command, or none at all, too
#                                      (`ppm validate pcm` is `ppm validate pcm`)
#   cli_section "<title>" [--steps]    the commands declared after it, beside the next one (the
#                                      top level's, or one group's), are listed under <title> in
#                                      help, after the others (anfs: Tools; a tool's device group: Add).
#                                      --steps numbers them, in the order they are declared: the
#                                      order they are used in
#
#   <name> may be two words; its function is cmd_<name> with the space (and any dash) as _.
#   --opt "-y --yes: Do not ask"       a flag: short form, long form, what help says. Either
#                                      form may be left out.
#   --opt "--to SPEC: The wsm space"   a word after the names: the option takes a value, and the
#                                      word is its kind.
#   --opt "--link REF...: A path"      ... after the kind: the option may be given more than once,
#                                      each value kept (CLI_OPT, one per line). Without it the
#                                      option takes one value: given twice it is a usage error
#                                      (64), as the toolkit API's params refuse an array for it
#   --arg "service..."  "[snapshot]"   positional arguments: [..] is optional, ... is one or more.
#                                      The word is its kind and its param's name in the toolkit
#                                      API: [a-z][a-z0-9_-]*, else refused at load (64)
#   --passthrough                      options the command does not declare are left for it, in
#                                      place among its arguments (pcm ps: flags go on to podman).
#   --writes-source                    the command writes into a source (a resource, a record): it
#                                      takes --commit and --no-commit, records each path it writes
#                                      with anfs_wrote, and cli_dispatch commits them once it
#                                      returns 0 when asked (commit.sh; `anfs tool validate`'s commit)
#   --changes                          the command changes the machine (installs, removes, links,
#                                      starts, stops, sets, deletes: anything outside a source's
#                                      records): it takes -n --dry-run, the plan, and changes
#                                      nothing then (core AGENTS.md, "Every change to the machine
#                                      is shown and reversible"; `anfs tool validate`'s dry-run row)
#   --host                             the command changes the host itself, not the XDG and ANFS
#                                      homes a job's sandbox moves (HOME's links and files outside
#                                      them, launchd, systemd, podman, tart, the keychain, the
#                                      tailnet, an outside service): cli_dispatch refuses it in a
#                                      job's sandbox before it runs (paths.sh's anfs_host_ok, 1;
#                                      its -n goes on; anfs-dvzsb). A label, never an option typed
#   --bus                              an act the host's anfsd must see (an event it acts on, a key
#                                      on the bus): refused the same way in a sandbox, whose event
#                                      log and bus are the job's (paths.sh's anfs_bus_ok). A command
#                                      whose arguments alone say so calls cli_guard bus itself
#   --space ["<KIND>: <help>"]         the command acts in a space, the active space (scope.sh's
#                                      anfs_active_space: the command line, ANFS_SPACE, the
#                                      directory): it takes the shared --space SPACE, a space path
#                                      or a space id (a bare name from the directory), and its value
#                                      reaches the resolver (_ANFS_SPACE_OPT) as the command line's.
#                                      A command whose list has a space key takes it as its filter
#                                      flag instead. "<KIND>: <help>" replaces the option's words
#   --organization ["<KIND>: <help>"]  the command acts in an organisation (anfs_active_org): the
#                                      shared --organization ORG, else the active space's first
#                                      segment (_ANFS_ORG_OPT). `anfs tool validate`'s space row:
#                                      a command that resolves a space declares one of the two
#   --asks                             under -i the command asks for what it needs itself
#                                      (anfs setup: declared questions, anfs_prompt); cli.sh
#                                      only checks the terminal (77) and -y (64)
#   THE VERB: the command's last word, a verb of lib/anfs/verbs, gives its grant (a list is a read,
#   a cd a terminal's, an install a write) and its short form (list: ls, remove: rm, create: new,
#   update: set, move: mv, copy: cp), in every scope where no command has that name
#   THE NOUN: CLI_NOUN=item, set before the declarations (its package's first kind's noun), is
#   implicit at the top level: `cli_cmd "item list"` is typed `wim list` (or `wim item list`),
#   runs cmd_list, and is the method wim.item.list
#   --grant read                       only on a command whose last word is no verb yet (its tool's
#                                      grammar job renames it), or a write verb that only reads:
#                                      kept, and failed by anfs tool validate's grammar row
#   --grant-write-if follow            a read that is a write when this option (its long name) is
#                                      given (logs -f: it never ends)
#   --grant terminal                   the command needs a person at a terminal (it signs in, asks
#                                      a browser, changes what the API itself is reached by): the
#                                      toolkit API never runs it, under any grant, and answers 77
#                                      (needs a terminal) with the command; its schema's grant is
#                                      terminal. It is the API's refusal: a tool that runs
#                                      another's such command itself is not stopped
#   --stable                           its method in the toolkit API is stable: before 1.0 it breaks
#                                      only with a release note, from 1.0 only in a major release.
#                                      Without it the method is experimental (the schema's
#                                      x-anfs-stability; core AGENTS.md, "The toolkit API")
#   --result text                      what its --json is, for a command that declares no --table
#                                      or --detail (the toolkit API's result schema, methods.sh):
#                                      text (a path, a log: text under --json too), messages (an
#                                      action's JSON Lines, units/cli/09: a check that says what it
#                                      did; every action's without this) or records (its own JSON,
#                                      as written: an object or an array of them)
#   --arg "device: What it names"      an argument's help, after ": ", for the sections help
#   --example "<command line>  # what it does"
#                                      an example for the sections help, as typed; the comment is
#                                      optional
#   --table "DEVICE:device STATUS:status TAGS:tags[] :serial"
#                                      the command prints a list (LISTS, below): its columns,
#                                      each a header and its JSON key, declared once
#   --detail "package:Name status categories[] by[]:Requested_by"
#                                      the command prints one thing (detail.sh): its keys, each
#                                      with its shape and its label; --detail text: exempt (a
#                                      document as written, a check). --detail-json array: --json
#                                      is always an array; records: the command's own JSON
#
#   A kind is what completion needs. A tool with a function complete_<kind> is asked for
#   candidates (one per line, optionally <TAB>description); `dir` and `file` complete paths; any
#   other kind completes nothing. For an argument that depends on the ones before it (a machine's
#   snapshots), the function finds those in CLI_COMPLETE_ARGS.
#
# RECEIVING
#   The function gets the positional arguments as "$@" and the options in CLI_OPT, keyed by the
#   long name without its dashes (the short one when there is no long):
#
#     cmd_remove() { ${CLI_OPT[yes]:-false} || anfs_confirm ...; for svc in "$@"; ... }
#
#   A flag that was given is `true`. A value option holds its value; a repeating one (REF...)
#   each it was given, one per line. Options may come anywhere after the command, up to a `--`.
#   Before the function runs the line has been checked: an unknown option, a missing value, a
#   one-value option given twice, too few or too many arguments are
#   refused in the same words by every tool, with exit 64. A command that runs another does it
#   with cli_run <command> <args...>, which gives the other its own options and restores these.
#
# EVERY TOOL ALSO TAKES
#   -d/--debug, --trace      before the command (log.sh)
#   --time                   before the command: each step's time and the command's, on stderr
#                            (log.sh; ANFS_TIME=1 in anfs.local.env keeps it on)
#   --json                   anywhere on the line up to a `--` (table.sh; an action's: log.sh).
#                            It asks nothing: a question without -y is 77 (_cli_json_asks)
#   -y/--yes                 after any command: anfs_confirm does not ask. A command that asks
#                            declares it too, to say in its help what it skips
#   -i/--interactive         after any command: ask for each positional argument, then each value
#                            option, not given (CLI_OPT[interactive]). Needs a terminal and no
#                            --json (else 77); with -y it is a usage error. cli_run does not
#                            pass it on by itself
#   --commit, --no-commit    after a command declared --writes-source (it writes into a source):
#                            commit what it recorded with anfs_wrote, in each repository, once it
#                            returns 0, or not; ANFS_COMMIT=auto makes --commit the default.
#                            No short form (commit.sh)
#   --version, -h/--help     and `<command> --help`, `help <command>`
#   __complete <words...>    what tab completion asks; see cmd_completion
#   __summaries              each command's name and summary, a NUL after each (registry.bats
#                            holds every tool's summaries to the rule below)
#   __tables                 each --table command's name and its declaration, a NUL after each
#   __commits                each --writes-source command's name, a NUL after each
#   __changes                each --changes command's name, a NUL after each
#   __hosts                  each --host or --bus command's name and its label, tab-separated,
#                            a NUL after each (anfs tool validate's host row)
#   __spaces                 each command's name, its function and what it declares of --space
#                            and --organization (space, organization, both space-separated, a
#                            list's space key: filter, its SPACE argument: argument),
#                            tab-separated, a NUL after each
#   __grammar                each command's name, full words, declared aliases and grant,
#                            --changes, --passthrough and CLI_NOUN, US-separated, a NUL after
#                            each (anfs tool validate's grammar row)
#   __details                each --detail command's name, its declaration and its --detail-json,
#                            tab-separated, a NUL after each
#   __schema                 the commands as the toolkit API's methods, one JSON object (methods.sh)
#   __argv <words...>        a method's params (JSON on stdin) as the command's argv (methods.sh)
#   __grant <argv...>        the grant a run of that argv needs, read, write or terminal
#                            (methods.sh)
#
# ERRORS
#   cli_usage_err [message]  the command used wrongly: the message, its usage line, exit 64
#   cli_field_err [--exit N] [--next <cmd>] <field> <code> <message>
#                            a value refused, naming its field and a code (invalid, required,
#                            taken, unknown, reserved, too_long): as cli_usage_err (64; --exit
#                            another), and under --json stderr's last line is
#                            {"error":"<message>","field":"<field>","code":"<code>"} alone
#   A record's version (anfs-sbfx0): a command that changes a record takes --if <version> (the
#   `version` its show and list rows give) and, when the record is no longer at it, changes
#   nothing and exits 75 (changed since it was read). Exits: 64 usage, 69 something missing,
#   73 it exists (a value taken), 75 stale, 77 needs a terminal.
#
# A cmd_ function nothing declared still runs: that is how a tool keeps plumbing (`psm path`,
# `pcm __compose`) out of its help; in a group, a sub-command named __<name> (`anfs
# organization __own`: cmd_organization___own). Only cmd_ functions run, so a tool's internals are never
# reachable from its command line by accident.
#
# A summary is a line that stands alone, under 72 characters: all a command list and completion
# show. More, for the command's own help (-h), goes after a blank line, as in a commit message.
# A tool may define cli_help_epilogue to print more after the command list.
#
# LISTS
#   A command whose output is one table declares it with --table, and calls anfs_table with no
#   arguments (table.sh): the declaration is the headers and the keys. Every such command takes
#   the same list flags, with no code of its own:
#
#     cli_cmd "device list" "The devices" \
#       --table "DEVICE:device STATUS:status NEXT:next TAGS:tags[] :serial"
#     cmd_device_list() { for d in ...; do anfs_row "$d" "$st" "$next" "$tags" "$sn"; done | anfs_table; }
#
#   HEADER:key          a column; a key ending in [] is a list (its items space-separated)
#   :key                a key with no header: in --json only (and in --columns, headed KEY), after
#                       the headed ones
#   [pattern...]        a command that declares no --arg of its own takes patterns: shell globs
#                       matched against the first column, any of them (node*, nas?, node[23]).
#                       In CLI_PATTERNS, for a command that can skip work with them; it gets no
#                       "$@". A command with its own arguments takes none: its first column's
#                       flag does that
#   --<key> <VALUE>     every key (without []) is a flag; --key=VALUE too. VALUE is a comma list
#                       of globs, any of them; there is no NOT (list the values wanted, or
#                       filter --json with jq). Flags AND, a flag given twice too. A field matches when its
#                       value or its cell (- for empty, ~ for HOME) does, a list key when any item
#                       does; case-insensitive. A glob with no / matches a <org>/<name> value's
#                       name too (a pattern or --image=deb* is anfs/debian-13). In CLI_FILTER
#                       (key -> value, one per line)
#   --sort=<KEYS>       k1,-k2: by these keys, -key descending; version-aware (node9 before
#                       node10), case-insensitive, stable. Without it, the command's own order.
#                       In CLI_SORT
#   --columns=<KEYS>    only these columns, in this order, in every form (aligned, piped,
#                       --json). In CLI_COLUMNS. Keys in either are case-insensitive
#   --limit <N>         at most N rows (N from 1; none: all of them). In CLI_LIMIT
#   --after <CURSOR>    the rows after a page's last (its next_cursor). In CLI_AFTER
#   --offset <N>        the rows after the first N (N from 0; a page by its number), not with
#                       --after. In CLI_OFFSET. The three are table.sh's PAGES (anfs-2osq0); a
#                       command's own --opt of any of their names is its own, and a key named
#                       limit, after or offset has no filter flag (the page's is)
#
#   A key may not be named sort, columns, json, help, yes, debug, trace or interactive (version
#   may: a resource's lists have one, and --version is the tool's only before a command), and a
#   command may not declare an --opt of a key's name (it uses the key's flag): both are
#   refused when declared (64). An unknown key's flag, or an unknown key in --sort or --columns,
#   is a usage error (64) that lists the keys. Both help styles show the list flags.
#
#   Completion: --sta offers --status=; --sort= and --columns= the keys (after a comma too);
#   --status= the column's values, a pattern the first column's. The values come from the rows
#   anfs_table received when it last ran with no pattern and no filter, kept (mode 600) in
#   ${XDG_CACHE_HOME:-~/.cache}/anfs/lists/<tool>/<command, spaces as _>.tsv (one row per line,
#   fields separated by 0x1f, as anfs_row writes them). When that is missing or older than 5
#   minutes, a command named list is run for them (_ANFS_TABLE=tsv, _ANFS_LIST_COMPLETING=1, at most
#   2 s; then the stale rows, or none). Another (onboard, a push) may change things, so it is never
#   run: it completes from its last run. anfs_list_completing is true in that run: a slow list may
#   skip slow work (a network call) then.
#
#   zsh: `<tool> completion zsh` marks the script of a tool with a --table command, and
#   anfs.zsh aliases each such tool to `noglob <tool>`, so `dvm ls node*` reaches the tool
#   unexpanded. bash has no noglob: quote a pattern there ('node*').
#
# HELP (units/cli/06-ux-review, H)
#   Help is in sections, as clap and mise print it: the summary, Usage with [FLAGS] and <ARGS>,
#   Commands or Arguments, Flags, Global flags, Examples. Coloured as log.sh's anfs_color_on says
#   (a terminal; NO_COLOR, CLICOLOR=0, --color), `code` in backticks shown as code, wrapped at the terminal's
#   width (80 when unknown, at most 100). Four levels, each shorter than the next:
#     <tool>                 the description, usage, the common commands (CLI_COMMON="list
#                            install ..."; else every name, packed), and where the rest is
#     <tool> -h              every command, one line each, in sections; the global flags in a line
#     <tool> --help, help    -h, plus the global flags in full, the topics, cli_help_epilogue
#     <tool> <cmd> -h        its summary, usage, arguments, flags; the global flags in a line
#     <tool> <cmd> --help    -h, plus the details, the examples, the global flags in full
#   A concept longer than --help is a topic: cli_topic <name> "<summary>" declares it, a function
#   topic_<name> (dashes as _) prints it; `<tool> help <name>` shows it, `help topics` lists them.
#   Help never reads the network or changes anything: a tool that does work before cli_dispatch
#   (a pull) skips it when cli_wants_help "$@".
#
# ERRORS (06-ux-review, E)
#   An unknown command is one line, the nearest command when there is one, and `next: <tool> -h`;
#   a usage error is what is wrong, `usage: ...`, and `next: <tool> <command> -h`.
#
# -v, --verbose, before or after any command (as -y): ANFS_VERBOSE, exported. Children's output
#   (log.sh's anfs_run) is shown, not only logged. A command that declares its own -v keeps it.
# -q, --quiet, the same way: ANFS_QUIET, exported; an action's own lines (log.sh's anfs_info,
#   anfs_item, anfs_summary, anfs_next) are not printed. It answers no question (-y does).
# -n, --dry-run, where a command declares it: CLI_OPT[dry-run], and _ANFS_DRY_RUN (true or false,
#   not exported) for what a library says only in a preview (scope.sh's anfs_scope_note).
# --color=auto|always|never, before the command or anywhere as --color=WHEN: sets the variables
#   log.sh's anfs_color_on reads (NO_COLOR, CLICOLOR_FORCE), so it beats the environment and a
#   tool this one runs follows.
#
# Like everything in lib/anfs/ but bash.sh: functions and variables only, no tool's code, written
# for the bash floor (5.2). The tool sources bash.sh before this.

CLI_TOOL="${CLI_TOOL:-}"
CLI_VERSION="${CLI_VERSION:-}"
# This library's directory: methods.sh is sourced from it on a tool's first __schema or __argv
_CLI_LIB="${BASH_SOURCE[0]%/*}"
# Every command, in the order declared: its name and its summary
CLI_NAMES=() CLI_SUMMARIES=()
# name -> cmd | group
declare -gA CLI_KIND=()
# "alias" or "parent alias" -> the command's full name; and name -> its aliases, space-separated
declare -gA CLI_ALIAS_TO=() CLI_ALIAS_LIST=()
# name -> its options and arguments, one per line (options: short, long, kind, help)
declare -gA CLI_OPTSPEC=() CLI_ARGSPEC=() CLI_PASS=()
# name -> read when the command only reads (cli_cmd --grant read: the toolkit API runs it under the
# read grant; anything else is a write); and the option (its long name) that makes a read a write
# (cli_cmd --grant-write-if follow: logs -f never ends); terminal when it needs a person at a terminal
# (cli_cmd --grant terminal: the toolkit API never runs it)
declare -gA CLI_GRANT=() CLI_WRITE_IF=()
# name -> what its --json is when it declares no --table or --detail (cli_cmd --result): text,
# messages or records; "<name><US><--long or -s>" -> 1 for a value option given more than once
# (its kind declared with ...)
declare -gA CLI_RESULT=() CLI_OPT_MANY=()
# name -> 1 when the command asks for what it needs under -i itself (cli_cmd --asks): cli.sh
# checks the terminal and -y, and asks nothing (anfs setup: its questions are declared)
declare -gA CLI_ASKS=()
# name -> 1 when its method in the toolkit API is stable (cli_cmd --stable); else it is experimental
declare -gA CLI_STABLE=()
# name -> 1 when the command writes into a source (cli_cmd --writes-source): it takes --commit and
# --no-commit, and what it recorded with anfs_wrote is committed at its end when asked (commit.sh)
declare -gA CLI_WRITES_SOURCE=()
# name -> 1 when the command changes the machine (cli_cmd --changes): it takes -n, the plan
declare -gA CLI_CHANGES=()
# name -> host or bus when the command changes the host or acts on what anfsd must see (cli_cmd
# --host, --bus): refused in a job's sandbox before it runs (cli_guard)
declare -gA CLI_HOST=()
# name -> what it declares of the shared options (cli_cmd --space, --organization): "space",
# "organization" or both, space-separated
declare -gA CLI_SPACE_DECL=()
# name -> its arguments' help ("spec<US>help" lines) and its examples (one per line)
declare -gA CLI_ARGHELP=() CLI_EXAMPLES=()
# Whether this help is the long one (--help, help <command>)
_CLI_HELP_LONG=false
# Which help: bare (the tool alone), short (-h), long (--help, help)
_CLI_HELP_LEVEL=short
# The common commands, for the bare help (06's H6): "list install remove show"
CLI_COMMON="${CLI_COMMON:-}"
# Topics: name -> summary, in the order declared
CLI_TOPICS=()
declare -gA CLI_TOPIC_SUMMARY=()
# What the running command was given
declare -gA CLI_OPT=()
CLI_POS=()
# Exit status for an unknown command or a misused one: 64, EX_USAGE
CLI_EX_USAGE="${CLI_EX_USAGE:-64}"
# "This needs a person at a terminal": a confirm with no terminal and no -y, sudo that cannot run
# unattended. `anfs rpc` reports it as needs: terminal.
CLI_EX_TERMINAL=77
# The command cli_dispatch is running, for cli_usage_err
CLI_COMMAND=""
CLI_LINE=()
# Name -> the help section it is listed under (cli_section); scope (a group, or . for the top
# level) -> its sections in order, each ended by _CLI_US; "<group><US><title>" -> 1 when numbered
declare -gA CLI_SECTION=() CLI_SECTIONS_IN=() CLI_SECTION_STEPS=() _CLI_CUR_SECTION=()
# group -> the sub-command its options go to when none is named (cli_group --default); and 1 when
# its arguments go there too, and the group alone
declare -gA CLI_GROUP_DEFAULT=() CLI_GROUP_DEFAULT_ARGS=()
_CLI_NEXT_SECTION="" _CLI_NEXT_STEPS=""
_CLI_US=$'\x1f'
# name -> its --table as declared, its headers (space-separated) and its keys (all, [] kept, # and
# ? dropped); its typed scalar keys as declared (ahead#, linked?); and 1 when it takes patterns
# (it declares no --arg)
declare -gA CLI_TABLE=() CLI_TABLE_HEADS=() CLI_TABLE_KEYS=() CLI_TABLE_TYPES=() CLI_TABLE_PATTERNS=()
# What the running list was given: its patterns, its filters (key -> value, one per line),
# --sort and --columns (keys as declared), --limit, --after and --offset (its page: table.sh's PAGES)
CLI_PATTERNS=() CLI_SORT="" CLI_COLUMNS="" CLI_LIMIT="" CLI_AFTER="" CLI_OFFSET=""
declare -gA CLI_FILTER=()
# A key may not be one of these: a list flag, or an option every tool takes. version may: the
# lists of resources have one, and --version is the tool's only before a command
CLI_LIST_RESERVED="sort columns json help yes debug trace interactive"

# The verbs (lib/anfs/verbs, read once at load): verb -> its kind (method, action), grant (read,
# write, terminal), whether it takes -n (yes), its inverse, past tense, short form, scope (standard
# or its tool) and meaning; and a short form -> its verb. A command's last word is its verb: it
# gives the command its grant and its short form (cli_cmd, _cli_verbs_short), never a declaration
declare -gA CLI_VERB_KIND=() CLI_VERB_GRANT=() CLI_VERB_DRY=() CLI_VERB_INVERSE=() CLI_VERB_PAST=()
declare -gA CLI_VERB_SHORT=() CLI_VERB_SCOPE=() CLI_VERB_MEANING=() CLI_SHORT_VERB=()
# name -> the grant its declaration gave (--grant read) where its verb gives another: anfs tool
# validate's grammar row fails it (the verb's is the one used)
declare -gA CLI_GRANT_DECLARED=()
# name -> the aliases its declaration gave (--alias), space-separated: anfs tool validate's grammar
# row fails them (the short forms are the verbs file's)
declare -gA CLI_ALIAS_DECLARED=()
# The tool's first kind's noun (anfs-gptfs Q3; set before its declarations, the noun of its
# package's first meta.kinds): implicit at its top level on the command line only. A command
# declared `cli_cmd "item list"` is typed `wim list` (and `wim item list`), its function cmd_list,
# its method in the toolkit API wim.item.list, the noun in full. CLI_FULL: name -> its words with
# the noun (a command or group declared with it)
CLI_NOUN="${CLI_NOUN:-}"
declare -gA CLI_FULL=()
# A declaration's name, the implicit noun taken off (into REPLY; CLI_FULL keeps the full words)
_cli_implicit() {
  REPLY="$1"
  [[ -n "$CLI_NOUN" && "$1" == "$CLI_NOUN "?* ]] || return 0
  REPLY="${1#"$CLI_NOUN "}"
  CLI_FULL[$REPLY]="$1"
}
# Whether cli_standard ran: a command declared after it (the validate family's) gets its short form
# at once
_CLI_STANDARD_DONE=false
_cli_verbs_load() {
  local f="${_ANFS_VERBS_FILE:-$_CLI_LIB/verbs}" v k g d i p s sc m
  [[ -r "$f" ]] || return 0
  while read -r v k g d i p s sc m; do
    [[ -n "$v" && "$v" != \#* ]] || continue
    CLI_VERB_KIND[$v]=$k CLI_VERB_GRANT[$v]=$g CLI_VERB_DRY[$v]=${d#-} CLI_VERB_INVERSE[$v]=${i#-}
    CLI_VERB_PAST[$v]=${p#-} CLI_VERB_SHORT[$v]=${s#-} CLI_VERB_SCOPE[$v]=$sc CLI_VERB_MEANING[$v]=$m
    [[ "$s" == - ]] || CLI_SHORT_VERB[$s]=$v
  done < "$f"
}
_cli_verbs_load

# A command's short form, from its verb's (list: ls), in its scope: unless a command or an alias
# there has that name already
_cli_verbs_short() {
  local name="$1" leaf="${1##* }" parent="" key s
  s="${CLI_VERB_SHORT[$leaf]:-}"
  [[ -n "$s" ]] || return 0
  [[ "$name" != *" "* ]] || parent="${name% *}"
  key="${parent:+$parent }$s"
  [[ -z "${CLI_KIND[$key]:-}" ]] || return 0
  if [[ -n "${CLI_ALIAS_TO[$key]:-}" ]]; then
    return 0
  fi
  CLI_ALIAS_TO[$key]="$name"
  CLI_ALIAS_LIST[$name]="$s${CLI_ALIAS_LIST[$name]:+ ${CLI_ALIAS_LIST[$name]}}"
}

# --- Declaring ----------------------------------------------------------------------------

cli_cmd() {
  local name summary="${2:-}" parent="" a tok left short long kind table="" detail="" djson="" grant=""
  local -a spaceopts=()
  _cli_implicit "$1"; name="$REPLY"
  shift
  [[ $# -eq 0 ]] || shift
  [[ "$name" != *" "* ]] || parent="${name% *}"
  CLI_KIND[$name]=cmd CLI_OPTSPEC[$name]="" CLI_ARGSPEC[$name]=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --alias)
        a="${2:?cli_cmd $name: --alias needs a name}"
        CLI_ALIAS_TO[${parent:+$parent }$a]="$name"
        CLI_ALIAS_DECLARED[$name]+="${CLI_ALIAS_DECLARED[$name]:+ }$a"
        [[ " ${CLI_ALIAS_LIST[$name]:-} " == *" $a "* ]] ||
          CLI_ALIAS_LIST[$name]="${CLI_ALIAS_LIST[$name]:+${CLI_ALIAS_LIST[$name]} }$a"
        shift 2
        ;;
      --opt)
        left="${2%%: *}" short="" long="" kind=""
        for tok in $left; do
          case "$tok" in --*) long="$tok" ;; -*) short="$tok" ;; *) kind="$tok" ;; esac
        done
        if [[ "$kind" == ?*... ]]; then
          kind="${kind%...}"
          CLI_OPT_MANY[$name$_CLI_US${long:-$short}]=1
        fi
        a=""
        [[ "$2" != *": "* ]] || a="${2#*: }"
        CLI_OPTSPEC[$name]+="$short$_CLI_US$long$_CLI_US$kind$_CLI_US$a"$'\n'
        shift 2
        ;;
      --arg)
        a="$2" tok=""
        [[ "$a" != *": "* ]] || { tok="${a#*: }"; a="${a%%: *}"; }
        # its name is its param's in the toolkit API: a word, [..] optional, ... one or more
        [[ "$a" =~ ^(\[[a-z][a-z0-9_-]*(\.\.\.)?\]|[a-z][a-z0-9_-]*(\.\.\.)?)$ ]] ||
          _cli_decl_err "$name" "--arg '$a' is no argument: a word ([a-z][a-z0-9_-]*), [..] when optional, ... for one or more"
        CLI_ARGSPEC[$name]+="$a"$'\n'
        CLI_ARGHELP[$name]+="$a$_CLI_US$tok"$'\n'
        shift 2
        ;;
      --example) CLI_EXAMPLES[$name]+="${2:?cli_cmd $name: --example needs a line}"$'\n'; shift 2 ;;
      --passthrough) CLI_PASS[$name]=1; shift ;;
      --grant)
        [[ "${2:-}" == read || "${2:-}" == terminal ]] ||
          { echo "$CLI_TOOL: cli_cmd $name: --grant is read or terminal, not '${2:-}'" >&2; return 1; }
        [[ -z "$grant" || "$grant" == "$2" ]] ||
          { echo "$CLI_TOOL: cli_cmd $name: --grant read and --grant terminal: a command is one or the other" >&2; return 1; }
        grant=$2 CLI_GRANT[$name]=$2
        shift 2
        ;;
      --result)
        case "${2:-}" in text|messages|records) CLI_RESULT[$name]="$2" ;;
          *) echo "$CLI_TOOL: cli_cmd $name: --result is text, messages or records, not '${2:-}'" >&2; return 1 ;;
        esac
        shift 2
        ;;
      --grant-write-if) CLI_WRITE_IF[$name]="${2:?cli_cmd $name: --grant-write-if needs an option}"; shift 2 ;;
      --asks) CLI_ASKS[$name]=1; shift ;;
      --stable) CLI_STABLE[$name]=1; shift ;;
      --writes-source) CLI_WRITES_SOURCE[$name]=1; shift ;;
      --changes) CLI_CHANGES[$name]=1; shift ;;
      --host|--bus)
        [[ -z "${CLI_HOST[$name]:-}" || "${CLI_HOST[$name]}" == "${1#--}" ]] ||
          { echo "$CLI_TOOL: cli_cmd $name: --host and --bus: a command is one or the other" >&2; return 1; }
        CLI_HOST[$name]="${1#--}"; shift ;;
      --space|--organization)
        a="${1#--}" tok=""
        if [[ "${2:-}" =~ ^[A-Za-z][A-Za-z0-9_-]*(\.\.\.)?:\  ]]; then tok="$2"; shift; fi
        shift
        CLI_SPACE_DECL[$name]+="${CLI_SPACE_DECL[$name]:+ }$a"
        if [[ -z "$tok" ]]; then
          case "$a" in
            space) tok="space: The space, a path or a space id (default: ANFS_SPACE, else the current directory's)" ;;
            *) tok="organization: The organisation (default: the active space's)" ;;
          esac
        fi
        spaceopts+=("--$a ${tok%%: *}: ${tok#*: }")
        ;;
      --table) table="${2:?cli_cmd $name: --table needs its columns}"; shift 2 ;;
      --detail) detail="${2:?cli_cmd $name: --detail needs its keys}"; shift 2 ;;
      --detail-json) djson="${2:-}"; shift 2 ;;
      *) echo "$CLI_TOOL: cli_cmd $name: unknown declaration '$1'" >&2; return 1 ;;
    esac
  done
  _cli_verb_grant "$name" "$grant"
  # the shared --space and --organization: an option each, but a list's space key is its filter flag
  for a in "${spaceopts[@]}"; do
    [[ "$a" == "--space "* && " ${table//:/ } " == *" space "* ]] && continue
    long="${a%% *}" tok="${a#* }"
    kind="${tok%%: *}"
    if [[ "$kind" == ?*... ]]; then kind="${kind%...}"; CLI_OPT_MANY[$name$_CLI_US$long]=1; fi
    CLI_OPTSPEC[$name]+="$_CLI_US$long$_CLI_US$kind$_CLI_US${tok#*: }"$'\n'
  done
  [[ -z "$table" ]] || _cli_table_declare "$name" "$table"
  [[ -z "$detail" ]] || anfs_detail_declare "$name" "$detail" "$djson"
  if [[ -n "${CLI_WRITES_SOURCE[$name]:-}" ]]; then
    CLI_OPTSPEC[$name]+="$_CLI_US--commit$_CLI_US${_CLI_US}Commit what it writes in its source (ANFS_COMMIT=auto: always)"$'\n'
    CLI_OPTSPEC[$name]+="$_CLI_US--no-commit$_CLI_US${_CLI_US}Leave what it writes uncommitted, though ANFS_COMMIT=auto"$'\n'
  fi
  CLI_NAMES+=("$name") CLI_SUMMARIES+=("$summary")
  _cli_section_bind "$name" "$parent"
  ! $_CLI_STANDARD_DONE || _cli_verbs_short "$name"
}

# The command's grant is its verb's (the verbs file: a read, a write, a terminal's). --grant
# terminal still says a write
# needs a person at a terminal (it signs in). A declaration's --grant read on a verb that writes
# stays a read, and so does a last word that is no verb (a command not yet in the grammar): anfs
# tool validate's grammar row fails both, for its tool's job (CLI_GRANT_DECLARED)
_cli_verb_grant() {
  local name="$1" declared="$2" verb="${1##* }" g
  g="${CLI_VERB_GRANT[$verb]:-}"
  [[ -n "$g" ]] || return 0
  [[ "$declared" != terminal ]] || return 0
  [[ -z "$declared" ]] || CLI_GRANT_DECLARED[$name]="$declared"
  [[ "$declared" != read ]] || return 0
  [[ "$g" == write ]] || CLI_GRANT[$name]="$g"
}

# A --table declaration, checked: HEADER:key or :key (JSON only, after the headed ones), no key
# twice, none reserved, none an --opt of the command's. A refusal is the tool's bug: 64 at load.
_cli_table_declare() {
  local name="$1" tok head key heads="" keys="" types="" short long kind help json_only=false
  local -A seen=()
  for tok in $2; do
    [[ "$tok" == *:* ]] || _cli_decl_err "$name" "--table: '$tok' is not HEADER:key (or :key)"
    head="${tok%%:*}" key="${tok#*:}"
    [[ "$key" =~ ^[a-z][a-z0-9_]*(\[\]|#|\?|\{\})?$ ]] ||
      _cli_decl_err "$name" "--table: '$key' is no key (a-z, 0-9, _; [] a list, # a number, ? a boolean, {} a JSON object)"
    # a typed scalar (# or ?) or object ({}) is its name everywhere but in --json (CLI_TABLE_TYPES, table.sh)
    case "$key" in *'#'|*'?') types+="${types:+ }$key" key="${key%?}" ;; *'{}') types+="${types:+ }$key" key="${key%\{\}}" ;; esac
    [[ " $CLI_LIST_RESERVED " != *" ${key%\[\]} "* ]] ||
      _cli_decl_err "$name" "--table: '${key%\[\]}' is reserved (${CLI_LIST_RESERVED// /, })"
    [[ -z "${seen[${key%\[\]}]:-}" ]] || _cli_decl_err "$name" "--table: '${key%\[\]}' twice"
    seen[${key%\[\]}]=1
    if [[ -z "$head" ]]; then
      json_only=true
    else
      ! $json_only || _cli_decl_err "$name" "--table: '$tok' after a key with no header (those go last)"
      heads+="${heads:+ }$head"
    fi
    keys+="${keys:+ }$key"
  done
  [[ -n "$heads" ]] || _cli_decl_err "$name" "--table: no column"
  while IFS="$_CLI_US" read -r short long kind help; do
    [[ -n "$long" ]] || continue
    [[ -z "${seen[${long#--}]:-}" && "$long" != --sort && "$long" != --columns ]] ||
      _cli_decl_err "$name" "$long is a list flag of its --table: drop the option, the standard one does it"
  done <<< "${CLI_OPTSPEC[$name]:-}"
  # shellcheck disable=SC2034 # table.sh's
  CLI_TABLE[$name]="$2" CLI_TABLE_HEADS[$name]="$heads" CLI_TABLE_KEYS[$name]="$keys"
  CLI_TABLE_TYPES[$name]="$types"
  if [[ -z "${CLI_ARGSPEC[$name]:-}" ]]; then
    CLI_TABLE_PATTERNS[$name]=1
    CLI_ARGSPEC[$name]="[pattern...]"$'\n'
  fi
}

# A declaration the library refuses: the tool's bug, said at load, 64
_cli_decl_err() {
  echo "${CLI_TOOL:-cli.sh}: cli_cmd $1: $2" >&2
  exit "$CLI_EX_USAGE"
}

cli_group() {
  _cli_implicit "$1"
  set -- "$REPLY" "${@:2}"
  CLI_KIND[$1]=group
  [[ "${3:-}" != --default ]] || CLI_GROUP_DEFAULT[$1]="${4:?cli_group $1: --default needs a sub-command}"
  [[ "${5:-}" != --default-args ]] || CLI_GROUP_DEFAULT_ARGS[$1]=1
  CLI_NAMES+=("$1") CLI_SUMMARIES+=("${2:-}")
  # its parent: "" or the group it is in (no subshell: every tool declares its groups at start)
  local parent=""
  [[ "$1" != *" "* ]] || parent="${1% *}"
  _cli_section_bind "$1" "$parent"
}

# A section is bound to the scope of the first command declared after it (its parent: "" or a
# group), and holds that scope's commands from there to the next cli_section in it. Other
# scopes' commands declared meanwhile are not in it (a host group declared after device's sections).
cli_section() {
  local title="${1:?cli_section needs a title}"
  case "${2:-}" in
    "") _CLI_NEXT_STEPS="" ;;
    --steps) _CLI_NEXT_STEPS=1 ;;
    *) echo "$CLI_TOOL: cli_section $title: unknown declaration '$2'" >&2; return 1 ;;
  esac
  _CLI_NEXT_SECTION="$title"
}

# Usage: _cli_section_bind <name> <parent>
_cli_section_bind() {
  local name="$1" scope="${2:-.}" title="$_CLI_NEXT_SECTION"
  if [[ -n "$title" ]]; then
    [[ "$_CLI_US${CLI_SECTIONS_IN[$scope]:-}" == *"$_CLI_US$title$_CLI_US"* ]] ||
      CLI_SECTIONS_IN[$scope]+="$title$_CLI_US"
    [[ -z "$_CLI_NEXT_STEPS" ]] || CLI_SECTION_STEPS[${2:-}$_CLI_US$title]=1
    _CLI_CUR_SECTION[$scope]="$title" _CLI_NEXT_SECTION="" _CLI_NEXT_STEPS=""
  fi
  [[ -z "${_CLI_CUR_SECTION[$scope]:-}" ]] || CLI_SECTION[$name]="${_CLI_CUR_SECTION[$scope]}"
}

# A scope's sections, in order, in the array _CLI_SECS ("" for the top level)
_cli_sections_of() {
  local IFS="$_CLI_US"
  # shellcheck disable=SC2206 # split on _CLI_US alone
  _CLI_SECS=(${CLI_SECTIONS_IN[${1:-.}]:-})
}

# the git group, the validate family, completion and help: the same in every tool, declared last
cli_standard() {
  _cli_git_declare
  _cli_validate_declare
  cli_cmd completion "Output shell completion code" --arg "[shell]" --grant read
  cli_cmd help "This help, a command's, or a topic" --arg "[command...]" --grant read
  # each command's short form, from its verb (list: ls), now that every name is known
  local n
  for n in "${CLI_NAMES[@]}"; do [[ "${CLI_KIND[$n]}" != cmd ]] || _cli_verbs_short "$n"; done
  _CLI_STANDARD_DONE=true
}

# The git group every tool has (anfs-0iq1y; lib/anfs/git.sh holds the commands, loaded on their
# first use): the tool's records in git, scoped to the files its kinds declare. A tool shapes it
# with these, set before cli_standard, and the hook functions git.sh names:
#   CLI_GIT_COLUMNS        history ls's own columns, after RECORDS ("VERSION:versions[] :was[]")
#   CLI_GIT_DIFF_TABLE     diff's --table, when not RECORD STATUS NOTE (ppm's PACKAGE ...)
#   _CLI_GIT_SHOW_DETAIL    history show's own keys, after the commit's
#   CLI_GIT_OPTS           more --opt specs for every git command (dsm's --source)
#   CLI_GIT_REPO_KIND, CLI_GIT_REPO_HELP
#                          what --repo takes, when more than a directory (ppm: a source too)
_cli_git_declare() {
  local o
  local -a opts=(--opt "--repo ${CLI_GIT_REPO_KIND:-dir}: ${CLI_GIT_REPO_HELP:-The repository (default: the current directory)}")
  for o in "${CLI_GIT_OPTS[@]}"; do opts+=(--opt "$o"); done
  # a tool's own history table (CLI_GIT_HISTORY_TABLE), else the generic one and its columns
  local table="${CLI_GIT_HISTORY_TABLE:-}"
  [[ -n "$table" ]] || table="COMMIT:commit DATE:date BY:author SUBJECT:subject RECORDS:records[]${CLI_GIT_COLUMNS:+ $CLI_GIT_COLUMNS} :sha :time# :trailers{} :files[]"
  cli_group git "Its records in git: history, diff, status, checks"
  cli_group "git history" "The commits that touched its records" --default list
  cli_cmd "git history list" "The commits that touched its records, newest first

${CLI_GIT_HISTORY_HELP:-The commits (no merges) that changed the files its kinds declare (their
files:, else a resource's folder), in the repository: COMMIT DATE BY
SUBJECT RECORDS, the records each changed. NAME: only that record's.
--rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
KEY[=VALUE]: only commits with that trailer (any value, or that one);
given again, every one. --since and --until: git's times (2026-12-01,
\"2 weeks ago\", @<epoch>). --json also: sha, time, trailers (an object:
each key's values), files.}" \
    --alias ls --arg "[name]" "${opts[@]}" \
    --opt "--rev rev: The commits git log lists for it (default HEAD)" \
    --opt "--trailer key...: Only commits with this trailer, KEY or KEY=VALUE" \
    --opt "--since time: Made at or after it" \
    --opt "--until time: Made before it" \
    --example "${CLI_TOOL:-tool} git history ls --since '1 week ago'" \
    --table "$table" \
    --grant read
  cli_cmd "git history show" "One commit as its records: what it changed of each

The commit's subject, body and trailers, then each of its records it
changed: its status (added, changed, removed) and a summary." \
    --arg "commit" "${opts[@]}" \
    --detail "commit sha date author subject body:Message trailers{} records[record,status,summary]${_CLI_GIT_SHOW_DETAIL:+ $_CLI_GIT_SHOW_DETAIL} files[]" \
    --grant read
  cli_cmd "git diff" "The records a range changed, and what each needs

What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
in the files its kinds declare: each record, its status and what it
needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
branch...HEAD." \
    --arg "[range]" "${opts[@]}" \
    --table "${CLI_GIT_DIFF_TABLE:-RECORD:record STATUS:status NOTE:note :files#}" --grant read
  cli_cmd "git status" "Its records with uncommitted changes

Each record whose files have changes not committed, staged or not, or are
new: STATUS changed, new or removed; --json also its files." \
    "${opts[@]}" --table "RECORD:record STATUS:status :files[]" --grant read
  cli_cmd "git check" "Its checks at a git hook: pre-commit, commit-msg, pre-push

What it checks of a commit or a push being made, as the hook runner
(lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
the message's file). Most tools have none: nothing, exit 0. 1: refused." \
    --arg "hook" --arg "[arg...]" "${opts[@]}" --result messages --grant read
}

# The git group's commands: lib/anfs/git.sh, sourced on first use
_cli_git() {
  declare -F anfs_git_run >/dev/null || source "$_CLI_LIB/git.sh"
  anfs_git_run "$@"
}
cmd_git_history_list() { _cli_git history_list "$@"; }
cmd_git_history_show() { _cli_git history_show "$@"; }
cmd_git_diff() { _cli_git diff "$@"; }
cmd_git_status() { _cli_git status "$@"; }
cmd_git_check() { _cli_git check "$@"; }

# The validate family every tool has (anfs-g2buy; the order anfs-gptfs Q23 b's, every command
# ending in its verb; lib/anfs/validate.sh holds the commands, loaded on their first run): is it
# right? Its subjects, each with the same list, flags and exit:
#   <noun> validate        each kind the tool keeps (the kinds register: a kind whose tool is this
#                          one, but a state kind; its noun: `pmm image validate`), and
#                          CLI_VALIDATE_KINDS's nouns (set before cli_standard: a subject that is no
#                          kind of the register's, anfs tool's tool). The first kind's noun is
#                          implicit (CLI_NOUN): `ppm validate pcm` is `ppm package validate pcm`,
#                          ppm.package.validate; a group of the noun is made when the tool has none
#   config validate        every tool: its settings (in the config group, made when it has none)
#   installation validate  a tool that puts things here: one with cli_validate_installed, or a
#                          kind whose tool installs them (the register's installed)
# A tool that declares a subject's command itself keeps it (wsm's `space validate`, typed wsm
# validate). A tool whose `validate` is its whole domain's (anfs-gptfs Q27: `dsm validate`, the
# store; `anfs validate`, the machine; no noun) declares it itself, and its first kind's is then
# named in full (`wim item validate`, wim.item.validate). The register is read only when a command
# line needs the sub-commands (validate, a group's help, help, completion, the API's schema): a
# plain command's start reads no more than it did. The rules are the tool's functions
# (validate.sh: cli_validate_<noun>, cli_validate_installed, cli_validate_config).
# noun -> its validate's help (the summary, a blank line, the details), its argument and its
# examples (a line each), when the tool has more to say than the family's (ppm's layers)
declare -gA CLI_VALIDATE_HELP=() CLI_VALIDATE_ARG=() CLI_VALIDATE_EXAMPLES=()
_CLI_VALIDATE_TABLE="THING:thing RULE:rule STATUS:status DETAIL:detail :file :line# :field :fix :tool"
_CLI_VALIDATE_SUBS=""
_cli_validate_declare() {
  _CLI_VALIDATE_SUBS=pending
}

# A group for a subject's noun, when the tool has none: <noun> <summary>
_cli_validate_group() {
  [[ -n "${CLI_KIND[$1]:-}" ]] || cli_group "$1" "$2"
}

# The family's sub-commands, once (the register read): from cli_dispatch, when the line needs them,
# and cli_run
_cli_validate_subs() {
  [[ "$_CLI_VALIDATE_SUBS" == pending ]] || return 0
  _CLI_VALIDATE_SUBS=done
  local n noun installed=false name full
  local -A plural=()
  local -a nouns=(${CLI_VALIDATE_KINDS:-}) common=(--opt "-a --all: Every row, the ok ones too" --opt "--strict: A warning fails too (exit 1)")
  declare -F cli_validate_installed >/dev/null && installed=true
  if [[ -n "${CLI_TOOL:-}" ]] && declare -F anfs_kinds_load >/dev/null; then
    anfs_kinds_load
    for n in "${ANFS_KINDS[@]}"; do
      # a state kind (no files of its own: anfs-gptfs Q8) has no rules to validate
      [[ "${ANFS_KIND_TOOL[$n]}" == "$CLI_TOOL" && "${ANFS_KIND_CLASS[$n]}" != state ]] || continue
      noun="${ANFS_KIND_NOUN[$n]}" plural[${ANFS_KIND_NOUN[$n]}]="$n"
      [[ " ${nouns[*]} " == *" $noun "* ]] || nouns+=("$noun")
      [[ " ${ANFS_KIND_FLAGS[$n]} " != *" installed "* ]] || installed=true
    done
  fi
  local help ex noun_saved="$CLI_NOUN"
  local -a exs=()
  for noun in "${nouns[@]}"; do
    [[ "$noun" =~ ^[a-z][a-z0-9-]*$ && "$noun" != config && "$noun" != installation ]] || continue
    # its command's name as declared (the first kind's: validate) and in full
    name="$noun validate" full="$noun validate"
    [[ "$noun" != "$CLI_NOUN" ]] || name=validate
    # the tool declared it itself (wsm's space validate)
    [[ -z "${CLI_KIND[$name]:-}" || ( "$name" == validate && -z "${CLI_FULL[validate]:-}" ) ]] || continue
    [[ -z "${CLI_KIND[$full]:-}" ]] || continue
    help="${CLI_VALIDATE_HELP[$noun]:-Its ${plural[$noun]:-${noun}s} against their rules: those named, or every one

Each $noun named (a name, <org>/<name>, or its directory: a path), or
every one; --staged: those git's index changes, as staged (the hook
runner's); --at: as a commit holds them (for the release gate). Static:
no network, secrets or running services.}"
    # the tool's own validate is its whole domain's: the first kind's named in full
    if [[ "$name" == validate && -n "${CLI_KIND[validate]:-}" ]]; then name="$full"; CLI_NOUN=""; fi
    if [[ "$name" == *" "* ]]; then _cli_validate_group "$noun" "Its ${plural[$noun]:-${noun}s}"; fi
    exs=()
    while IFS= read -r ex; do [[ -z "$ex" ]] || exs+=(--example "$ex"); done <<< "${CLI_VALIDATE_EXAMPLES[$noun]:-${CLI_TOOL:-tool} $name --json}"
    cli_cmd "$full" "$help" \
      --arg "${CLI_VALIDATE_ARG[$noun]:-[$noun...]}" "${common[@]}" --opt "--staged: Those the index changes, as staged" \
      --opt "--at rev: As commit rev holds them (a tag, a branch, a sha)" \
      --opt "--repo dir: --staged's and --at's repository (default: the current directory)" \
      "${exs[@]}" --table "$_CLI_VALIDATE_TABLE"
    CLI_NOUN="$noun_saved"
    eval "cmd_${name//[ -]/_}() { _cli_validate kind:$noun \"\$@\"; }"
  done
  _cli_validate_group config "Its settings"
  [[ -n "${CLI_KIND[config validate]:-}" ]] ||
    cli_cmd "config validate" "Its settings: each one declared; what the environment overrides

Its settings: a name its local file or the environment sets that it does
not declare (a typo, a setting gone), and a setting the environment
overrides. Never a value." "${common[@]}" --table "$_CLI_VALIDATE_TABLE"
  if $installed && [[ -z "${CLI_KIND[installation validate]:-}" ]]; then
    _cli_validate_group installation "What it put on this machine"
    cli_cmd "installation validate" "What it put on this machine, against its records

What it put on this machine (links, files, records), against what it
recorded, read-only: those of the names given, or all." \
      --arg "[name...]" "${common[@]}" --table "$_CLI_VALIDATE_TABLE"
  fi
}

# The family's commands: lib/anfs/validate.sh, sourced on first use
_cli_validate() {
  declare -F anfs_validate_run >/dev/null || source "$_CLI_LIB/validate.sh"
  anfs_validate_run "$@"
}
cmd_config_validate() { _cli_validate config "$@"; }
cmd_installation_validate() { _cli_validate installed "$@"; }

# A concept too long for --help (06's H4): `<tool> help <name>` prints it, from the function
# topic_<name> (dashes as _). Usage: cli_topic <name> "<summary>"
cli_topic() {
  CLI_TOPICS+=("$1")
  CLI_TOPIC_SUMMARY[$1]="$2"
}

# True when the line asks for help (bare, help, -h or --help before any --) or is plumbing (__*): a tool that does
# work before cli_dispatch (pcm's and pmm's pulls) skips it then. Usage: cli_wants_help "$@"
cli_wants_help() {
  local a
  while [[ $# -gt 0 ]]; do
    case "$1" in -d|--debug|--trace|--time|-v|--verbose|-q|--quiet|--json|--color=*) shift ;; --color) shift 2 ;; *) break ;; esac
  done
  [[ $# -gt 0 && "$1" != help ]] || return 0
  # plumbing (__complete, __schema, __argv, ...) asks for no work either
  [[ "$1" != __* ]] || return 0
  for a in "$@"; do
    case "$a" in --) return 1 ;; -h|--help) return 0 ;; esac
  done
  return 1
}


# The command an alias stands for, or the name itself
cli_resolve() {
  printf '%s\n' "${CLI_ALIAS_TO[$1]:-$1}"
}

# --- What a declaration says ---------------------------------------------------------------

# The canonical sub-commands of a group, in REPLY, separated by |
_cli_children() {
  local n out=""
  for n in "${CLI_NAMES[@]}"; do
    [[ "$n" == "$1 "* && "${n#"$1 "}" != *" "* ]] && out+="${out:+|}${n#"$1 "}"
  done
  REPLY="$out"
}

# What follows a command's name on its usage line, in REPLY: [-y] [--to SPEC] <service>...
_cli_synopsis() {
  local name="$1" out="" short long kind help spec word
  while IFS="$_CLI_US" read -r short long kind help; do
    [[ -n "$short$long" ]] || continue
    out+="${out:+ }[${short:-$long}${kind:+ $kind}${CLI_OPT_MANY[$name$_CLI_US${long:-$short}]:+...}]"
  done <<< "${CLI_OPTSPEC[$name]:-}"
  [[ -z "${CLI_PASS[$name]:-}" ]] || out+="${out:+ }[options]"
  [[ -z "${CLI_TABLE[$name]:-}" ]] || out+="${out:+ }[--<key> VALUES] [--sort=KEYS] [--columns=KEYS] [--limit N] [--after CURSOR|--offset N]"
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    if [[ "$spec" == "["*"]" ]]; then
      out+="${out:+ }$spec"
    else
      word="${spec%...}"
      out+="${out:+ }<$word>"
      [[ "$spec" != *... ]] || out+="..."
    fi
  done <<< "${CLI_ARGSPEC[$name]:-}"
  REPLY="$out"
}

# The usage line of <command> (default: the one running), without the tool's name
cli_usage_line() {
  local name="${1:-$CLI_COMMAND}"
  case "${CLI_KIND[$name]:-}" in
    cmd)   _cli_synopsis "$name"; printf '%s\n' "$name${REPLY:+ $REPLY}" ;;
    group) _cli_children "$name"; printf '%s\n' "$name <$REPLY>" ;;
    *)     printf '%s\n' "$name" ;;
  esac
}

# Every usage error reads the same and exits $CLI_EX_USAGE (64):  <tool>: usage: <tool> <how>
# cli_usage "<tool> <how>"     for a command that words its own
# cli_usage_err [message]      the running command's usage line, after the message
cli_usage() {
  echo "$CLI_TOOL: usage: $*" >&2
  _cli_next "$CLI_TOOL${CLI_COMMAND:+ $CLI_COMMAND} -h"
  exit "$CLI_EX_USAGE"
}

# "next: <command>" on stderr (log.sh's anfs_next, coloured, when it is loaded)
_cli_next() {
  if declare -F anfs_next >/dev/null; then anfs_next --err "$1"
  else printf 'next: %s\n' "$1" >&2
  fi
}

# The command nearest <word> among the top level's (or <group>'s) names and aliases, in REPLY:
# an edit distance of at most 2 (a transposition is 1), and less than the word's length;
# empty when none
_cli_nearest() {
  local word="$1" group="${2:-}" n cand best="" bd=3 d
  local -a cands=()
  for n in "${CLI_NAMES[@]}"; do
    if [[ -n "$group" ]]; then [[ "$n" == "$group "* && "${n#"$group "}" != *" "* ]] || continue; n="${n#"$group "}"
    else [[ "$n" != *" "* ]] || continue
    fi
    cands+=("$n")
  done
  for n in "${!CLI_ALIAS_TO[@]}"; do
    if [[ -n "$group" ]]; then [[ "$n" == "$group "* && "${n#"$group "}" != *" "* ]] || continue; cands+=("${n#"$group "}")
    else [[ "$n" != *" "* ]] && cands+=("$n")
    fi
  done
  for cand in "${cands[@]}"; do
    _cli_distance "$word" "$cand"; d=$REPLY
    if (( d < bd && d < ${#word} )); then bd=$d best="$cand"; fi
  done
  REPLY="$best"
}

# The edit distance of two words (optimal string alignment: a transposition counts 1), in REPLY
_cli_distance() {
  local a="$1" b="$2" i j c la=${#1} lb=${#2} x y z
  local -A d=()
  for (( i = 0; i <= la; i++ )); do d[$i,0]=$i; done
  for (( j = 0; j <= lb; j++ )); do d[0,$j]=$j; done
  for (( i = 1; i <= la; i++ )); do
    for (( j = 1; j <= lb; j++ )); do
      [[ "${a:i-1:1}" == "${b:j-1:1}" ]] && c=0 || c=1
      x=$(( d[$((i-1)),$j] + 1 )) y=$(( d[$i,$((j-1))] + 1 )) z=$(( d[$((i-1)),$((j-1))] + c ))
      (( y >= x )) || x=$y
      (( z >= x )) || x=$z
      if (( i > 1 && j > 1 )) && [[ "${a:i-1:1}" == "${b:j-2:1}" && "${a:i-2:1}" == "${b:j-1:1}" ]]; then
        z=$(( d[$((i-2)),$((j-2))] + 1 ))
        (( z >= x )) || x=$z
      fi
      d[$i,$j]=$x
    done
  done
  REPLY=${d[$la,$lb]}
}

# An unknown command (06's H8): one line, the nearest one, next: the help. Exit 64.
# Usage: _cli_unknown_command "<words as typed>" [group]
_cli_unknown_command() {
  local words="$1" group="${2:-}" word="${1#"${2:+$2 }"}"
  _cli_nearest "$word" "$group"
  echo "$CLI_TOOL: unknown command '$words'${REPLY:+ (did you mean ${group:+$group }$REPLY?)}" >&2
  _cli_next "$CLI_TOOL${group:+ $group} -h"
  return "$CLI_EX_USAGE"
}
cli_usage_err() {
  [[ $# -eq 0 ]] || echo "$CLI_TOOL: $*" >&2
  cli_usage "$CLI_TOOL $(cli_usage_line)"
}

# A field error (anfs-sbfx0): a value the command refuses, naming the field it is about and a code,
# one word (invalid, required, taken, unknown, reserved, too_long), so a program shows it beside
# the field (an SDK model's errors.add(field, code)). A usage error (64), or --exit N's (73: the
# value is taken; 1: what it names is not there). On a terminal it reads as cli_usage_err does (its
# usage line after a usage error's message); under --json stderr's last line is one JSON object,
# {"error":"<message>","field":"<field>","code":"<code>"}, and nothing follows it: the toolkit API's
# error message is a run's last stderr line, so the caller gets it whole.
# --next <cmd>: the command that helps, after the message on a terminal (anfs_fail_next's).
# Usage: cli_field_err [--exit N] [--next <cmd>] <field> <code> <message>...
cli_field_err() {
  local rc="$CLI_EX_USAGE" next=""
  [[ "${1:-}" != --exit ]] || { rc="$2"; shift 2; }
  [[ "${1:-}" != --next ]] || { next="$2"; shift 2; }
  local field="$1" code="$2"
  shift 2
  if _cli_json_on; then
    local m f c
    _cli_jstr "$*"; m=$REPLY
    _cli_jstr "$field"; f=$REPLY
    _cli_jstr "$code"; c=$REPLY
    printf '{"error":%s,"field":%s,"code":%s}\n' "$m" "$f" "$c" >&2
    declare -F _anfs_log >/dev/null && _anfs_log error "$* ($field: $code, exit $rc)" || true
    exit "$rc"
  fi
  [[ "$rc" != "$CLI_EX_USAGE" || -n "$next" ]] || cli_usage_err "$*"
  if [[ -n "$next" ]] && declare -F anfs_fail_next >/dev/null; then anfs_fail_next "$rc" "$next" "$*"; fi
  if declare -F anfs_fail >/dev/null; then anfs_fail "$rc" "$*"; fi
  echo "$CLI_TOOL: $*" >&2
  exit "$rc"
}

# A JSON string for <text>, quotes included, into REPLY (log.sh's _anfs_jstr when it is loaded)
_cli_jstr() {
  if declare -F _anfs_jstr >/dev/null; then _anfs_jstr "$1"; return; fi
  local s="$1"
  s=${s//\\/\\\\} s=${s//\"/\\\"} s=${s//$'\n'/\\n} s=${s//$'\r'/\\r} s=${s//$'\t'/\\t}
  REPLY="\"$s\""
}

# True when <name> is a command: a cmd_ function exists for it
cli_has() {
  [[ "$1" =~ ^[a-z_][a-z0-9_\ -]*$ ]] && declare -F "cmd_${1//[ -]/_}" >/dev/null
}

# --- Reading the line ----------------------------------------------------------------------

# The options every tool takes. Sets ANFS_DEBUG / ANFS_TRACE / ANFS_TIME (exported, so a tool run by this one
# follows) and ANFS_JSON (not exported: a tool run by this one decides for itself), and leaves
# the remaining arguments in CLI_ARGS.
cli_globals() {
  local arg rest=false
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -d|--debug)   export ANFS_DEBUG=true ;;
      -v|--verbose) export ANFS_VERBOSE=true ;;
      -q|--quiet)   export ANFS_QUIET=true ;;
      --trace)      export ANFS_TRACE=true ;;
      --time)       export ANFS_TIME=true ;;
      --color)      [[ $# -ge 2 ]] || cli_usage_err "--color takes auto, always or never"
                    cli_color "$2"; shift ;;
      *) break ;;
    esac
    shift
  done
  CLI_ARGS=()
  for arg in "$@"; do
    if $rest; then CLI_ARGS+=("$arg")
    elif [[ "$arg" == -- ]]; then rest=true; CLI_ARGS+=("$arg")
    elif [[ "$arg" == --json ]]; then ANFS_JSON=true
    elif [[ "$arg" == --color=* ]]; then cli_color "${arg#--color=}"
    else CLI_ARGS+=("$arg")
    fi
  done
}

# --color=WHEN: always and never set what log.sh's anfs_color_on reads, over what the environment
# says (exported: a tool this one runs follows); auto leaves it to the terminal. Usage: cli_color WHEN
cli_color() {
  case "$1" in
    always) unset NO_COLOR CLICOLOR; export CLICOLOR_FORCE=1 ;;
    never)  unset CLICOLOR_FORCE FORCE_COLOR; export NO_COLOR=1 ;;
    auto)   unset NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ;;
    *) cli_usage_err "--color takes auto, always or never, not '$1'" ;;
  esac
}

# Find the option <word> (-y or --yes) of <command>: its key, kind and names in _O_* (_O_NAME
# its name as declared, long first; _O_MANY 1 when it repeats). Returns 1 when the command has
# none by that name.
_cli_opt() {
  local short long kind help
  _O_LIST="" _O_CMD="$1" _O_NAME="$2" _O_MANY=""
  while IFS="$_CLI_US" read -r short long kind help; do
    [[ -n "$short$long" ]] || continue
    if [[ "$2" == "$short" || "$2" == "$long" ]]; then
      _O_KIND="$kind" _O_KEY="${long#--}" _O_NAME="${long:-$short}"
      _O_MANY="${CLI_OPT_MANY[$1$_CLI_US$_O_NAME]:-}"
      [[ -n "$_O_KEY" ]] || _O_KEY="${short#-}"
      return 0
    fi
  done <<< "${CLI_OPTSPEC[$1]:-}"
  # Every command takes -y: one with nothing to ask ignores it, so a caller (a script, the
  # toolkit API's yes) never has to know which commands ask. A declaration only says what it skips.
  if [[ "$2" == -y || "$2" == --yes ]]; then
    _O_KIND="" _O_KEY=yes
    return 0
  fi
  # And -v, the children's output shown (log.sh's anfs_run), unless the command has its own -v
  if [[ "$2" == -v || "$2" == --verbose ]]; then
    _O_KIND="" _O_KEY=verbose
    return 0
  fi
  # And -q, an action's own lines left out (log.sh's anfs_quiet), unless the command has its own -q
  if [[ "$2" == -q || "$2" == --quiet ]]; then
    _O_KIND="" _O_KEY=quiet
    return 0
  fi
  # And -i, to be asked for what is not given (_cli_ask_missing)
  if [[ "$2" == -i || "$2" == --interactive ]]; then
    _O_KIND="" _O_KEY=interactive
    return 0
  fi
  # A list's flags (--table): --<key>, --sort, --columns, --limit, --after, --offset; _O_LIST says which
  [[ -n "${CLI_TABLE[$1]:-}" && "$2" == --?* ]] || return 1
  local w="${2#--}" k
  w="${w,,}"
  if [[ "$w" == sort || "$w" == columns ]]; then
    _O_KIND=KEYS _O_KEY="$w" _O_LIST="$w"
    return 0
  fi
  # the page's (a key of either name has no filter flag)
  if [[ "$w" == limit ]]; then _O_KIND=N _O_KEY=limit _O_LIST=limit; return 0; fi
  if [[ "$w" == after ]]; then _O_KIND=CURSOR _O_KEY=after _O_LIST=after; return 0; fi
  if [[ "$w" == offset ]]; then _O_KIND=N _O_KEY=offset _O_LIST=offset; return 0; fi
  for k in ${CLI_TABLE_KEYS[$1]}; do
    k="${k%\[\]}"
    [[ "${k,,}" == "$w" ]] || continue
    _O_KIND=VALUE _O_KEY="$k" _O_LIST=filter
    return 0
  done
  return 1
}

# The keys of <command>'s --table, without [], into REPLY: "a, b, c"
_cli_table_keys() {
  local k out=""
  for k in ${CLI_TABLE_KEYS[$1]:-}; do out+="${out:+, }${k%\[\]}"; done
  REPLY="$out"
}

# An unknown option, refused; a list's says its keys
_cli_unknown_opt() {
  if [[ -n "${CLI_TABLE[$1]:-}" ]]; then
    _cli_table_keys "$1"
    cli_usage_err "unknown option '$2' (a list flag is --<key> of its columns, $REPLY; --sort, --columns, --limit, --after or --offset)"
  fi
  cli_usage_err "unknown option '$2'"
}

# --sort's or --columns' <keys> (comma-separated; --sort's may start with -), each found among
# <command>'s, case-insensitively, into REPLY as declared; a usage error for one that is none
_cli_table_keylist() {
  local name="$1" flag="$2" k d want out="" found
  local -a ks=()
  IFS=, read -ra ks <<< "$3"
  for want in "${ks[@]}"; do
    d=""
    [[ "$flag" != sort || "$want" != -* ]] || { d=-; want="${want#-}"; }
    found=""
    for k in ${CLI_TABLE_KEYS[$name]}; do
      k="${k%\[\]}"
      [[ "${k,,}" != "${want,,}" ]] || { found="$k"; break; }
    done
    if [[ -z "$found" ]]; then
      cli_usage_err "--$flag: no key '$want'"
    fi
    out+="${out:+,}$d$found"
  done
  REPLY="$out"
}

_cli_opt_set() {
  case "${_O_LIST:-}" in
    filter)
      CLI_FILTER[$_O_KEY]="${CLI_FILTER[$_O_KEY]:+${CLI_FILTER[$_O_KEY]}$'\n'}$1"
      return 0
      ;;
    sort|columns)
      _cli_table_keylist "$_O_CMD" "$_O_LIST" "$1"
      if [[ "$_O_LIST" == sort ]]; then CLI_SORT="${CLI_SORT:+$CLI_SORT,}$REPLY"
      else CLI_COLUMNS="${CLI_COLUMNS:+$CLI_COLUMNS,}$REPLY"
      fi
      return 0
      ;;
    limit)
      [[ -z "$CLI_LIMIT" ]] || cli_usage_err "--limit takes one value, and was given more than once"
      [[ "$1" =~ ^[1-9][0-9]{0,8}$ ]] || cli_usage_err "--limit takes a number of rows from 1, not '$1' (none: all of them)"
      CLI_LIMIT="$1"
      return 0
      ;;
    after)
      [[ -z "$CLI_AFTER" ]] || cli_usage_err "--after takes one value, and was given more than once"
      [[ -n "$1" ]] || cli_usage_err "--after takes a cursor (a page's next_cursor)"
      [[ -z "$CLI_OFFSET" ]] || cli_usage_err "--after or --offset: a page is after a cursor or after a number of rows, not both"
      CLI_AFTER="$1"
      return 0
      ;;
    offset)
      [[ -z "$CLI_OFFSET" ]] || cli_usage_err "--offset takes one value, and was given more than once"
      [[ "$1" =~ ^(0|[1-9][0-9]{0,8})$ ]] || cli_usage_err "--offset takes a number of rows from 0, not '$1'"
      [[ -z "$CLI_AFTER" ]] || cli_usage_err "--after or --offset: a page is after a cursor or after a number of rows, not both"
      CLI_OFFSET="$1"
      return 0
      ;;
  esac
  if [[ -z "$_O_KIND" ]]; then
    CLI_OPT[$_O_KEY]=true
  else
    # A one-value option given twice is refused, as the toolkit API refuses an array for it:
    # only a repeating one (--opt "--link REF...") keeps each
    if [[ -z "$_O_MANY" && -n "${CLI_OPT[$_O_KEY]+set}" ]]; then
      cli_usage_err "$_O_NAME takes one value, and was given more than once"
    fi
    CLI_OPT[$_O_KEY]="${CLI_OPT[$_O_KEY]:+${CLI_OPT[$_O_KEY]}$'\n'}$1"
  fi
}

# Check a command's line against its declaration, into CLI_OPT and CLI_POS
_cli_parse() {
  local name="$1" arg rest=false pass="${CLI_PASS[$1]:-}" i c spec min=0 max=0 many=false
  shift
  CLI_OPT=() CLI_POS=() CLI_PATTERNS=() CLI_FILTER=() CLI_SORT="" CLI_COLUMNS="" CLI_LIMIT="" CLI_AFTER="" CLI_OFFSET=""
  while [[ $# -gt 0 ]]; do
    arg="$1"
    shift
    if $rest || [[ "$arg" != -?* ]]; then
      CLI_POS+=("$arg")
      continue
    fi
    case "$arg" in
      --)
        rest=true
        [[ -z "$pass" ]] || CLI_POS+=("$arg")
        ;;
      --*=*)
        if _cli_opt "$name" "${arg%%=*}" && [[ -n "$_O_KIND" ]]; then
          _cli_opt_set "${arg#*=}"
        elif [[ -n "$pass" ]]; then CLI_POS+=("$arg")
        else _cli_unknown_opt "$name" "${arg%%=*}"
        fi
        ;;
      --*|-?)
        if _cli_opt "$name" "$arg"; then
          if [[ -n "$_O_KIND" ]]; then
            [[ $# -gt 0 ]] || cli_usage_err "$arg needs a value ($_O_KIND)"
            _cli_opt_set "$1"
            shift
          else
            _cli_opt_set
          fi
        elif [[ "$arg" == -h || "$arg" == --help ]]; then
          [[ "$arg" != --help ]] || _CLI_HELP_LONG=true
          cli_help_command "$name"
          exit 0
        elif [[ -n "$pass" ]]; then CLI_POS+=("$arg")
        else _cli_unknown_opt "$name" "$arg"
        fi
        ;;
      *)
        # Short flags run together, -cfr; the last may take a value
        if [[ -n "$pass" ]] && ! _cli_opt "$name" "-${arg:1:1}"; then
          CLI_POS+=("$arg")
          continue
        fi
        for (( i = 1; i < ${#arg}; i++ )); do
          c="-${arg:i:1}"
          _cli_opt "$name" "$c" || cli_usage_err "unknown option '$c'"
          if [[ -n "$_O_KIND" ]]; then
            if (( i < ${#arg} - 1 )); then
              _cli_opt_set "${arg:i+1}"
            else
              [[ $# -gt 0 ]] || cli_usage_err "$c needs a value ($_O_KIND)"
              _cli_opt_set "$1"
              shift
            fi
            break
          fi
          _cli_opt_set
        done
        ;;
    esac
  done

  if ${CLI_OPT[interactive]:-false}; then
    ! ${CLI_OPT[yes]:-false} || cli_usage_err "-i and -y: one asks, the other does not"
    _cli_json_asks "-i asks for what is not given"
    if ! _cli_terminal; then
      echo "$CLI_TOOL: -i needs a terminal" >&2
      exit "$CLI_EX_TERMINAL"
    fi
    [[ -n "${CLI_ASKS[$name]:-}" ]] || _cli_ask_missing "$name"
  fi

  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    [[ "$spec" == "["* ]] || min=$((min + 1))
    max=$((max + 1))
    [[ "$spec" != *"..."* ]] || many=true
  done <<< "${CLI_ARGSPEC[$name]:-}"
  [[ -z "$pass" ]] || many=true
  (( ${#CLI_POS[@]} >= min )) || cli_usage_err
  $many || (( ${#CLI_POS[@]} <= max )) || cli_usage_err "too many arguments"
  # A list's patterns are the library's (anfs_table applies them): the command gets no "$@"
  if [[ -n "${CLI_TABLE_PATTERNS[$name]:-}" ]]; then
    CLI_PATTERNS=("${CLI_POS[@]}") CLI_POS=()
  fi
}

# True when stdin is a terminal. _ANFS_TEST_TERMINAL=1 makes it one for -i, so a test can pipe
# the answers in.
_cli_terminal() {
  [[ -t 0 || "${_ANFS_TEST_TERMINAL:-}" == 1 ]]
}

# One question of -i, on stderr; the answer in REPLY. The kind's candidates are listed first (up
# to 20); a lone one is the default. End of input is "nothing done", exit 1. With gum (_cli_gum)
# the candidates are a picker: <how> multi picks any (REPLY space-separated), optional adds
# "(none)"; "(other)" asks for a value the candidates do not have.
_cli_ask_line() {
  local kind="$1" question="$2" how="${3:-}" line default="" i=0
  local -a cands=()
  while IFS= read -r line; do
    [[ -z "$line" ]] || cands+=("$line")
  done < <(_cli_candidates "$kind" 2>/dev/null)
  [[ "${cands[0]:-}" != :* ]] || cands=()
  if _cli_gum; then
    [[ ${#cands[@]} -ne 1 ]] || default="${cands[0]%%$'\t'*}"
    if [[ ${#cands[@]} -eq 0 ]]; then
      anfs_prompt input "$question" ""
    elif [[ "$how" == multi ]]; then
      anfs_prompt multi "$question" "" "${cands[@]}"
      REPLY="${REPLY//$'\n'/ }"
    else
      [[ "$how" != optional ]] || cands+=($'(none)\tleave it out')
      anfs_prompt select "$question" "$default" "${cands[@]}" $'(other)\ttype another'
      case "$REPLY" in
        "(none)") REPLY="" ;;
        "(other)") anfs_prompt input "$question" "" ;;
      esac
    fi
    return 0
  fi
  for line in "${cands[@]}"; do
    if (( ++i > 20 )); then
      echo "  ..." >&2
      break
    fi
    printf '  %s\n' "${line/$'\t'/  }" >&2
  done
  [[ ${#cands[@]} -ne 1 ]] || default="${cands[0]%%$'\t'*}"
  printf '%s%s: ' "$question" "${default:+ [$default]}" >&2
  if ! IFS= read -r REPLY; then
    printf '\n%s: nothing done\n' "$CLI_TOOL" >&2
    exit 1
  fi
  [[ -n "$REPLY" ]] || REPLY="$default"
}

# -i: ask for each positional argument not given, in order, then each value option not given (a
# flag is not asked), into CLI_POS and CLI_OPT as if typed. Enter leaves an optional one out (and
# so every argument after it); a required argument is asked again. A ... argument is asked once
# and the answer split on spaces.
_cli_ask_missing() {
  local name="$1" spec word q n short long kind help key
  local -a specs=() opts=() words=()
  while IFS= read -r spec; do
    [[ -z "$spec" ]] || specs+=("$spec")
  done <<< "${CLI_ARGSPEC[$name]:-}"
  # a list's patterns are not asked for: they only narrow what it prints
  [[ -z "${CLI_TABLE_PATTERNS[$name]:-}" ]] || specs=()
  for (( n = ${#CLI_POS[@]}; n < ${#specs[@]}; n++ )); do
    spec="${specs[$n]}"
    word="${spec#[}" word="${word%]}" word="${word%...}"
    q="$spec"
    [[ "$spec" == "["* ]] || { q="<$word>"; [[ "$spec" != *... ]] || q+="..."; }
    CLI_COMPLETE_ARGS=("${CLI_POS[@]}")
    local how=""
    [[ "$spec" != *... ]] || how=multi
    [[ "$spec" != "["* ]] || how=optional
    while _cli_ask_line "$word" "$q" "$how"; [[ -z "$REPLY" && "$spec" != "["* ]]; do :; done
    [[ -n "$REPLY" ]] || break
    if [[ "$spec" == *... ]]; then
      read -ra words <<< "$REPLY"
      CLI_POS+=("${words[@]}")
      break
    fi
    CLI_POS+=("$REPLY")
  done
  while IFS= read -r spec; do
    [[ -z "$spec" ]] || opts+=("$spec")
  done <<< "${CLI_OPTSPEC[$name]:-}"
  for spec in "${opts[@]}"; do
    IFS="$_CLI_US" read -r short long kind help <<< "$spec"
    [[ -n "$kind" ]] || continue
    key="${long#--}"
    [[ -n "$key" ]] || key="${short#-}"
    [[ -z "${CLI_OPT[$key]+set}" ]] || continue
    _cli_ask_line "${kind,,}" "${help:-${long:-$short}} ($kind)" optional
    [[ -z "$REPLY" ]] || CLI_OPT[$key]="$REPLY"
  done
}

# Run a declared command from inside the tool, as if typed: `cli_run up --fresh "$id"`. The
# line is checked like any other, and the caller's own options and arguments are put back after.
# This is how one command runs another, and how a test runs one.
cli_run() {
  [[ "$1" != validate && "$1" != *" validate" ]] || _cli_validate_subs
  local name="${CLI_ALIAS_TO[$1]:-$1}" saved savedf rc caller="${CLI_COMMAND:-}"
  local sort="$CLI_SORT" columns="$CLI_COLUMNS" limit="$CLI_LIMIT" after="$CLI_AFTER" offset="$CLI_OFFSET"
  local -a pos=("${CLI_POS[@]}") pats=("${CLI_PATTERNS[@]}")
  shift
  saved=$(declare -p CLI_OPT) savedf=$(declare -p CLI_FILTER)
  # the running command, while it runs: its own usage line is what cli_usage_err prints
  CLI_COMMAND="$name"
  _cli_parse "$name" "$@"
  local sopt="${_ANFS_SPACE_OPT:-}" oopt="${_ANFS_ORG_OPT:-}"
  _cli_space_opts "$name"
  # run as the line's own command (a test's), one that writes into a source ends as cli_dispatch's
  # does; run by another command, what it wrote is the caller's, committed at the caller's end
  local ends=false
  [[ -n "$caller" || -z "${CLI_WRITES_SOURCE[$name]:-}" ]] || { ends=true; _cli_commit_flags; }
  "cmd_${name//[ -]/_}" "${CLI_POS[@]}"
  rc=$?
  ! $ends || _cli_commit_end "$rc" || rc=$?
  CLI_COMMAND="$caller" _ANFS_SPACE_OPT="$sopt" _ANFS_ORG_OPT="$oopt"
  eval "${saved/#declare -A/declare -gA}"
  eval "${savedf/#declare -A/declare -gA}"
  CLI_POS=("${pos[@]}") CLI_PATTERNS=("${pats[@]}") CLI_SORT="$sort" CLI_COLUMNS="$columns"
  CLI_LIMIT="$limit" CLI_AFTER="$after" CLI_OFFSET="$offset"
  return "$rc"
}

# The shared --space and --organization's values, for the resolver (scope.sh): the command line's
# (_ANFS_SPACE_OPT, _ANFS_ORG_OPT), "" when the command declares neither or was given none. Not
# exported: a tool this one runs has its own command line
_cli_space_opts() {
  _ANFS_SPACE_OPT="" _ANFS_ORG_OPT=""
  case " ${CLI_SPACE_DECL[$1]:-} " in *" space "*) _ANFS_SPACE_OPT="${CLI_OPT[space]:-}" ;; esac
  case " ${CLI_SPACE_DECL[$1]:-} " in *" organization "*) _ANFS_ORG_OPT="${CLI_OPT[organization]:-}" ;; esac
  return 0
}

# A command declared --writes-source: --commit and --no-commit are one or the other
_cli_commit_flags() {
  ! { ${CLI_OPT[commit]:-false} && ${CLI_OPT[no-commit]:-false}; } || cli_usage_err "--commit or --no-commit, not both"
}

# Its end, given the function's exit status: what it wrote into a source committed when asked,
# else where to commit it (commit.sh); a failure commits nothing. Usage: _cli_commit_end <rc>
_cli_commit_end() {
  if (( $1 )); then _ANFS_WROTE=(); return 0; fi
  anfs_commit_end
}

# Find the command the leading words name: its full name in _CLI_NAME, how many words it took
# in _CLI_SHIFT. Returns 1 when the first word is no command, 2 when a group's sub-command is
# missing or unknown (_CLI_NAME is then the group).
_cli_find() {
  local w1="${1:-}" w2 noun=0
  _CLI_NAME="" _CLI_SHIFT=0
  [[ -n "$w1" ]] || return 1
  # the implicit noun typed (wim item list): the words after it, but a command declared in full
  # (wim item validate: the tool's own validate is its whole domain's)
  if [[ -n "$CLI_NOUN" && "$w1" == "$CLI_NOUN" && -n "${2:-}" && "${2:-}" != -* ]] &&
    [[ -z "${CLI_KIND[$w1]:-}" || -z "${CLI_KIND[$w1 $2]:-}" ]]; then
    shift; w1="$1" noun=1
  fi
  w1="${CLI_ALIAS_TO[$w1]:-$w1}"
  [[ -n "${CLI_KIND[$w1]:-}" ]] || cli_has "$w1" || return 1
  _CLI_NAME="$w1" _CLI_SHIFT=$(( 1 + noun ))
  shift
  # a group holds sub-commands, and groups (git history list): down to the command
  while [[ "${CLI_KIND[$_CLI_NAME]:-}" == group ]]; do
    w1="$_CLI_NAME" w2="${1:-}"
    # an option where the sub-command would be: the group's default takes it (not -h, --help)
    if [[ "$w2" == -?* && "$w2" != -h && "$w2" != --help && -n "${CLI_GROUP_DEFAULT[$w1]:-}" ]]; then
      _CLI_NAME="$w1 ${CLI_GROUP_DEFAULT[$w1]}"
      [[ "${CLI_KIND[$_CLI_NAME]:-}" != group ]] || continue
      return 0
    fi
    # a word that is no sub-command, or none: the default takes it too (cli_group --default-args)
    if [[ -n "${CLI_GROUP_DEFAULT_ARGS[$w1]:-}" && -n "${CLI_GROUP_DEFAULT[$w1]:-}" ]] &&
      [[ -z "$w2" || ( "$w2" != -* && -z "${CLI_KIND[${CLI_ALIAS_TO[$w1 $w2]:-$w1 $w2}]:-}" ) ]]; then
      _CLI_NAME="$w1 ${CLI_GROUP_DEFAULT[$w1]}"
      [[ "${CLI_KIND[$_CLI_NAME]:-}" != group ]] || continue
      return 0
    fi
    [[ -n "$w2" && "$w2" != -* ]] || return 2
    w2="${CLI_ALIAS_TO[$w1 $w2]:-$w1 $w2}"
    # a group's plumbing: a cmd_ function nothing declared (anfs organization __own)
    [[ -n "${CLI_KIND[$w2]:-}" ]] || { [[ "${w2##* }" == __* ]] && cli_has "$w2"; } || return 2
    _CLI_NAME="$w2" _CLI_SHIFT=$(( _CLI_SHIFT + 1 ))
    shift
  done
  return 0
}

# Run the command the line names; help when there is none
cli_dispatch() {
  local rc=0
  # the run's first tool: only its lists follow the directory (scope.sh, ONLY THE COMMAND TYPED)
  [[ -n "${ANFS_SCOPE_RUN:-}" ]] || export ANFS_SCOPE_RUN="$$"
  cli_globals "$@"
  set -- "${CLI_ARGS[@]}"
  # the line as typed, globals out: a plan's next (anfs_changes_end) is it without -n
  CLI_LINE=("$@")
  # the validate family's sub-commands, when the line may need them: a word not declared yet
  # (validate, installation, the implicit noun typed), <group> validate, a group's help, help,
  # completion and the plumbing; never a plain command's run, nor the bare help
  if [[ -n "$_CLI_VALIDATE_SUBS" && -n "${1:-}" ]]; then
    case "${CLI_KIND[${CLI_ALIAS_TO[$1]:-$1}]:-}" in
      cmd) [[ "$1" != help ]] || _cli_validate_subs ;;
      group) case "${2:-}" in validate|""|-h|--help|help) _cli_validate_subs ;; esac ;;
      *) _cli_validate_subs ;;
    esac
  fi
  if [[ "${1:-}" == __complete ]]; then
    shift
    _cli_complete "$@" 2>/dev/null || true
    return 0
  fi
  if [[ "${1:-}" == __summaries ]]; then
    local i
    for i in "${!CLI_NAMES[@]}"; do printf '%s\t%s\0' "${CLI_NAMES[$i]}" "${CLI_SUMMARIES[$i]}"; done
    return 0
  fi
  if [[ "${1:-}" == __tables ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ -z "${CLI_TABLE[$t]:-}" ]] || printf '%s\t%s\0' "$t" "${CLI_TABLE[$t]}"
    done
    return 0
  fi
  if [[ "${1:-}" == __commits ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ -z "${CLI_WRITES_SOURCE[$t]:-}" ]] || printf '%s\0' "$t"
    done
    return 0
  fi
  # each command's grammar facts, for anfs tool validate's grammar row: its name, its words with
  # the implicit noun, the aliases and the grant its declaration gave, whether it is --changes and
  # --passthrough, and the tool's CLI_NOUN; a unit separator between, a NUL after each
  if [[ "${1:-}" == __grammar ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ "${CLI_KIND[$t]}" == cmd ]] || continue
      printf '%s\037%s\037%s\037%s\037%s\037%s\037%s\0' "$t" "${CLI_FULL[$t]:-$t}" "${CLI_ALIAS_DECLARED[$t]:-}" \
        "${CLI_GRANT_DECLARED[$t]:-}" "${CLI_CHANGES[$t]:+changes}" "${CLI_PASS[$t]:+passthrough}" "$CLI_NOUN"
    done
    return 0
  fi
  if [[ "${1:-}" == __spaces ]]; then
    local t d
    for t in "${CLI_NAMES[@]}"; do
      [[ "${CLI_KIND[$t]}" == cmd ]] || continue
      d="${CLI_SPACE_DECL[$t]:-}"
      [[ " ${CLI_TABLE_KEYS[$t]:-} " != *" space "* ]] || d+="${d:+ }filter"
      # its SPACE argument (space, [space], space...) names the space as --space would
      [[ $'\n'"${CLI_ARGSPEC[$t]:-}" != *$'\n'space$'\n'* && $'\n'"${CLI_ARGSPEC[$t]:-}" != *$'\n'"[space]"$'\n'* &&
         $'\n'"${CLI_ARGSPEC[$t]:-}" != *$'\n'"space..."$'\n'* && $'\n'"${CLI_ARGSPEC[$t]:-}" != *$'\n'"[space...]"$'\n'* ]] ||
        d+="${d:+ }argument"
      printf '%s\t%s\t%s\0' "$t" "cmd_${t//[ -]/_}" "$d"
    done
    return 0
  fi
  if [[ "${1:-}" == __changes ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ -z "${CLI_CHANGES[$t]:-}" ]] || printf '%s\0' "$t"
    done
    return 0
  fi
  if [[ "${1:-}" == __hosts ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ -z "${CLI_HOST[$t]:-}" ]] || printf '%s\t%s\0' "$t" "${CLI_HOST[$t]}"
    done
    return 0
  fi
  if [[ "${1:-}" == __details ]]; then
    local t
    for t in "${CLI_NAMES[@]}"; do
      [[ -z "${CLI_DETAIL[$t]:-}" ]] || printf '%s\t%s\t%s\0' "$t" "${CLI_DETAIL[$t]}" "${CLI_DETAIL_JSON[$t]:-}"
    done
    return 0
  fi
  # the toolkit API's methods (methods.sh): the schema, and a method's params as the argv
  if [[ "${1:-}" == __schema || "${1:-}" == __argv || "${1:-}" == __grant ]]; then
    declare -F cli_methods >/dev/null || source "$_CLI_LIB/methods.sh"
    case "$1" in
      __schema) cli_methods ;;
      __argv) shift; cli_method_argv "$@" ;;
      __grant) shift; cli_grant "$@" ;;
    esac
    return 0
  fi
  if [[ "${1:-}" == --version ]]; then
    [[ -n "$CLI_VERSION" ]] || cli_package_version
    printf '%s %s\n' "$CLI_TOOL" "${CLI_VERSION:-unknown}"
    return 0
  fi
  ! declare -F anfs_log_start >/dev/null || anfs_log_start "$@"
  case "${1:-}" in
    "")     _CLI_HELP_LEVEL=bare; cli_help; return 0 ;;
    -h)     _CLI_HELP_LEVEL=short; cli_help; return 0 ;;
    --help) _CLI_HELP_LEVEL=long _CLI_HELP_LONG=true; cli_help; return 0 ;;
    help)
      _CLI_HELP_LEVEL=long _CLI_HELP_LONG=true
      shift
      cmd_help "$@"
      return
      ;;
  esac

  _cli_find "$@" || rc=$?
  case "$rc" in
    1)
      _cli_unknown_command "$1"
      return
      ;;
    2)
      # A group on its own shows what it holds; with a word that is none of them, it is an error
      local nxt="${*:_CLI_SHIFT+1:1}"
      if [[ $# -le $_CLI_SHIFT || "$nxt" == -h || "$nxt" == --help ]]; then
        [[ "$nxt" != --help ]] || _CLI_HELP_LONG=true
        cli_help_command "$_CLI_NAME"
        return 0
      fi
      _cli_unknown_command "$_CLI_NAME $nxt" "$_CLI_NAME"
      return
      ;;
  esac
  shift "$_CLI_SHIFT"
  CLI_COMMAND="$_CLI_NAME"
  if [[ "${CLI_KIND[$CLI_COMMAND]:-}" == cmd ]]; then
    _cli_parse "$CLI_COMMAND" "$@"
    ! ${CLI_OPT[verbose]:-false} || export ANFS_VERBOSE=true
    ! ${CLI_OPT[quiet]:-false} || export ANFS_QUIET=true
    # -n of a command that declares it: _ANFS_DRY_RUN, for the libraries (scope.sh's notes); not
    # exported, a tool this one runs has its own line
    _ANFS_DRY_RUN=false
    ! ${CLI_OPT[dry-run]:-false} || _ANFS_DRY_RUN=true
    _cli_space_opts "$CLI_COMMAND"
    # what the host or its anfsd must see: never from a job's sandbox (cli_cmd --host, --bus)
    [[ -z "${CLI_HOST[$CLI_COMMAND]:-}" ]] || cli_guard "${CLI_HOST[$CLI_COMMAND]}" || exit 1
    # A tool's own step between the line being read and the command running (ppm turns the
    # options into the variables its helpers read)
    ! declare -F cli_before_command >/dev/null || cli_before_command
    if [[ -n "${CLI_WRITES_SOURCE[$CLI_COMMAND]:-}" ]]; then
      _cli_commit_flags
      "cmd_${CLI_COMMAND//[ -]/_}" "${CLI_POS[@]}"
      rc=$?
      _cli_commit_end "$rc" || rc=$?
      return "$rc"
    fi
    "cmd_${CLI_COMMAND//[ -]/_}" "${CLI_POS[@]}"
  else
    "cmd_${CLI_COMMAND//[ -]/_}" "$@"
  fi
}

# Whether the running command may do <what> (default: the command) to the host (host) or on what
# the host's anfsd must see (bus): not from a job's sandbox in the user's own HOME (paths.sh's
# anfs_host_ok, anfs_bus_ok: one line on stderr, 1); its -n, which changes nothing, goes on.
# cli_dispatch calls it for a command declared --host or --bus; a command whose arguments alone
# say the act is the host's or the bus's (agm's headless session remove) calls it itself.
# Usage: cli_guard host|bus [<what>] || exit 1
cli_guard() {
  [[ -n "${ANFS_AGM_SANDBOX:-}" ]] || return 0
  ! ${CLI_OPT[dry-run]:-false} || return 0
  declare -F anfs_host_ok >/dev/null || source "$_CLI_LIB/paths.sh"
  case "$1" in
    host) anfs_host_ok "${2:-$CLI_TOOL $CLI_COMMAND}" ;;
    bus) anfs_bus_ok "${2:-$CLI_TOOL $CLI_COMMAND}" ;;
    *) echo "$CLI_TOOL: cli_guard: host or bus, not '$1'" >&2; return 1 ;;
  esac
}

# --json is a program's answer: nobody is there to be asked (units/cli/09). A command that would
# ask, given --json, exits 77 (needs a terminal), as it does with no terminal. Usage:
# _cli_json_asks "<what would be asked>"
_cli_json_on() { case "${ANFS_JSON:-}" in ""|0|false|no|off) return 1 ;; *) return 0 ;; esac; }
_cli_json_asks() {
  _cli_json_on || return 0
  echo "$CLI_TOOL: $1; --json asks nothing: pass -y, or run it at a terminal without --json" >&2
  exit "$CLI_EX_TERMINAL"
}

# Ask before something that cannot be undone, the same way in every tool. True at once with
# -y/--yes (CLI_OPT[yes]). Without a terminal there is nobody to ask: it says what would have
# happened and to pass -y, and exits 77 (CLI_EX_TERMINAL). Anything but a y exits 1, with
# "nothing done".
# Usage: anfs_confirm "<what this does>" "<the question>"
anfs_confirm() {
  local answer
  ! ${CLI_OPT[yes]:-false} || return 0
  if [[ ! -t 0 ]] && ! _cli_gum; then
    echo "$CLI_TOOL: $1; pass -y to confirm without a terminal" >&2
    exit "$CLI_EX_TERMINAL"
  fi
  _cli_json_asks "$1"
  if _cli_gum; then
    anfs_prompt confirm "$2" no
    answer="$REPLY"
  else
    read -r -p "$2 [y/N] " answer
  fi
  [[ "$answer" == [yY]* ]] && return 0
  echo "$CLI_TOOL: nothing done" >&2
  exit 1
}

# Ask for a line of text; the answer is left in REPLY. Enter takes the default, and with
# -y/--yes a default is taken unasked. Without a terminal there is nobody to ask: that is
# refused as a usage error naming <what>, the option that gives the answer.
# Usage: anfs_ask "<what>" "<the question>" [default]
anfs_ask() {
  local what="$1" question="$2" default="${3:-}"
  REPLY="$default"
  if ${CLI_OPT[yes]:-false} && [[ -n "$default" ]]; then return 0; fi
  ${CLI_OPT[yes]:-false} || [[ ! -t 0 ]] || _cli_json_asks "$question needs an answer (or pass $what)"
  if [[ ! -t 0 ]] || { ${CLI_OPT[yes]:-false} && _cli_json_on; }; then
    echo "$CLI_TOOL: $question needs an answer; pass $what" >&2
    exit "$CLI_EX_USAGE"
  fi
  if _cli_gum; then
    anfs_prompt input "$question" "$default"
  else
    read -r -p "$question${default:+ [$default]}: " REPLY
  fi
  [[ -n "$REPLY" ]] || REPLY="$default"
  [[ -n "$REPLY" ]] && return 0
  echo "$CLI_TOOL: nothing done" >&2
  exit 1
}

# Ask for one of several; the choice (its first word, before any ": description") is left in
# REPLY. The first option is the default: Enter takes it, and so does -y/--yes. Without a
# terminal and without -y it is refused as a usage error naming <what>, like anfs_ask. The plain
# list takes the option's number, its value, or the start of one value; gum's is a picker (past
# CLI_GUM_CHOOSE_MAX choices, one you type to narrow).
# Usage: anfs_choose "<what>" "<the question>" "<option>[: <description>]"...
anfs_choose() {
  local what="$1" question="$2" answer i hit=0 o
  shift 2
  REPLY="${1%%: *}"
  ! ${CLI_OPT[yes]:-false} || return 0
  ! _cli_terminal || _cli_json_asks "$question needs an answer (or pass $what)"
  if ! _cli_terminal; then
    echo "$CLI_TOOL: $question needs an answer; pass $what" >&2
    exit "$CLI_EX_USAGE"
  fi
  if _cli_gum; then
    anfs_prompt select "$question" "${1%%: *}" "$@"
    return 0
  fi
  echo "$question" >&2
  for ((i = 1; i <= $#; i++)); do
    printf '  %d) %s\n' "$i" "${!i}" >&2
  done
  printf 'Choice [1]: ' >&2
  IFS= read -r answer || true
  answer="${answer#"${answer%%[![:space:]]*}"}"
  answer="${answer%"${answer##*[![:space:]]}"}"
  [[ -n "$answer" ]] || answer=1
  if [[ "$answer" =~ ^[0-9]+$ ]] && (( answer >= 1 && answer <= $# )); then
    REPLY="${!answer%%: *}"
    return 0
  fi
  # A value, or the start of exactly one
  for o in "$@"; do
    o="${o%%: *}"
    [[ "$o" == "$answer" ]] && { REPLY="$o"; return 0; }
    [[ "$o" != "$answer"* ]] || { hit=$((hit + 1)); REPLY="$o"; }
  done
  (( hit == 1 )) && return 0
  echo "$CLI_TOOL: '$answer' is not one of 1-$#$( (( hit > 1 )) && echo ": it starts more than one"); nothing done" >&2
  exit 1
}

# Ask one question of a person, the same way in every tool; the answer is left in REPLY. The
# caller has made sure someone is there (_cli_terminal); this only asks.
#   type     input (a line), secret (a line, not shown), confirm (REPLY yes|no), select (one of the choices, or a value typed
#            in its place: the caller checks it), multi (any of them; REPLY one per line)
#   question one line; a second line (after a newline) is its help, why it is asked, shown under it
#   default  the answer Enter takes: a value; confirm's yes|no; multi's values, space-separated
#   choice   "value", "value<TAB>description", "value: description" (the value shown, then the
#            description), or "value<TAB>label<TAB>help" (a named choice: the label shown and the
#            help after it, never the value, which is still the answer)
# End of input is "nothing done", exit 1.
# Usage: anfs_prompt <type> "<question>[\n<help>]" "<default>" [choice...]
anfs_prompt() {
  local type="$1" question="$2" default="${3:-}" help="" line i hint w lead=""
  local -a values=() labels=() named=() picked=()
  shift 3 2>/dev/null || shift $#
  _cli_json_asks "${question%%$'\n'*} needs an answer"
  if [[ "$question" == *$'\n'* ]]; then
    help="${question#*$'\n'}" question="${question%%$'\n'*}"
    # wrapped to the width of a terminal's 80 columns, each line indented under the question
    help=$(printf '%s\n' "$help" | fold -s -w 76 | sed 's/ *$//; s/^/  /')
  fi
  if _cli_gum; then
    _cli_gum_prompt "$type" "$question${help:+$'\n'$help}" "$default" "$@"
    return
  fi
  _cli_choices_parse "$@"
  if [[ -n "$help" ]]; then
    # the question on its own line, why under it; the prompt line says only what to type
    anfs_paint 2 dim "$help"
    printf '%s\n%s\n' "$question" "$REPLY" >&2
    lead="  "
  fi
  case "$type" in
    confirm)
      [[ "$default" == no ]] && hint="y/N" || hint="Y/n"
      if [[ -n "$help" ]]; then printf '%sYes or no [%s]: ' "$lead" "$hint" >&2
      else printf '%s [%s]: ' "$question" "$hint" >&2
      fi
      _cli_prompt_read || return
      case "$REPLY" in
        [yY]*) REPLY=yes ;;
        [nN]*) REPLY=no ;;
        *) [[ "$default" == no ]] && REPLY=no || REPLY=yes ;;
      esac
      ;;
    select|multi)
      [[ -n "$help" ]] || printf '%s\n' "$question" >&2
      hint=""
      for i in "${!values[@]}"; do
        if [[ -n "${named[$i]}" ]]; then
          printf '  %d) %s%s\n' "$((i + 1))" "${labels[$i]}" "${_CLI_HELPS[$i]:+ — ${_CLI_HELPS[$i]}}" >&2
        else
          printf '  %d) %-20s %s\n' "$((i + 1))" "${values[$i]}" "${labels[$i]}" >&2
        fi
        [[ "$type" != select || "${values[$i]}" != "$default" ]] || hint=$((i + 1))
      done
      if [[ "$type" == select ]]; then
        printf '%sChoice%s: ' "$lead" "${default:+ [${hint:-$default}]}" >&2
        _cli_prompt_read || return
        [[ -n "$REPLY" ]] || { REPLY="$default"; return 0; }
        if [[ "$REPLY" =~ ^[0-9]+$ ]] && (( REPLY >= 1 && REPLY <= ${#values[@]} )); then
          REPLY="${values[$((REPLY - 1))]}"
        fi
        return 0
      fi
      if [[ -n "$help" ]]; then
        printf '%sPick any, by number, with spaces between (Enter: %s): ' "$lead" "$(_cli_choices_shown "$default")" >&2
      else
        printf 'Which? (numbers or names; Enter: %s; - for none): ' "${default:-none}" >&2
      fi
      _cli_prompt_read || return
      [[ -n "$REPLY" ]] || REPLY="$default"
      [[ "$REPLY" != - ]] || REPLY=""
      for w in ${REPLY//,/ }; do
        if [[ "$w" =~ ^[0-9]+$ ]] && (( w >= 1 && w <= ${#values[@]} )); then w="${values[$((w - 1))]}"; fi
        [[ " ${picked[*]-} " == *" $w "* ]] || picked+=("$w")
      done
      REPLY=""
      [[ ${#picked[@]} -eq 0 ]] || REPLY=$(printf '%s\n' "${picked[@]}")
      ;;
    secret)
      if [[ -n "$help" ]]; then printf '%sAnswer (hidden): ' "$lead" >&2
      else printf '%s (hidden): ' "$question" >&2
      fi
      if ! IFS= read -rs REPLY; then
        printf '\n%s: nothing done\n' "$CLI_TOOL" >&2
        exit 1
      fi
      printf '\n' >&2
      ;;
    *)
      if [[ -n "$help" ]]; then printf '%sAnswer%s: ' "$lead" "${default:+ [$default]}" >&2
      else printf '%s%s: ' "$question" "${default:+ [$default]}" >&2
      fi
      _cli_prompt_read || return
      [[ -n "$REPLY" ]] || REPLY="$default"
      ;;
  esac
  return 0
}

# anfs_prompt's choices into the caller's values, labels and named arrays (a named choice:
# "value<TAB>label<TAB>help", its help in _CLI_HELPS); a legacy one's description is its label
_cli_choices_parse() {
  local line rest
  _CLI_HELPS=()
  for line in "$@"; do
    if [[ "$line" == *$'\t'*$'\t'* ]]; then
      rest="${line#*$'\t'}"
      values+=("${line%%$'\t'*}") labels+=("${rest%%$'\t'*}") named+=(1) _CLI_HELPS+=("${rest#*$'\t'}")
      [[ -n "${labels[-1]}" && "${labels[-1]}" != - ]] || labels[-1]="${values[-1]}"
    elif [[ "$line" == *$'\t'* ]]; then values+=("${line%%$'\t'*}") labels+=("${line#*$'\t'}") named+=("") _CLI_HELPS+=("")
    elif [[ "$line" == *": "* ]]; then values+=("${line%%: *}") labels+=("${line#*: }") named+=("") _CLI_HELPS+=("")
    else values+=("$line") labels+=("") named+=("") _CLI_HELPS+=("")
    fi
  done
}

# The values <default> (space-separated) as they are shown: a named choice's label, else the value
_cli_choices_shown() {
  local w i out=""
  for w in $1; do
    for i in "${!values[@]}"; do
      [[ "${values[$i]}" == "$w" && -n "${named[$i]}" ]] && { w="${labels[$i]}"; break; }
    done
    out+="${out:+, }$w"
  done
  printf '%s\n' "${out:-none}"
}

# True when a question is asked with gum (Charm's: anfs/core declares it, brew: [gum]): gum is on
# PATH and a person is at a terminal (stdin and stderr). Otherwise the plain prompts, which a test
# drives by piping the answers in (_ANFS_TEST_TERMINAL=1); _ANFS_TEST_GUM=1 lets a test's stubbed
# gum be used with them.
_cli_gum() {
  command -v gum >/dev/null 2>&1 || return 1
  [[ -t 0 && -t 2 ]] || [[ "${_ANFS_TEST_TERMINAL:-}" == 1 && "${_ANFS_TEST_GUM:-}" == 1 ]]
}

# The longest list gum choose shows; a longer one is gum filter (type to narrow; gum choose
# cannot). Kept short: a person picking among more than a handful would rather type
CLI_GUM_CHOOSE_MAX=5

# anfs_prompt with gum: input (--password for a secret), confirm, choose (--no-limit for multi),
# filter for a long list. A choice shows as "value  description", a named one as "label — help",
# and its value is the answer. The question's help is the header's second line. Escape or Ctrl-C
# is "nothing done", exit 1.
_cli_gum_prompt() {
  local type="$1" question="$2" default="${3:-}" line out rc=0 w i
  local -a items=() sel=() args=() values=() labels=() named=()
  local -A value_of=()
  shift 3 2>/dev/null || shift $#
  _cli_choices_parse "$@"
  for i in "${!values[@]}"; do
    if [[ -n "${named[$i]}" ]]; then line="${labels[$i]}${_CLI_HELPS[$i]:+ — ${_CLI_HELPS[$i]}}"
    elif [[ -n "${labels[$i]}" ]]; then line="${values[$i]}  ${labels[$i]}"
    else line="${values[$i]}"
    fi
    # gum's --selected is a comma list: no commas in what is shown
    line="${line//,/;}"
    items+=("$line")
    value_of[$line]="${values[$i]}"
  done
  case "$type" in
    confirm)
      [[ "$default" == no ]] && args=(--default=false) || args=(--default=true)
      gum confirm "${args[@]}" "$question" || rc=$?
      case "$rc" in 0) REPLY=yes ;; 1) REPLY=no ;; *) _cli_gum_abort ;; esac
      return 0
      ;;
    secret)
      out=$(gum input --password --header "$question") || _cli_gum_abort
      REPLY="$out"
      return 0
      ;;
    select|multi)
      for i in "${!values[@]}"; do
        for w in ${default//,/ }; do
          [[ "${values[$i]}" != "$w" ]] || sel+=("${items[$i]}")
        done
      done
      [[ "$type" != multi ]] || args+=(--no-limit)
      if (( ${#items[@]} > CLI_GUM_CHOOSE_MAX )); then
        out=$(printf '%s\n' "${items[@]}" | gum filter "${args[@]}" --header "$question") || _cli_gum_abort
      else
        [[ ${#sel[@]} -eq 0 ]] || args+=(--selected "$(IFS=,; echo "${sel[*]}")")
        out=$(gum choose "${args[@]}" --header "$question" "${items[@]}") || _cli_gum_abort
      fi
      REPLY=""
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        if [[ -n "${value_of[$line]+set}" ]]; then line="${value_of[$line]}"
        else line="${line%%  *}"
        fi
        REPLY+="${REPLY:+$'\n'}$line"
      done <<< "$out"
      return 0
      ;;
    *)
      out=$(gum input --header "$question" --value "$default") || _cli_gum_abort
      REPLY="${out:-$default}"
      return 0
      ;;
  esac
}

_cli_gum_abort() {
  echo "$CLI_TOOL: nothing done" >&2
  exit 1
}

# A line of an answer into REPLY; end of input is "nothing done", exit 1
_cli_prompt_read() {
  if ! IFS= read -r REPLY; then
    printf '\n%s: nothing done\n' "$CLI_TOOL" >&2
    exit 1
  fi
}

# The tool's version, into CLI_VERSION, when the tool did not set one: its package's, from the
# package.yml three directories above the script (<package>/home/.local/bin/<tool>). That file is
# what the push hook bumps, so there is no second number to keep in step. The installed anfs's own
# commands (<prefix>/bin beside <prefix>/lib/anfs: core's distro/) are the release's: core's own
# <prefix>/lib/anfs/VERSION, the same path in a checkout (distro/lib/anfs/VERSION, core's
# version_file: vrm sets it with the release resource) as in an install (the formula's).
cli_package_version() {
  local path="${BASH_SOURCE[-1]}" dir line pkg_dir
  while [[ -L "$path" ]]; do
    dir=$(cd -P -- "$(dirname -- "$path")" && pwd)
    path=$(readlink -- "$path")
    [[ "$path" == /* ]] || path="$dir/$path"
  done
  dir=$(cd -P -- "$(dirname -- "$path")/.." 2>/dev/null && pwd) || return 0
  if [[ -d "$dir/lib/anfs" && ! -f "$dir/../../package.yml" ]]; then
    [[ ! -f "$dir/lib/anfs/VERSION" ]] || IFS= read -r CLI_VERSION < "$dir/lib/anfs/VERSION" || true
    return 0
  fi
  # the tool's own package (its own manifest: no other tool's records)
  pkg_dir=$(cd -P -- "$dir/../.." 2>/dev/null && pwd) || return 0
  [[ -f "$pkg_dir/package.yml" ]] || return 0
  while IFS= read -r line; do
    case "$line" in
      version:*)
        line="${line#version:}"
        CLI_VERSION="${line//[ \"\']/}"
        ;;
      description:*)
        line="${line#description:}" line="${line# }"
        [[ "$line" != [\"\']*[\"\'] ]] || line="${line:1:${#line}-2}"
        _CLI_PKG_DESCRIPTION="$line"
        ;;
    esac
  done < "$pkg_dir/package.yml"
}

# --- Help ----------------------------------------------------------------------------------

# True when <name> is listed under <scope> ("" or a group: its sub-commands, grandchildren too)
# in <section> ("": none)
_cli_in_section() {
  if [[ -n "$2" ]]; then
    [[ "$1" == "$2 "* && "${1#"$2 "}" != *" "* ]] || return 1
  else
    [[ "$1" != *" "* ]] || return 1
  fi
  [[ "${CLI_SECTION[$1]:-}" == "$3" ]]
}

# The whole help: bare, -h or --help (_CLI_HELP_LEVEL)
cli_help() { _cli_s_top; }

# One command's help, or a group's
cli_help_command() { _cli_s_command "$1"; }

# The list flags of a --table command, for help: labels ([PATTERN]…) in _CL_LABELS, their help in _CL_HELPS; the rule of a VALUE in _CL_MORE
_cli_list_help() {
  local name="$1" first="${CLI_TABLE_KEYS[$1]%% *}"
  _cli_table_keys "$name"
  _CL_LABELS=() _CL_HELPS=()
  if [[ -n "${CLI_TABLE_PATTERNS[$name]:-}" ]]; then
    _CL_LABELS+=("[PATTERN]…")
    _CL_HELPS+=("Only rows whose ${first%\[\]} matches one of these globs (node*)")
  fi
  # a key named limit, after or offset has no filter flag: the page's flags are those
  REPLY=", $REPLY, " REPLY="${REPLY//, limit, /, }" REPLY="${REPLY//, after, /, }" REPLY="${REPLY//, offset, /, }"
  REPLY="${REPLY#, }" REPLY="${REPLY%, }"
  _CL_LABELS+=("--<key>=<VALUE>")
  _CL_HELPS+=("Only rows whose <key> matches: $REPLY")
  _CL_LABELS+=("--sort=<KEYS>")
  _CL_HELPS+=("Sort by these keys, comma-separated (-key: descending)")
  _CL_LABELS+=("--columns=<KEYS>")
  _CL_HELPS+=("Only these columns, in this order")
  _CL_LABELS+=("--limit=<N>")
  _CL_HELPS+=("At most N rows; next: --after=<CURSOR>|--offset=<N>")
  _CL_MORE="VALUE: a comma list of globs, any of them; flags AND,
case-insensitive; a list key's items each."
}

# --- Help in sections --------------------------------------------------------------------

# The colours, empty when off: headings, names (flags, commands), placeholders, code, quiet
_cli_s_colors() {
  _CS_H="" _CS_N="" _CS_P="" _CS_C="" _CS_Q="" _CS_0=""
  if declare -F anfs_color_on >/dev/null; then anfs_color_on 1 || return 0
  else [[ -z "${NO_COLOR+x}" && -t 1 ]] || return 0
  fi
  _CS_H=$'\033[1;33m' _CS_N=$'\033[33m' _CS_P=$'\033[35m' _CS_C=$'\033[36m' _CS_Q=$'\033[2m'
  _CS_0=$'\033[0m'
}

# The width to wrap at: the terminal's, between 60 and 100 (80 when unknown: piped help fits 80)
_cli_s_width() {
  local w="${COLUMNS:-}"
  [[ "$w" =~ ^[0-9]+$ ]] || { [[ ! -t 1 ]] || w=$(tput cols 2>/dev/null); } || w=""
  [[ "$w" =~ ^[0-9]+$ && "$w" -gt 0 ]] || w=80
  (( w >= 60 )) || w=60
  (( w <= 100 )) || w=100
  REPLY="$w"
}

# `code` as code: coloured without its backticks, or left as written when colour is off
_cli_s_code() {
  local s="$1" out=""
  if [[ -z "$_CS_C" ]]; then REPLY="$s"; return 0; fi
  while [[ "$s" == *'`'*'`'* ]]; do
    out+="${s%%\`*}"
    s="${s#*\`}"
    out+="$_CS_C${s%%\`*}$_CS_0"
    s="${s#*\`}"
  done
  REPLY="$out$s"
}

# Print <text> wrapped to the width, each line after <indent> spaces; the first line after
# <first> spaces (default: indent), so it can follow a label. Lines run together into paragraphs,
# as a summary's details are written; a blank line ends one, and a line that starts with spaces
# is set as written (a table, an example).
_cli_s_wrap() {
  local text="$1" indent="$2" first="${3:-$2}" width para="" line
  _cli_s_width; width=$((REPLY - indent))
  (( width >= 30 )) || width=30
  _CS_LEAD="$first"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$line" || "$line" == " "* ]]; then
      [[ -z "$para" ]] || _cli_s_para "$para" "$indent" "$width"
      para=""
      if [[ -z "$line" ]]; then printf '\n'
      else _cli_s_code "$line"; printf '%*s%s\n' "$_CS_LEAD" "" "$REPLY"
      fi
      _CS_LEAD="$indent"
    else
      para="${para:+$para }$line"
    fi
  done <<< "$text"
  [[ -z "$para" ]] || _cli_s_para "$para" "$indent" "$width"
}

# One paragraph, filled to <width>, after _CS_LEAD spaces, then <indent>
_cli_s_para() {
  local line="" word
  local -a words=()
  read -ra words <<< "$1"
  for word in "${words[@]}"; do
    if [[ -n "$line" ]] && (( ${#line} + 1 + ${#word} > $3 )); then
      _cli_s_code "$line"; printf '%*s%s\n' "$_CS_LEAD" "" "$REPLY"; _CS_LEAD="$2"; line="$word"
    else
      line="${line:+$line }$word"
    fi
  done
  [[ -z "$line" ]] || { _cli_s_code "$line"; printf '%*s%s\n' "$_CS_LEAD" "" "$REPLY"; _CS_LEAD="$2"; }
}

# A heading
_cli_s_head() { printf '\n%s%s:%s\n' "$_CS_H" "$1" "$_CS_0"; }

# Rows of <label><US><plain label length><US><help>: labels in a column (at most 30 wide), help
# wrapped beside them; in the short help, each help's first line only
_cli_s_rows() {
  local row label len help width="${_CS_WIDTH:-0}" col
  local -a rows=("$@")
  if [[ -z "${_CS_WIDTH:-}" ]]; then _cli_s_width_of "${rows[@]}"; width="$REPLY"; fi
  col=$((2 + width + 2))
  for row in "${rows[@]}"; do
    IFS="$_CLI_US" read -r label len help <<< "$row"
    help="${row#*"$_CLI_US"*"$_CLI_US"}"
    $_CLI_HELP_LONG || help="${help%%$'\n'*}"
    if (( len > width )); then
      printf '  %s\n' "$label"
      [[ -z "$help" ]] || _cli_s_wrap "$help" "$col"
    elif [[ -z "$help" ]]; then
      printf '  %s\n' "$label"
    else
      printf '  %s%*s' "$label" $((width - len + 2)) ""
      _cli_s_wrap "$help" "$col" 0
    fi
  done
}

# The label column's width for <rows>: the widest label, at most 30
_cli_s_width_of() {
  local row label len help width=0
  for row in "$@"; do
    IFS="$_CLI_US" read -r label len help <<< "$row"
    if (( len <= 30 && len > width )); then width=$len; fi
  done
  REPLY="$width"
}

# A placeholder: device -> <DEVICE>, [host] -> [HOST], device... -> <DEVICE>...
_cli_s_ph() {
  local spec="$1" word
  if [[ "$spec" == "["*"]" ]]; then
    word="${spec#[}"; word="${word%]}"
    REPLY="[${word^^}]"
  else
    word="${spec%...}"
    REPLY="<${word^^}>"
    [[ "$spec" != *... ]] || REPLY+="..."
  fi
  REPLY="${REPLY//.../…}"
}

# The summary and, in the long help, the details; <name>'s
_cli_s_summary() {
  local i summary first details=""
  for i in "${!CLI_NAMES[@]}"; do
    [[ "${CLI_NAMES[$i]}" == "$1" ]] || continue
    summary="${CLI_SUMMARIES[$i]}"
  done
  first="${summary%%$'\n'*}"
  [[ "$summary" != *$'\n\n'* ]] || details="${summary#*$'\n\n'}"
  [[ -z "$first" ]] || _cli_s_wrap "$first" 0
  if [[ -n "$details" ]]; then
    if $_CLI_HELP_LONG; then printf '\n'; _cli_s_wrap "$details" 0
    else _CS_MORE=true
    fi
  fi
}

# The flags every tool takes, as rows; -y only when <name> does not declare it, -h last
_cli_s_globals() {
  local name="$1" more="Print help"
  local -a rows=()
  rows+=("$_CS_N-d$_CS_0, $_CS_N--debug$_CS_0${_CLI_US}11${_CLI_US}Show debug output (always written to the log: \`anfs logs\`)")
  rows+=("$_CS_N-v$_CS_0, $_CS_N--verbose$_CS_0${_CLI_US}13${_CLI_US}Show what the tool runs, as it runs (else: in the run's log)")
  rows+=("$_CS_N-q$_CS_0, $_CS_N--quiet$_CS_0${_CLI_US}11${_CLI_US}Only errors, warnings and data: no progress, summary or next:")
  rows+=("    $_CS_N--color$_CS_0 $_CS_P<WHEN>$_CS_0${_CLI_US}18${_CLI_US}auto (a terminal), always or never; beats NO_COLOR, CLICOLOR_FORCE")
  # one row for both (the help's line limits): --time is its own flag
  rows+=("    $_CS_N--trace$_CS_0/$_CS_N--time$_CS_0${_CLI_US}18${_CLI_US}Trace what it runs / time each step (ms)")
  rows+=("    $_CS_N--json$_CS_0${_CLI_US}10${_CLI_US}Lists as JSON")
  rows+=("$_CS_N-i$_CS_0, $_CS_N--interactive$_CS_0${_CLI_US}17${_CLI_US}Ask for what is not given")
  [[ -n "$name" && $'\n'"${CLI_OPTSPEC[$name]:-}" == *$'\n'-y"$_CLI_US"* ]] ||
    rows+=("$_CS_N-y$_CS_0, $_CS_N--yes$_CS_0${_CLI_US}9${_CLI_US}Do not ask")
  [[ -n "$name" ]] || rows+=("    $_CS_N--version$_CS_0${_CLI_US}13${_CLI_US}Print the version")
  ! ${_CS_MORE:-false} || more="Print help (more with \`--help\`)"
  rows+=("$_CS_N-h$_CS_0, $_CS_N--help$_CS_0${_CLI_US}10${_CLI_US}$more")
  _CS_GROWS=("${rows[@]}")
}

# The commands under <prefix> ("": the top level, of <section> only), as rows
_cli_s_commands() {
  local scope="${1:-}" section="${2:-}" prefix="${1:+$1 }" i name leaf aliases label step=0
  _CS_ROWS=()
  for i in "${!CLI_NAMES[@]}"; do
    name="${CLI_NAMES[$i]}"
    _cli_in_section "$name" "$scope" "$section" || continue
    leaf="${name#"$prefix"}"
    aliases="${CLI_ALIAS_LIST[$name]:-}"
    label="$leaf${aliases:+, ${aliases// /, }}"
    if [[ -n "${CLI_SECTION_STEPS[$scope$_CLI_US$section]:-}" ]]; then
      step=$((step + 1)) label="$step. $label"
    fi
    _CS_ROWS+=("$_CS_N$label$_CS_0$_CLI_US${#label}$_CLI_US${CLI_SUMMARIES[$i]%%$'\n'*}")
  done
}

# <scope>'s commands ("" or a group): the ones in no section under Commands, then each section
# under its title. Their width goes into the column with the rows already in _CS_ALL (the
# global flags), so every section lines up.
_cli_s_scope() {
  local scope="$1" s
  _cli_sections_of "$scope"
  local -a secs=("" "${_CLI_SECS[@]}")
  for s in "${secs[@]}"; do
    _cli_s_commands "$scope" "$s"
    _CS_ALL+=("${_CS_ROWS[@]}")
  done
  _cli_s_width_of "${_CS_ALL[@]}"; _CS_WIDTH="$REPLY"
  for s in "${secs[@]}"; do
    _cli_s_commands "$scope" "$s"
    [[ ${#_CS_ROWS[@]} -eq 0 ]] || { _cli_s_head "${s:-Commands}"; _cli_s_rows "${_CS_ROWS[@]}"; }
  done
}

# The global flags in one line, for the short helps: where they are in full in <where>
_cli_s_globals_line() {
  local flags="-d -v -q -y -i --json --color --trace${2:+ --version}" line
  line="Global flags: $flags ($1)"
  _cli_s_width
  if (( ${#line} <= REPLY )); then
    printf '\n%sGlobal flags:%s %s %s(%s)%s\n' "$_CS_H" "$_CS_0" "$flags" "$_CS_Q" "$1" "$_CS_0"
  else
    # a long command's pointer goes on its own line, so the help keeps to the width (06's H2)
    printf '\n%sGlobal flags:%s %s\n  %s(%s)%s\n' "$_CS_H" "$_CS_0" "$flags" "$_CS_Q" "$1" "$_CS_0"
  fi
}

# The description, from CLI_DESCRIPTION or the package.yml's description:, in REPLY
_cli_description() {
  REPLY="${CLI_DESCRIPTION:-}"
  [[ -z "$REPLY" ]] || return 0
  if [[ -z "${_CLI_PKG_DESCRIPTION+x}" ]]; then
    local v="$CLI_VERSION"
    _CLI_PKG_DESCRIPTION=""
    cli_package_version
    CLI_VERSION="${v:-$CLI_VERSION}"
  fi
  REPLY="$_CLI_PKG_DESCRIPTION"
}

# The tool's help, at _CLI_HELP_LEVEL: bare, short (-h) or long (--help)
_cli_s_top() {
  _cli_s_colors
  case "$_CLI_HELP_LEVEL" in
    bare) _cli_s_bare; return 0 ;;
    long) _cli_description; [[ -z "$REPLY" ]] || { _cli_s_wrap "$REPLY" 0; printf '\n'; } ;;
  esac
  printf '%sUsage:%s %s %s[FLAGS]%s %s<COMMAND>%s\n' "$_CS_H" "$_CS_0" "$CLI_TOOL" \
    "$_CS_P" "$_CS_0" "$_CS_P" "$_CS_0"
  _cli_s_globals ""
  if [[ "$_CLI_HELP_LEVEL" == long ]]; then _CS_ALL=("${_CS_GROWS[@]}"); else _CS_ALL=(); fi
  _cli_s_scope ""
  if [[ "$_CLI_HELP_LEVEL" == long ]]; then
    _cli_s_head "Global flags"
    _cli_s_rows "${_CS_GROWS[@]}"
    _CS_WIDTH=""
    _cli_s_topics
    if declare -F cli_help_epilogue >/dev/null; then
      printf '\n'
      cli_help_epilogue
    fi
  else
    _CS_WIDTH=""
    _cli_s_globals_line "$CLI_TOOL --help" version
    [[ ${#CLI_TOPICS[@]} -eq 0 ]] || printf '%sTopics:%s %s help topics\n' "$_CS_H" "$_CS_0" "$CLI_TOOL"
  fi
  printf '\n%sA command'"'"'s help: %s <command> -h%s\n' "$_CS_Q" "$CLI_TOOL" "$_CS_0"
}

# The topics, as rows under Topics (the long help)
_cli_s_topics() {
  [[ ${#CLI_TOPICS[@]} -gt 0 ]] || return 0
  local t
  local -a rows=()
  for t in "${CLI_TOPICS[@]}"; do
    rows+=("$_CS_N$t$_CS_0$_CLI_US${#t}$_CLI_US${CLI_TOPIC_SUMMARY[$t]}")
  done
  _cli_s_head "Topics ($CLI_TOOL help <topic>)"
  _cli_s_rows "${rows[@]}"
}

# The bare help (06's H1, H6): the description's first line, usage, the common commands (or every
# name, packed), and where the rest is. At most 15 lines.
_cli_s_bare() {
  local desc name i n=0 line="" width
  local -a rows=()
  _cli_description; desc="${REPLY%%$'\n'*}"
  if [[ -n "$desc" ]]; then
    _cli_s_wrap "$CLI_TOOL — $desc" 0
    printf '\n'
  fi
  printf '%sUsage:%s %s %s<COMMAND>%s %s[FLAGS]%s\n\n' "$_CS_H" "$_CS_0" "$CLI_TOOL" \
    "$_CS_P" "$_CS_0" "$_CS_P" "$_CS_0"
  for name in "${CLI_NAMES[@]}"; do [[ "$name" == *" "* ]] || n=$((n + 1)); done
  if [[ -n "$CLI_COMMON" ]]; then
    for name in $CLI_COMMON; do
      for i in "${!CLI_NAMES[@]}"; do
        [[ "${CLI_NAMES[$i]}" == "$name" ]] || continue
        rows+=("$_CS_N$name$_CS_0$_CLI_US${#name}$_CLI_US${CLI_SUMMARIES[$i]%%$'\n'*}")
      done
    done
    _CS_WIDTH="" _CLI_HELP_LONG=false
    _cli_s_rows "${rows[@]}"
  else
    _cli_s_width; width=$((REPLY - 2))
    for name in "${CLI_NAMES[@]}"; do
      [[ "$name" != *" "* ]] || continue
      if [[ -n "$line" ]] && (( ${#line} + 2 + ${#name} > width )); then
        printf '  %s\n' "$line"; line=""
      fi
      line="${line:+$line  }$name"
    done
    [[ -z "$line" ]] || printf '  %s\n' "$line"
  fi
  local foot topics=""
  if [[ -n "$CLI_COMMON" ]]; then foot="All $n commands: $CLI_TOOL -h"
  else foot="Each in a line: $CLI_TOOL -h"
  fi
  foot+=" · everything: $CLI_TOOL --help"
  [[ ${#CLI_TOPICS[@]} -eq 0 ]] || topics="topics: $CLI_TOOL help topics"
  # one line when it fits 80 (a long tool name: the topics on a line of their own)
  if [[ -n "$topics" ]] && (( ${#foot} + 3 + ${#topics} <= 80 )); then foot+=" · $topics" topics=""; fi
  printf '\n%s%s%s\n' "$_CS_Q" "$foot" "$_CS_0"
  [[ -z "$topics" ]] || printf '%s%s%s\n' "$_CS_Q" "${topics^}" "$_CS_0"
}

# One command's help, or a group's
_cli_s_command() {
  local name="$1" short long kind help label plain spec ahelp line cmd note ph
  local -a rows=() arows=()
  _CS_MORE=false
  _cli_s_colors
  _cli_s_summary "$name"
  printf '\n%sUsage:%s %s %s' "$_CS_H" "$_CS_0" "$CLI_TOOL" "$name"
  if [[ "${CLI_KIND[$name]:-}" == group ]]; then
    printf ' %s<COMMAND>%s\n' "$_CS_P" "$_CS_0"
    _cli_s_globals "$name"
    if $_CLI_HELP_LONG; then _CS_ALL=("${_CS_GROWS[@]}"); else _CS_ALL=(); fi
    _cli_s_scope "$name"
    if [[ -n "${CLI_GROUP_DEFAULT_ARGS[$name]:-}" && -n "${CLI_GROUP_DEFAULT[$name]:-}" ]]; then
      printf '\nArguments and flags with no command go to %s %s.\n' "$name" "${CLI_GROUP_DEFAULT[$name]}"
    elif [[ -n "${CLI_GROUP_DEFAULT[$name]:-}" ]]; then
      printf '\nFlags with no command go to %s %s.\n' "$name" "${CLI_GROUP_DEFAULT[$name]}"
    fi
    if $_CLI_HELP_LONG; then
      _cli_s_head "Global flags"
      _cli_s_rows "${_CS_GROWS[@]}"
    else
      _cli_s_globals_line "$CLI_TOOL --help"
    fi
    _CS_WIDTH=""
    printf '\n%sA command'"'"'s help: %s %s <command> -h%s\n' "$_CS_Q" "$CLI_TOOL" "$name" "$_CS_0"
    return 0
  fi
  [[ -z "${CLI_OPTSPEC[$name]:-}${CLI_TABLE[$name]:-}" ]] || printf ' %s[FLAGS]%s' "$_CS_P" "$_CS_0"
  [[ -z "${CLI_PASS[$name]:-}" ]] || printf ' %s[OPTIONS]%s' "$_CS_P" "$_CS_0"
  while IFS="$_CLI_US" read -r spec ahelp; do
    [[ -n "$spec" ]] || continue
    _cli_s_ph "$spec"
    printf ' %s%s%s' "$_CS_P" "$REPLY" "$_CS_0"
    arows+=("$_CS_P$REPLY$_CS_0$_CLI_US${#REPLY}$_CLI_US$ahelp")
  done <<< "${CLI_ARGHELP[$name]:-}"
  local -a lrows=()
  if [[ -n "${CLI_TABLE[$name]:-}" ]]; then
    _cli_list_help "$name" sections
    [[ -z "${CLI_TABLE_PATTERNS[$name]:-}" ]] || printf ' %s[PATTERN]…%s' "$_CS_P" "$_CS_0"
    local i lab
    for i in "${!_CL_LABELS[@]}"; do
      lab="${_CL_LABELS[$i]}"
      ahelp="${_CL_HELPS[$i]}"
      [[ "$lab" != "--<key>"* ]] || ahelp+=$'\n\n'"$_CL_MORE"
      if [[ "$lab" == --* ]]; then
        lrows+=("    $_CS_N${lab%%=*}$_CS_0=$_CS_P${lab#*=}$_CS_0$_CLI_US$(( ${#lab} + 4 ))$_CLI_US$ahelp")
      else
        lrows+=("$_CS_P$lab$_CS_0$_CLI_US${#lab}$_CLI_US$ahelp")
      fi
    done
    _CS_MORE=true
  fi
  printf '\n'
  [[ -z "${CLI_ALIAS_LIST[$name]:-}" ]] || printf '\nShort form: %s\n' "${CLI_ALIAS_LIST[$name]// /, }"
  while IFS="$_CLI_US" read -r short long kind help; do
    [[ -n "$short$long" ]] || continue
    ph="${kind:+ <${kind^^}>}${kind:+${CLI_OPT_MANY[$name$_CLI_US${long:-$short}]:+...}}"
    if [[ -n "$short" ]]; then
      plain="$short${long:+, $long}$ph"
      label="$_CS_N$short$_CS_0${long:+, $_CS_N$long$_CS_0}"
    else
      plain="    $long$ph"
      label="    $_CS_N$long$_CS_0"
    fi
    label+="${kind:+ $_CS_P<${kind^^}>$_CS_0}${kind:+${CLI_OPT_MANY[$name$_CLI_US${long:-$short}]:+...}}"
    rows+=("$label$_CLI_US${#plain}$_CLI_US$help")
  done <<< "${CLI_OPTSPEC[$name]:-}"
  _cli_s_globals "$name"
  local -a grows=()
  ! $_CLI_HELP_LONG || grows=("${_CS_GROWS[@]}")
  local -a lw=()
  ! $_CLI_HELP_LONG || lw=("${lrows[@]}")
  _cli_s_width_of "${arows[@]}" "${rows[@]}" "${lw[@]}" "${grows[@]}"
  _CS_WIDTH="$REPLY"
  [[ ${#arows[@]} -eq 0 ]] || { _cli_s_head "Arguments"; _cli_s_rows "${arows[@]}"; }
  [[ ${#rows[@]} -eq 0 ]] || { _cli_s_head "Flags"; _cli_s_rows "${rows[@]}"; }
  # the list flags, the global flags in full and the examples are the long help's (06's H1)
  ! $_CLI_HELP_LONG || [[ ${#lrows[@]} -eq 0 ]] || { _cli_s_head "List flags"; _cli_s_rows "${lrows[@]}"; }
  if $_CLI_HELP_LONG; then
    _cli_s_head "Global flags"
    _cli_s_rows "${_CS_GROWS[@]}"
  else
    local more="$CLI_TOOL $name --help"
    ${_CS_MORE:-false} || [[ -n "${CLI_EXAMPLES[$name]:-}" ]] || more="$CLI_TOOL --help"
    _cli_s_globals_line "$more"
  fi
  _CS_WIDTH=""
  if $_CLI_HELP_LONG && [[ -n "${CLI_EXAMPLES[$name]:-}" ]]; then
    _cli_s_head "Examples"
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      cmd="$line" note=""
      [[ "$line" != *"  # "* ]] || { cmd="${line%%  # *}"; note="${line#*  # }"; }
      [[ -z "$note" ]] || { _cli_s_code "$note"; printf '  %s# %s%s\n' "$_CS_Q" "$REPLY" "$_CS_0"; }
      printf '  $ %s\n\n' "$cmd"
    done <<< "${CLI_EXAMPLES[$name]}"
  fi
}

cmd_help() {
  local rc=0 t
  [[ "$_CLI_HELP_LEVEL" != bare ]] || _CLI_HELP_LEVEL=long
  _CLI_HELP_LONG=true
  if [[ $# -eq 0 ]]; then
    _CLI_HELP_LEVEL=long
    cli_help
    return 0
  fi
  if [[ $# -eq 1 && "$1" == topics ]] && ! cli_has topics; then
    _cli_s_colors
    if [[ ${#CLI_TOPICS[@]} -eq 0 ]]; then echo "$CLI_TOOL: no help topics" >&2; return 1; fi
    _cli_s_topics
    return 0
  fi
  _cli_find "$@" || rc=$?
  if [[ -z "$_CLI_NAME" || ( $rc -eq 2 && $# -ge 2 ) ]]; then
    if [[ $# -eq 1 && -n "${CLI_TOPIC_SUMMARY[$1]:-}" ]]; then
      t="topic_${1//-/_}"
      if declare -F "$t" >/dev/null; then "$t"; return 0; fi
    fi
    echo "$CLI_TOOL: no command or topic '$*'" >&2
    if [[ ${#CLI_TOPICS[@]} -gt 0 ]]; then _cli_next "$CLI_TOOL help topics"; else _cli_next "$CLI_TOOL -h"; fi
    return "$CLI_EX_USAGE"
  fi
  cli_help_command "$_CLI_NAME"
}

# --- Completion ----------------------------------------------------------------------------
#
# Nothing about a tool's commands is written into a completion script, so none can go stale: the
# shell asks the tool on every tab press, `<tool> __complete <words...>`, the last word being the
# one typed so far. The answer is candidates, one per line, `value<TAB>description`; or the one
# line `:files` or `:dirs` to hand over to path completion.

# The candidates for one kind
_cli_candidates() {
  case "$1" in
    "") ;;
    dir)  echo ":dirs" ;;
    file|path) echo ":files" ;;
    *) ! declare -F "complete_${1//-/_}" >/dev/null || "complete_${1//-/_}" ;;
  esac
}

# The names to offer under <prefix> for the word <cur>: every command once, its aliases in its
# description. An alias is offered itself only when what is typed can be nothing else.
_cli_complete_names() {
  local prefix="${1:+$1 }" cur="$2" i name leaf summary aliases a any=false
  for i in "${!CLI_NAMES[@]}"; do
    name="${CLI_NAMES[$i]}"
    if [[ -n "$prefix" ]]; then
      [[ "$name" == "$prefix"* && "${name#"$prefix"}" != *" "* ]] || continue
    else
      [[ "$name" != *" "* ]] || continue
    fi
    leaf="${name#"$prefix"}"
    summary="${CLI_SUMMARIES[$i]%%$'\n'*}"
    aliases="${CLI_ALIAS_LIST[$name]:-}"
    [[ "$leaf" != "$cur"* ]] || any=true
    printf '%s\t%s%s\n' "$leaf" "$summary" "${aliases:+ (short form: ${aliases// /, })}"
  done
  $any && return 0
  for a in "${!CLI_ALIAS_TO[@]}"; do
    if [[ -n "$prefix" ]]; then
      [[ "$a" == "$prefix"* ]] || continue
    else
      [[ "$a" != *" "* ]] || continue
    fi
    leaf="${a#"$prefix"}"
    [[ -n "$cur" && "$leaf" == "$cur"* ]] || continue
    printf '%s\tshort form of %s\n' "$leaf" "${CLI_ALIAS_TO[$a]#"$prefix"}"
  done
}

_cli_complete() {
  local cur="" rc=0 name short long kind help spec n=0 i want=""
  local -a words=() specs=()
  CLI_COMPLETE_ARGS=()
  [[ $# -eq 0 ]] || { cur="${*: -1}"; words=("${@:1:$#-1}"); }
  # The options before the command are not the command's
  while [[ ${#words[@]} -gt 0 ]]; do
    case "${words[0]}" in -d|--debug|--trace|--time|--json) words=("${words[@]:1}") ;; *) break ;; esac
  done

  if [[ ${#words[@]} -eq 0 ]]; then
    if [[ "$cur" == -* ]]; then
      printf '%s\t%s\n' -d "Show debug output" --debug "Show debug output" --trace "Trace every command" \
        --time "Time each step and the command" \
        --json "Lists as JSON" --help "Show help"
      printf '%s\t%s\n' --version "Print the version"
    else
      _cli_complete_names "" "$cur"
    fi
    return 0
  fi

  _cli_find "${words[@]}" || rc=$?
  [[ $rc -ne 1 ]] || return 0
  name="$_CLI_NAME"
  words=("${words[@]:$_CLI_SHIFT}")
  if [[ "${CLI_KIND[$name]:-}" == group ]]; then
    # an option typed where the sub-command goes: the default's (cli_group --default)
    if [[ ${#words[@]} -eq 0 && "$cur" == -* && -n "${CLI_GROUP_DEFAULT[$name]:-}" ]]; then
      name="$name ${CLI_GROUP_DEFAULT[$name]}"
    else
      [[ ${#words[@]} -gt 0 ]] || _cli_complete_names "$name" "$cur"
      return 0
    fi
  fi
  if [[ "$name" == help ]]; then
    _cli_complete_names "${words[*]}" "$cur"
    return 0
  fi
  [[ "${CLI_KIND[$name]:-}" == cmd ]] || return 0

  # A list flag's value, typed after its = (--status=ad, --sort=name,st)
  if [[ "$cur" == --*=* ]] && _cli_opt "$name" "${cur%%=*}" && [[ -n "$_O_LIST" ]]; then
    _cli_complete_list "$name" "${cur%%=*}=" "${cur#*=}"
    return 0
  fi
  # An option's name, only once a - is typed
  if [[ "$cur" == -* ]]; then
    while IFS="$_CLI_US" read -r short long kind help; do
      [[ -z "$long" ]] || printf '%s\t%s\n' "$long" "$help"
      [[ -z "$short" ]] || printf '%s\t%s\n' "$short" "$help"
    done <<< "${CLI_OPTSPEC[$name]:-}"
    if [[ -n "${CLI_TABLE[$name]:-}" ]]; then
      local k
      for k in ${CLI_TABLE_KEYS[$name]}; do
        printf -- '--%s=\tOnly rows whose %s matches\n' "${k%\[\]}" "${k%\[\]}"
      done
      printf -- '--sort=\tSort by these keys (-key: descending)\n--columns=\tOnly these columns\n'
    fi
    return 0
  fi
  # An option's value
  if [[ ${#words[@]} -gt 0 ]] && _cli_opt "$name" "${words[-1]}" && [[ -n "$_O_KIND" ]]; then
    if [[ -n "$_O_LIST" ]]; then _cli_complete_list "$name" "" "$cur"
    else _cli_candidates "${_O_KIND,,}"
    fi
    return 0
  fi
  # An argument: which one, counting the words that are neither options nor their values
  for (( i = 0; i < ${#words[@]}; i++ )); do
    if [[ "${words[$i]}" == -?* ]]; then
      ! { _cli_opt "$name" "${words[$i]}" && [[ -n "$_O_KIND" ]]; } || i=$((i + 1))
      continue
    fi
    n=$((n + 1))
    CLI_COMPLETE_ARGS+=("${words[$i]}")
  done
  while IFS= read -r spec; do
    [[ -z "$spec" ]] || specs+=("$spec")
  done <<< "${CLI_ARGSPEC[$name]:-}"
  [[ ${#specs[@]} -gt 0 ]] || return 0
  if (( n < ${#specs[@]} )); then want="${specs[$n]}"
  elif [[ "${specs[-1]}" == *"..."* ]]; then want="${specs[-1]}"
  fi
  want="${want#[}" want="${want%]}" want="${want%...}"
  if [[ "$want" == pattern && -n "${CLI_TABLE_PATTERNS[$name]:-}" ]]; then
    _cli_list_values "$name" ""
    return 0
  fi
  _cli_candidates "$want"
}

# --- Completing a list (--table) ----------------------------------------------------------------

# The value of list flag _O_LIST of <command> being typed: <typed> after <prefix> (--status=, or
# nothing for --status <value>). What is before its last comma stays as typed.
_cli_complete_list() {
  local name="$1" prefix="$2" typed="$3" head="" k had
  [[ "$typed" != *,* ]] || head="${typed%,*},"
  # what is already in the comma list is not offered again
  had=",$head,"
  had="${had,,}"
  case "$_O_LIST" in
    sort|columns)
      for k in ${CLI_TABLE_KEYS[$name]}; do
        k="${k%\[\]}"
        [[ "$had" != *",${k,,},"* && "$had" != *",-${k,,},"* ]] || continue
        printf '%s\n' "$prefix$head$k"
        [[ "$_O_LIST" != sort ]] || printf '%s\n' "$prefix$head-$k"
      done
      ;;
    filter)
      while IFS= read -r k; do
        [[ -n "$k" && "$had" != *",${k,,},"* ]] || continue
        printf '%s\n' "$prefix$head$k"
      done < <(_cli_list_values "$name" "$_O_KEY")
      ;;
  esac
}

# The cache of <command>'s rows (LISTS, above), into REPLY. Returns 1 when there is none to use:
# under bats, one outside the test's own directories (a test never reads or writes a person's).
cli_list_cache() {
  local dir="${XDG_CACHE_HOME:-$HOME/.cache}/anfs/lists/${CLI_TOOL// /_}"
  REPLY="$dir/${1// /_}.tsv"
  [[ -z "${BATS_TEST_TMPDIR:-}" ]] && return 0
  [[ "$REPLY" == "${BATS_RUN_TMPDIR:-${BATS_TEST_TMPDIR%/*}}"/* || "$REPLY" == "$BATS_TEST_TMPDIR"/* ]]
}

# The distinct values of <key> in <command>'s rows (a list key's items), one per line, the first
# spelling of each when they differ in case only; with no key
# the first column's, and what follows the source of each (anfs/debian-13: debian-13 too). The
# rows are the cache's; one missing or older than 5 minutes is filled first by running the
# command, when it is named list (at most 2 s).
_cli_list_values() {
  local name="$1" key="${2:-}" f k i=-1 n=0 row v
  local -a ks=() rows=() fields=() items=()
  local -A seen=()
  cli_list_cache "$name" || return 0
  f="$REPLY"
  if [[ ! -f "$f" || -z "$(find "$f" -mmin -5 2>/dev/null)" ]] && [[ "${name##* }" == list ]]; then
    _cli_list_refresh "$name"
  fi
  [[ -f "$f" ]] || return 0
  read -ra ks <<< "${CLI_TABLE_KEYS[$name]}"
  if [[ -z "$key" ]]; then i=0
  else
    for k in "${ks[@]}"; do
      [[ "${k%\[\]}" != "$key" ]] || { i=$n; break; }
      n=$((n + 1))
    done
  fi
  (( i >= 0 )) || return 0
  mapfile -t rows < "$f"
  for row in "${rows[@]}"; do
    IFS="$_CLI_US" read -ra fields <<< "$row" || true
    v="${fields[$i]:-}"
    if [[ "${ks[$i]}" == *"[]" ]]; then read -ra items <<< "$v"; else items=("$v"); fi
    for v in "${items[@]}"; do
      [[ -n "$v" ]] || continue
      # once each, whatever its case: a filter does not tell them apart
      [[ -n "${seen[${v,,}]:-}" ]] || { seen[${v,,}]=1; printf '%s\n' "$v"; }
      [[ -z "$key" && "$v" == ?*/?* ]] || continue
      v="${v#*/}"
      [[ -n "${seen[${v,,}]:-}" ]] || { seen[${v,,}]=1; printf '%s\n' "$v"; }
    done
  done
}

# Run <command> (a list) for its rows, so anfs_table writes the cache: its output nowhere, at most
# 2 s, in a process group of its own so what it started goes too. _ANFS_LIST_COMPLETING=1 tells it
# (anfs_list_completing): a slow list may skip slow work.
_cli_list_refresh() {
  local -a words=()
  local pid end
  read -ra words <<< "$1"
  set -m
  _ANFS_TABLE=tsv _ANFS_LIST_COMPLETING=1 "${BASH_SOURCE[-1]}" "${words[@]}" </dev/null >/dev/null 2>&1 &
  pid=$!
  set +m
  # 2 s by the clock, not by a count of sleeps: on a loaded host each sleep's fork takes its own
  # time, and 100 of them outlasted a slow list (post-merge, anfs-9690). Microseconds, whatever the
  # locale's decimal separator
  end=$(( ${EPOCHREALTIME//[!0-9]/} + 2000000 ))
  while kill -0 "$pid" 2>/dev/null && (( ${EPOCHREALTIME//[!0-9]/} < end )); do
    sleep 0.02
  done
  if kill -0 "$pid" 2>/dev/null; then kill -TERM -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true; fi
  wait "$pid" 2>/dev/null || true
}

# `<tool> completion [zsh|bash]`: a few lines that ask the tool. They hold nothing about its
# commands, so a copy cached by the shell (anfs_complete) does not go out of date.
cmd_completion() {
  local noglob="" t
  # the git group's lists take no patterns a person types (cli_standard's, in every tool)
  for t in "${!CLI_TABLE[@]}"; do [[ "$t" == "git "* ]] || { noglob=1; break; }; done
  case "${1:-zsh}" in
    zsh)
      cat <<COMPLETION
#compdef $CLI_TOOL

# $CLI_TOOL answers for itself on every tab press ($CLI_TOOL __complete, lib/anfs/cli.sh)
COMPLETION
      # anfs.zsh aliases a tool whose script has this line to noglob <tool>: its lists take globs
      [[ -z "$noglob" ]] || echo "# anfs: noglob"
      cat <<COMPLETION
_$CLI_TOOL() {
  local -a lines vals descs opens
  local line
  lines=("\${(@f)\$(command $CLI_TOOL __complete "\${(@)words[2,CURRENT]}" 2>/dev/null)}")
  case "\${lines[1]:-}" in
    :files) _files; return ;;
    :dirs)  _files -/; return ;;
  esac
  for line in "\${lines[@]}"; do
    [[ -n "\$line" ]] || continue
    # --status=: no space after it, the value comes next
    if [[ "\${line%%\$'\\t'*}" == *= ]]; then opens+=("\${line%%\$'\\t'*}"); continue; fi
    vals+=("\${line%%\$'\\t'*}")
    if [[ "\$line" == *\$'\\t'* ]]; then
      descs+=("\${line%%\$'\\t'*}  -- \${line#*\$'\\t'}")
    else
      descs+=("\${line%%\$'\\t'*}")
    fi
  done
  (( \${#opens} )) && compadd -S '' -a opens
  (( \${#vals} )) || (( \${#opens} )) || return 1
  (( \${#vals} )) || return 0
  if [[ "\${(j::)descs}" == *" -- "* ]]; then
    compadd -l -d descs -a vals
  else
    compadd -a vals
  fi
}

if [[ "\$funcstack[1]" == _$CLI_TOOL ]]; then
  _$CLI_TOOL "\$@"
else
  compdef _$CLI_TOOL $CLI_TOOL
fi
COMPLETION
      ;;
    bash)
      cat <<COMPLETION
# $CLI_TOOL answers for itself on every tab press ($CLI_TOOL __complete, lib/anfs/cli.sh)
# A list's patterns are globs: quote them in bash ($CLI_TOOL ls 'node*'), which has no noglob.
_${CLI_TOOL}_complete() {
  local cur="\${COMP_WORDS[COMP_CWORD]}" out line whole skip
  local -a words
  # The words as typed: bash splits --status=ad at the =, the tool reads it whole
  line="\${COMP_LINE:0:COMP_POINT}"
  read -ra words <<< "\$line"
  [[ "\$line" != *[[:space:]] ]] || words+=("")
  whole="\${words[-1]}"
  [[ "\$cur" != [=:] ]] || cur=""
  skip=\$(( \${#whole} - \${#cur} ))
  out=\$(command $CLI_TOOL __complete "\${words[@]:1}" 2>/dev/null)
  case "\$out" in
    :files*) COMPREPLY=(\$(compgen -f -- "\$cur")); return ;;
    :dirs*)  COMPREPLY=(\$(compgen -d -- "\$cur")); return ;;
  esac
  local IFS=\$'\\n' c
  COMPREPLY=()
  for c in \$(printf '%s\\n' "\$out" | cut -f1); do
    [[ "\$c" == "\$whole"* ]] && COMPREPLY+=("\${c:skip}")
  done
  [[ "\${COMPREPLY[0]:-}" != *= ]] || compopt -o nospace 2>/dev/null
}
complete -F _${CLI_TOOL}_complete $CLI_TOOL
COMPLETION
      ;;
    *) cli_usage "$CLI_TOOL completion <zsh|bash>" ;;
  esac
}

# Detail views (cli_cmd --detail): their library, beside this one
source "${BASH_SOURCE[0]%/*}/detail.sh"
# Masking (anfs_mask, anfs_run_masked): a secret kept out of what a tool relays
source "${BASH_SOURCE[0]%/*}/mask.sh"
# --commit (anfs_wrote, anfs_commit_end): what a command wrote into a source, committed there
source "${BASH_SOURCE[0]%/*}/commit.sh"
