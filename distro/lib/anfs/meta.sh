#!/usr/bin/env bash
# anfs: definitions' manifests and their versions, for the git hooks' pieces (core/anfs's
# manifest check and patch bumps, core/vrm's release bump) and for vrm's freeze. A definition is a
# directory with a manifest named for its kind (the definition standard, core AGENTS.md):
#
#   ANFS_META_KINDS   "<parent dir>:<manifest>" each: a definition is a directory right under
#                     <parent dir>; the more specific parent first (machines/images/<i>, images
#                     before core/pmm 0.15.0, is an image, not a machine named images). A new
#                     kind that is versioned with its source is one line here
#
#   anfs_meta_resource <path>        "<dir> <manifest>" of the definition <path> is in; nothing
#                                    for a path in none (README.md, containers/README.md)
#   anfs_meta_resources              the same for the paths on stdin, sorted, unique
#   anfs_meta_read <file> <key>      a top-level key's value; empty when the file or key is absent
#   anfs_meta_write <file> <key> <value>   set it (a key not there yet goes first, after the
#                                    file's opening comment); the file made when missing
#   anfs_meta_version_at <ref> <path>      a manifest's version at <ref>; empty when not there
#   anfs_meta_bump_patch <file>      N.N.N -> N.N.(N+1), echoed; none: 0.1.0; any other form is
#                                    left alone (echoes nothing)
#   anfs_meta_next_dev <version>     the version after <version> on a released repo's main:
#                                    X.Y.Z -> X.(Y+1).0-dev.1, X.Y.Z-dev.N -> X.Y.Z-dev.(N+1)
#   anfs_meta_due <base> <tip> [form]   the definitions a push from <base> to <tip> changes whose
#                                    version is still <base>'s and matches <form> (an ERE;
#                                    default N.N.N): "<dir> <manifest>" a line
#   anfs_meta_push_base <remote> <sha>     what a push of a new branch builds on: where <sha>
#                                    meets <remote>'s default branch; nothing when none is known
#
# sed, not yq, for reading and writing a version: a hook never depends on more than git and the
# shell. Functions only, the bash floor (lib/anfs/bash.sh). Paths are the repo's (git's view).

ANFS_META_KINDS=(
  "packages:package.yml"
  "containers:container.yml"
  "images:image.yml"
  "machines/images:image.yml"
  "machines:machine.yml"
  "stacks:stack.yml"
)

anfs_meta_resource() {
  local path="$1" kind parent rest name
  for kind in "${ANFS_META_KINDS[@]}"; do
    parent="${kind%%:*}"
    [[ "$path" == "$parent"/* ]] || continue
    rest="${path#"$parent"/}"
    [[ "$rest" == */* ]] || return 0          # a file in the parent itself
    name="${rest%%/*}"
    # machines/images/... belongs to the images line above, never to machines
    if [[ "$parent" == machines ]]; then
      case "$name" in images|networks) return 0 ;; esac
    fi
    echo "$parent/$name ${kind#*:}"
    return 0
  done
}

anfs_meta_resources() {
  local path
  while IFS= read -r path; do
    [[ -n "$path" ]] && anfs_meta_resource "$path"
  done | sort -u
}

anfs_meta_read() {
  [[ -f "$1" ]] || return 0
  sed -n "s/^${2}: *//p" "$1" | head -n 1
}

anfs_meta_write() {
  local f="$1" key="$2" value="$3"
  if [[ ! -f "$f" ]]; then
    echo "${key}: ${value}" > "$f"
  elif grep -q "^${key}:" "$f"; then
    # no sed -i: BSD's and GNU's differ; the file is rewritten in place (its mode and links kept)
    sed "s/^${key}: .*/${key}: ${value}/" "$f" > "$f.tmp" && cat "$f.tmp" > "$f" && rm -f "$f.tmp"
  else
    awk -v line="${key}: ${value}" '!done && !/^#/ { print line; done = 1 } { print } END { if (!done) print line }' \
      "$f" > "$f.tmp" && cat "$f.tmp" > "$f" && rm -f "$f.tmp"
  fi
}

anfs_meta_version_at() {
  local yml
  yml=$(git show "${1}:${2}" 2>/dev/null) || return 0
  printf '%s\n' "$yml" | sed -n 's/^version: *//p' | head -n 1
}

anfs_meta_bump_patch() {
  local f="$1" v major minor patch
  v=$(anfs_meta_read "$f" version)
  if [[ -z "$v" ]]; then
    anfs_meta_write "$f" version 0.1.0
    echo 0.1.0
    return 0
  fi
  [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 0
  IFS=. read -r major minor patch <<< "$v"
  # 10#: a zero-padded part (09) is not octal
  v="${major}.${minor}.$((10#$patch + 1))"
  anfs_meta_write "$f" version "$v"
  echo "$v"
}

anfs_meta_next_dev() {
  local v="$1"
  if [[ "$v" =~ ^([0-9]+\.[0-9]+\.[0-9]+)-dev\.([0-9]+)$ ]]; then
    echo "${BASH_REMATCH[1]}-dev.$((10#${BASH_REMATCH[2]} + 1))"
  elif [[ "$v" =~ ^([0-9]+)\.([0-9]+)\.[0-9]+$ ]]; then
    echo "${BASH_REMATCH[1]}.$((10#${BASH_REMATCH[2]} + 1)).0-dev.1"
  fi
}

anfs_meta_due() {
  local base="$1" tip="$2" form="${3:-^[0-9]+\.[0-9]+\.[0-9]+$}" dir manifest was now
  git diff --no-renames --name-only "$base" "$tip" | anfs_meta_resources | while read -r dir manifest; do
    now=$(anfs_meta_version_at "$tip" "$dir/$manifest")
    [[ "$now" =~ $form ]] || continue
    was=$(anfs_meta_version_at "$base" "$dir/$manifest")
    [[ "$was" == "$now" ]] || continue
    echo "$dir $manifest"
  done
}

anfs_meta_push_base() {
  local remote="$1" sha="$2" ref
  for ref in HEAD main master; do
    ref="refs/remotes/$remote/$ref"
    if git rev-parse --verify --quiet "${ref}^{commit}" >/dev/null 2>&1; then
      git merge-base "$ref" "$sha" 2>/dev/null || true
      return 0
    fi
  done
  return 0
}
