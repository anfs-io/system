#!/usr/bin/env bash
# File ownership — take individual files out of ppm's management
#
# BOOTSTRAP SET: install.sh sources this under whatever bash started it, which on a vanilla Mac is
# 3.2. Keep it parseable and runnable there: no bash 4+ syntax (see lib/anfs/bash.sh)
#
# `ppm file claim` copies a linked file into a package of your own organisation (<org>/<package>,
# in whichever of its sources has the package; a new one in your own repo) and links it from there.
# `ppm file adopt` is claim for files no package owns yet, with the target named up front.
# `ppm file release` removes the copy and restores the original package's link.
# `ppm file protect` turns a file into a plain local copy that ppm will never link or touch
#   again (no repo needed; machine-specific). `ppm file unprotect` hands it back to ppm.
# Claims are recorded in $PPM_INSTALLED_DIR/claims.yml:
#   .config/git/ignore:
#     claimant: user/git
#     owner: anfs/git       # empty if the file was not managed by ppm
# Protected paths (relative to $HOME) are recorded in $PPM_INSTALLED_DIR/protected.yml as a
# plain list; the installer seeds its skip list with them so they are left alone.
# -n (--dry-run; _FILE_DRY=true): every check as for the run, then the plan, nothing changed:
# each package created, file copied, linked, unlinked or deleted, and each record (claims.yml,
# protected.yml, the packages' trackers) it would write, one "<verb> <what>" line each.

PPM_CLAIMS_FILE="$PPM_INSTALLED_DIR/claims.yml"
PPM_PROTECTED_FILE="$PPM_INSTALLED_DIR/protected.yml"

_file_usage() {
  echo "Usage: ppm file <add|claim|reset|protect|unprotect> <file...>"
  echo "  add <org/package> <file...>                     Move files into org/package and stow them"
  echo "                                                  (the package is created if needed; use dir/* for a directory)"
  echo "  claim <file...> [--repo ORG] [--package NAME]   Move files into ORG/NAME and stow them"
  echo "                                                  (default: your own repo's organisation/<owning package>;"
  echo "                                                  --package also accepts org/package)"
  echo "  reset <file...>                                 Remove claimed files and restore the original links"
  echo "  protect <file...>                               Detach files from ppm; keep a local copy ppm won't touch"
  echo "  unprotect <file...>                             Let ppm manage the files again"
}

# Entry point for `ppm file` (dispatched from main)
# What a claim, an add or a reset wrote into a source, for --commit (lib/anfs/commit.sh; not
# loaded under install.sh's bash 3.2, where nothing commits). Usage: _file_wrote <path>...
_file_wrote() { ! declare -F anfs_wrote >/dev/null || anfs_wrote "$@"; }

cmd_file() {
  # your own files are your home's: an extension root's (anfs's, ANFS_PACKAGE_ROOT) are the packages'
  if [[ "${PPM_ROOT:-$HOME}" != "$HOME" ]]; then
    echo "ppm: file is for the packages in your home; these are installed under $PPM_ROOT_DISP (ANFS_PACKAGE_ROOT), whose files are the packages' own" >&2
    return 64
  fi
  # your own repo: a source id (<org>, or <org>/<name>); a claim goes to its organisation
  PPM_DEFAULT_REPO="${PPM_DEFAULT_REPO:-$(ppm_user_repo || true)}"

  local repo="" package="" args=()
  _FILE_DRY=false
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -n|--dry-run) _FILE_DRY=true ;;
      --repo) repo="${2:?--repo requires a value}"; shift ;;
      --repo=*) repo="${1#*=}" ;;
      --package) package="${2:?--package requires a value}"; shift ;;
      --package=*) package="${1#*=}" ;;
      -*) echo "Unknown flag: $1"; _file_usage; exit 1 ;;
      *) args+=("$1") ;;
    esac
    shift
  done

  local subcommand="${args[0]:-}"
  local files=(${args[@]+"${args[@]:1}"})

  # add: the first argument is the target, and it must name both repo and package
  if [[ "$subcommand" == "add" ]]; then
    if [[ -n "$repo$package" ]]; then
      anfs_die "add takes its target as <org/package>, not --repo or --package"
    fi
    package="${files[0]:-}"
    if [[ "$package" != */* ]]; then
      anfs_warn "add needs a target of the form <org/package>"
      _file_usage
      exit 1
    fi
    files=(${files[@]+"${files[@]:1}"})
  fi

  # --package org/pkg is shorthand for --repo org --package pkg
  if [[ "$package" == */* ]]; then
    if [[ -n "$repo" ]]; then
      anfs_die "--package $package already names an organisation; drop --repo"
    fi
    repo="${package%%/*}"
    package="${package#*/}"
    if [[ -z "$repo" || -z "$package" || "$package" == */* ]]; then
      anfs_die "expected <org/package>, got '$repo/$package'"
    fi
  fi

  case "$subcommand" in
    add|claim|reset)
      if [[ ${#files[@]} -eq 0 ]]; then
        _file_usage
        exit 1
      fi
      if [[ "$subcommand" == "reset" && -n "$repo$package" ]]; then
        anfs_die "reset does not accept --repo or --package"
      fi

      collect_repos
      local f status=0
      _FILE_DONE=""
      for f in "${files[@]}"; do
        if [[ "$subcommand" != "reset" ]]; then
          _file_claim "$f" "$repo" "$package" || status=1
        else
          _file_reset "$f" || status=1
        fi
      done
      # the commit's message (--commit): the files as ~ paths, not the line's absolute ones
      [[ -z "$_FILE_DONE" ]] || ! declare -F anfs_commit_message >/dev/null ||
        anfs_commit_message "ppm file $(_file_verb "$subcommand")${package:+ ${repo:+$repo/}$package}$_FILE_DONE"
      PPM_CURRENT_PACKAGE=""
      flush_user_messages
      return $status
      ;;
    protect|unprotect)
      if [[ ${#files[@]} -eq 0 ]]; then
        _file_usage
        exit 1
      fi
      if [[ -n "$repo$package" ]]; then
        anfs_die "$subcommand does not accept --repo or --package"
      fi

      local f status=0
      for f in "${files[@]}"; do
        if [[ "$subcommand" == "protect" ]]; then
          _file_protect "$f" || status=1
        else
          _file_unprotect "$f" || status=1
        fi
      done
      PPM_CURRENT_PACKAGE=""
      flush_user_messages
      return $status
      ;;
    *)
      _file_usage
      [[ -z "$subcommand" ]] || exit 1
      ;;
  esac
}

# Claim a single file
# Usage: _file_claim <path> <repo_or_empty> <package_or_empty>
_file_claim() {
  local arg="$1" repo="$2" package="$3"
  local rel
  rel=$(_file_rel_path "$arg") || { ppm_fail "Not a path under \$HOME: $arg"; return 1; }
  local src="$HOME/$rel"

  [[ -e "$src" ]] || { ppm_fail "File not found: ~/$rel"; return 1; }
  [[ -d "$src" ]] && { ppm_fail "Directories are not supported: ~/$rel (use ~/$rel/*)"; return 1; }
  # a directory link brings the whole directory: one of its files is the source's
  if _file_in_dir_link "$rel"; then ppm_fail "~/$rel is $REPLY"; return 1; fi
  # a protected file is the user's; claim would link it again
  _protected_has "$rel" && { ppm_fail "~/$rel is protected; run 'ppm file unprotect' first"; return 1; }

  local existing
  existing=$(_claim_get "$rel" claimant)
  [[ -n "$existing" ]] && { ppm_fail "~/$rel is already claimed by $existing"; return 1; }

  # Who owns the file now
  local owner owner_repo="" owner_pkg=""
  owner=$(_file_owner "$rel")
  if [[ -n "$owner" ]]; then
    owner_repo="${owner%%/*}"
    owner_pkg="${owner#*/}"
  fi

  local target_repo="${repo:-${PPM_DEFAULT_REPO%%/*}}" target_pkg="${package:-$owner_pkg}"
  [[ -n "$target_pkg" ]] || { ppm_fail "~/$rel is not managed by ppm; use --package NAME"; return 1; }
  [[ -n "$target_repo" ]] || { ppm_fail "no repo of your own to claim ~/$rel into (anfs setup repo), and no --repo"; return 1; }
  is_repo_name "$target_repo" || { ppm_fail "Unknown organisation '$target_repo' (none of its sources holds packages/)"; return 1; }
  [[ "$target_repo" == "$owner_repo" ]] && { ppm_fail "~/$rel already belongs to $owner"; return 1; }

  _file_pkg_dir "$target_repo" "$target_pkg" || return 1
  local pkg_dir="$REPLY"
  local dest="$pkg_dir/home/$rel"
  if [[ -e "$dest" || -L "$dest" ]]; then
    ppm_fail "$dest already exists"
    return 1
  fi

  PPM_CURRENT_PACKAGE="$target_repo/$target_pkg"

  if [[ "$_FILE_DRY" == true ]]; then
    if [[ ! -d "$pkg_dir" ]]; then
      echo "create package $target_repo/$target_pkg: $(_file_tilde "$pkg_dir")/package.yml${owner:+$([[ "$owner_pkg" == "$target_pkg" ]] || echo " (depends: $owner)")}"
    fi
    echo "copy   ~/$rel -> $(_file_tilde "$dest")"
    if [[ -n "$owner" ]]; then echo "link   ~/$rel -> $target_repo/$target_pkg (instead of $owner's link)"
    else echo "link   ~/$rel -> $target_repo/$target_pkg (the plain file there replaced by the link)"; fi
    if [[ -n "$owner" && $(_repo_index "$target_repo") -gt $(_repo_index "$owner_repo") ]]; then
      echo "note   $target_repo has lower priority than $owner_repo in the source lists"
    fi
    echo "record ~/$rel claimed by $target_repo/$target_pkg${owner:+ from $owner} ($(_file_tilde "$PPM_CLAIMS_FILE"))"
    return 0
  fi

  # Warn when the claimant would not take precedence over the owner
  if [[ -n "$owner" && $(_repo_index "$target_repo") -gt $(_repo_index "$owner_repo") ]]; then
    user_message "Warning: $target_repo has lower priority than $owner_repo in the source lists"
  fi

  if [[ ! -d "$pkg_dir" ]]; then
    mkdir -p "$pkg_dir" || { ppm_fail "Cannot create $pkg_dir"; return 1; }
    {
      echo "version: 0.1.0"
      echo "author: ${USER:-unknown}"
      # Same-name packages are layered automatically; a different name needs an explicit dependency
      if [[ -n "$owner" && "$owner_pkg" != "$target_pkg" ]]; then
        echo "depends:"
        echo "  - $owner"
      fi
    } > "$pkg_dir/package.yml"
    echo "Created package $target_repo/$target_pkg"
    _file_wrote "$pkg_dir/package.yml"
  fi

  mkdir -p "$(dirname "$dest")" && cp -pL "$src" "$dest" || { ppm_fail "Failed to copy ~/$rel to $dest"; return 1; }

  # Replace the original with a link from the claimant package, rolling back on failure
  local old_link=""
  [[ -L "$src" ]] && old_link=$(readlink "$src")
  rm -f "$src"
  if ! anfs_link_one "$dest" "$src"; then
    rm -f "$dest"
    if [[ -n "$old_link" ]]; then
      ln -s "$old_link" "$src"
    else
      cp -p "$dest" "$src" 2>/dev/null || true
    fi
    ppm_fail "Failed to link ~/$rel from $target_repo/$target_pkg; ~/$rel restored"
    return 1
  fi

  _tracker_add_file "$target_repo" "$target_pkg" "$pkg_dir" "$rel"
  [[ -n "$owner" ]] && _tracker_remove_file "$owner_repo" "$owner_pkg" "$rel"
  _claim_set "$rel" "$target_repo/$target_pkg" "$owner"

  echo "Claimed ~/$rel${owner:+ from $owner} -> $target_repo/$target_pkg"
  _file_wrote "$dest"
  _FILE_DONE+=" ~/$rel"
}

# Where package <org>/<pkg> is, or goes when it is new, for a claim, into REPLY: the one of the
# organisation's sources that has it; a new one in your own repo when it is of that organisation
# (PPM_DEFAULT_REPO, a source id), else in the first of its sources holding packages/. False, said,
# when two of its sources have it (refused, as every lookup refuses it).
# Usage: _file_pkg_dir <org> <pkg>
_file_pkg_dir() {
  local i hit=""
  REPLY=""
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$1" && -d "${ANFS_SRC_KDIRS[$i]}/$2" ]] || continue
    if [[ -n "$hit" ]]; then
      ppm_fail "$1/$2 is defined by two of $1's sources, ${ANFS_SRC_SOURCES[$hit]} and ${ANFS_SRC_SOURCES[$i]}: refused until one of them drops it"
      return 1
    fi
    hit="$i"
  done
  if [[ -n "$hit" ]]; then REPLY="${ANFS_SRC_KDIRS[$hit]}/$2"; return 0; fi
  if [[ -n "${PPM_DEFAULT_REPO:-}" && "${PPM_DEFAULT_REPO%%/*}" == "$1" ]]; then
    gitsrc_dir_reply "$PPM_DEFAULT_REPO"
    REPLY="$REPLY/packages/$2"
    return 0
  fi
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$1" ]] || continue
    REPLY="${ANFS_SRC_KDIRS[$i]}/$2"
    return 0
  done
  return 1
}

# Reset a single claimed file
# Usage: _file_reset <path>
_file_reset() {
  local arg="$1"
  local rel
  rel=$(_file_rel_path "$arg") || { ppm_fail "Not a path under \$HOME: $arg"; return 1; }

  local claimant owner
  claimant=$(_claim_get "$rel" claimant)
  [[ -n "$claimant" ]] || { ppm_fail "~/$rel is not claimed"; return 1; }
  owner=$(_claim_get "$rel" owner)

  local c_repo="${claimant%%/*}" c_pkg="${claimant#*/}" c_dir=""
  ! ppm_pkg_dir_reply "$claimant" || c_dir="$REPLY"
  [[ -n "$c_dir" ]] || { ppm_fail "$claimant is in none of $c_repo's sources (or in two)"; return 1; }
  local repo_file="$c_dir/home/$rel" link="$HOME/$rel"
  PPM_CURRENT_PACKAGE="$claimant"

  [[ -f "$repo_file" ]] || { ppm_fail "Claimed file is missing: $repo_file"; return 1; }

  # Only remove the link if it is ours
  if [[ -e "$link" || -L "$link" ]]; then
    if [[ "$(_file_owner "$rel")" != "$claimant" ]]; then
      ppm_fail "~/$rel is not linked to $claimant; leaving it alone"
      return 1
    fi
    [[ "$_FILE_DRY" == true ]] || rm -f "$link"
  fi

  local o_repo="${owner%%/*}" o_pkg="${owner#*/}" o_dir=""
  [[ -z "$owner" ]] || ! ppm_pkg_dir_reply "$owner" 2>/dev/null || o_dir="$REPLY"
  if [[ "$_FILE_DRY" == true ]]; then
    [[ ! -e "$link" && ! -L "$link" ]] || echo "unlink ~/$rel ($claimant's)"
    if [[ -n "$owner" && -n "$o_dir" && -f "$o_dir/home/$rel" ]]; then
      echo "link   ~/$rel -> $owner (its link back)"
    else
      echo "copy   $(_file_tilde "$repo_file") -> ~/$rel (a plain file${owner:+: $owner no longer provides it})"
    fi
    echo "delete $(_file_tilde "$repo_file") (the claimed copy)"
    echo "record ~/$rel no longer claimed ($(_file_tilde "$PPM_CLAIMS_FILE"))"
    if [[ -z "$(find "$c_dir/home" -type f ! -path "$repo_file" 2>/dev/null)" ]] && \
       [[ -z "$(ls -A "$c_dir" | grep -vxF -e home -e "package.yml")" ]]; then
      echo "delete package $claimant: $(_file_tilde "$c_dir") (nothing left in it)"
    fi
    return 0
  fi
  if [[ -n "$owner" && -n "$o_dir" && -f "$o_dir/home/$rel" ]]; then
    # Link only this file from the owner; everything else in the package is left as-is
    if ! anfs_link_one "$o_dir/home/$rel" "$link"; then
      anfs_link_one "$repo_file" "$link" 2>/dev/null || true
      ppm_fail "Failed to restore ~/$rel from $owner"
      return 1
    fi
    meta_is_installed "$o_repo" "$o_pkg" && _tracker_add_file "$o_repo" "$o_pkg" "$o_dir" "$rel"
  else
    [[ -n "$owner" ]] && user_message "Warning: $owner no longer provides ~/$rel; restored as a regular file"
    cp -p "$repo_file" "$link" || { ppm_fail "Failed to restore ~/$rel"; return 1; }
  fi

  # Remove the claimed copy and prune empty parent directories
  rm -f "$repo_file"
  local dir
  dir=$(dirname "$repo_file")
  while [[ "$dir" != "$c_dir/home" && "$dir" == "$c_dir/home/"* ]] && rmdir "$dir" 2>/dev/null; do
    dir=$(dirname "$dir")
  done

  _tracker_remove_file "$c_repo" "$c_pkg" "$rel"
  _claim_del "$rel"
  echo "Reset ~/$rel${owner:+ -> $owner}"
  _file_wrote "$repo_file"
  _FILE_DONE+=" ~/$rel"

  # Delete the claimant package if nothing is left in it
  if [[ -z "$(find "$c_dir/home" -type f 2>/dev/null)" ]] && \
     [[ -z "$(ls -A "$c_dir" | grep -vxF -e home -e "package.yml")" ]]; then
    rm -rf "$c_dir"
    meta_mark_removed "$c_repo" "$c_pkg"
    echo "Removed empty package $claimant"
    _file_wrote "$c_dir"
  fi
}

# Protect a single file: detach it from ppm and keep a plain local copy ppm won't touch
# Usage: _file_protect <path>
_file_protect() {
  local arg="$1" rel
  rel=$(_file_rel_path "$arg") || { ppm_fail "Not a path under \$HOME: $arg"; return 1; }
  local src="$HOME/$rel"
  PPM_CURRENT_PACKAGE=""

  [[ -e "$src" || -L "$src" ]] || { ppm_fail "File not found: ~/$rel"; return 1; }
  [[ -d "$src" ]] && { ppm_fail "Directories are not supported: ~/$rel"; return 1; }
  if _file_in_dir_link "$rel"; then ppm_fail "~/$rel is $REPLY"; return 1; fi

  if _protected_has "$rel"; then
    echo "Already protected: ~/$rel"
    return 0
  fi

  # Find the current ppm owner (claim first, then a plain package link) before we detach
  local owner claimant
  claimant=$(_claim_get "$rel" claimant)
  owner=$(_file_owner "$rel")

  if [[ "$_FILE_DRY" == true ]]; then
    [[ ! -L "$src" ]] || echo "detach ~/$rel: the link${owner:+ into $owner} becomes a plain copy of what it shows"
    echo "record ~/$rel protected ($(_file_tilde "$PPM_PROTECTED_FILE")): ppm never links or touches it again"
    [[ -z "$claimant" ]] || echo "record ~/$rel no longer claimed by $claimant ($(_file_tilde "$PPM_CLAIMS_FILE"))"
    return 0
  fi

  # Turn a package symlink into a real local file so the current content is preserved
  if [[ -L "$src" ]]; then
    local tmp
    tmp=$(mktemp) || { ppm_fail "Cannot create temp file for ~/$rel"; return 1; }
    if ! cp -pL "$src" "$tmp"; then
      rm -f "$tmp"; ppm_fail "Failed to read ~/$rel"; return 1
    fi
    rm -f "$src" && mv "$tmp" "$src" || { ppm_fail "Failed to detach ~/$rel"; return 1; }
  fi

  _protected_add "$rel"

  # Drop it from any tracker/claim so remove/reinstall won't try to manage it
  if [[ -n "$claimant" ]]; then
    _tracker_remove_file "${claimant%%/*}" "${claimant#*/}" "$rel"
    _claim_del "$rel"
  elif [[ -n "$owner" ]]; then
    _tracker_remove_file "${owner%%/*}" "${owner#*/}" "$rel"
  fi

  echo "Protected ~/$rel${owner:+ (was $owner)}${claimant:+ (was $claimant)}"
}

# Unprotect a single file: let ppm manage it again on the next install
# Usage: _file_unprotect <path>
_file_unprotect() {
  local arg="$1" rel
  rel=$(_file_rel_path "$arg") || { ppm_fail "Not a path under \$HOME: $arg"; return 1; }
  PPM_CURRENT_PACKAGE=""

  _protected_has "$rel" || { ppm_fail "~/$rel is not protected"; return 1; }
  if [[ "$_FILE_DRY" == true ]]; then
    echo "record ~/$rel no longer protected ($(_file_tilde "$PPM_PROTECTED_FILE")); the file stays as it is (ppm install -f <package> re-links it)"
    return 0
  fi
  _protected_del "$rel"
  echo "Unprotected ~/$rel"
  user_message "~/$rel is still a local file. Run 'ppm install -f <package>' to let a package re-link it."
}

# --- Helpers ---

# A path as ~/... when under $HOME
_file_tilde() {
  case "$1" in
    "$HOME"/*) echo "~/${1#"$HOME"/}" ;;
    *) echo "$1" ;;
  esac
}

# Normalize a path to be relative to $HOME (without resolving the file itself)
_file_rel_path() {
  local path="$1" dir
  [[ "$path" != /* ]] && path="$PWD/$path"
  dir=$(cd "$(dirname "$path")" 2>/dev/null && pwd) || return 1
  path="$dir/$(basename "$path")"
  [[ "$path" == "$HOME/"* ]] || return 1
  echo "${path#$HOME/}"
}

# Whether ~/<rel> lies inside a directory link into the sources (a package's links: <dir>/): REPLY
# says whose ("inside anfs/core's directory link ~/.local/lib/anfs")
_file_in_dir_link() {
  local rel="$1" p="$HOME" c rest="${1%/*}" owner pkg
  REPLY=""
  [[ "$rel" == */* ]] || return 1
  while [[ -n "$rest" ]]; do
    c="${rest%%/*}"
    [[ "$rest" == */* ]] && rest="${rest#*/}" || rest=""
    p="$p/$c"
    [[ -L "$p" ]] || continue
    owner=$(anfs_link_owner "$p") || continue
    pkg="$owner"
    case "$owner" in
      */packages/*) pkg="${owner%%/*}/${owner#*/packages/}"; pkg="${pkg%%/home/*}" ;;
    esac
    REPLY="inside $pkg's directory link ~/${p#"$HOME"/}"
    return 0
  done
  return 1
}

# Print "<org>/<pkg>" if $HOME/<rel> is a symlink into a ppm package, nothing otherwise
_file_owner() {
  local link="$HOME/$1" target data_real rest repo
  [[ -L "$link" ]] || return 0

  target=$(readlink "$link")
  [[ "$target" != /* ]] && target="$(dirname "$link")/$target"
  target=$(cd "$(dirname "$target")" 2>/dev/null && pwd -P) || return 0
  data_real=$(cd "$ANFS_SOURCES_HOME" 2>/dev/null && pwd -P) || return 0

  # target dir is <data>/<org>/<source dir>/packages/<pkg>/<subdir>/...
  rest="${target#$data_real/}"
  [[ "$rest" == "$target" ]] && return 0
  repo="${rest%%/*}"
  rest="${rest#*/}"
  [[ "$rest" == */* ]] || return 0
  rest="${rest#*/}"
  [[ "${rest%%/*}" == "packages" ]] || return 0
  rest="${rest#*/}"
  [[ "$rest" == */* ]] || return 0
  echo "$repo/${rest%%/*}"
}

# Read a field (claimant|owner) of a claim
_claim_get() {
  [[ -f "$PPM_CLAIMS_FILE" ]] || return 0
  K="$1" yq -r ".[strenv(K)].$2 // \"\"" "$PPM_CLAIMS_FILE" 2>/dev/null
}

_claim_set() {
  mkdir -p "$(dirname "$PPM_CLAIMS_FILE")"
  [[ -s "$PPM_CLAIMS_FILE" ]] || echo '{}' > "$PPM_CLAIMS_FILE"
  K="$1" C="$2" O="$3" yq -i '.[strenv(K)] = {"claimant": strenv(C), "owner": strenv(O)}' "$PPM_CLAIMS_FILE"
}

_claim_del() {
  [[ -f "$PPM_CLAIMS_FILE" ]] || return 0
  K="$1" yq -i 'del(.[strenv(K)])' "$PPM_CLAIMS_FILE"
}

# --- Protected files ($PPM_PROTECTED_FILE: a plain list of $HOME-relative paths) ---

# Print each protected path, one per line
_protected_list() {
  [[ -s "$PPM_PROTECTED_FILE" ]] || return 0
  yq -r '.[]' "$PPM_PROTECTED_FILE" 2>/dev/null
}

# True when a path is protected
_protected_has() {
  local rel="$1" p
  while IFS= read -r p; do
    [[ "$p" == "$rel" ]] && return 0
  done < <(_protected_list)
  return 1
}

_protected_add() {
  mkdir -p "$(dirname "$PPM_PROTECTED_FILE")"
  [[ -s "$PPM_PROTECTED_FILE" ]] || echo '[]' > "$PPM_PROTECTED_FILE"
  F="$1" yq -i '. = ((. // []) + [strenv(F)] | unique)' "$PPM_PROTECTED_FILE"
}

_protected_del() {
  [[ -f "$PPM_PROTECTED_FILE" ]] || return 0
  F="$1" yq -i 'del(.[] | select(. == strenv(F)))' "$PPM_PROTECTED_FILE"
}

# The command's verb for a subcommand of cmd_file (add is file adopt, reset file release: anfs-gptfs)
_file_verb() {
  case "$1" in add) echo adopt ;; reset) echo release ;; *) echo "$1" ;; esac
}
