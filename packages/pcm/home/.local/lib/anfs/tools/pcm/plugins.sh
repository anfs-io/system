#!/usr/bin/env bash
# pcm library: container.yml's plugins:, the packages that add code to a service (anfs-skck T005):
#
#   plugins: ui.plugin          a dotted path under package.yml's meta: (ppm list --meta ui.plugin)
#
# Every installed package that declares it (meta: {ui: {plugin: ui}}: a directory relative to the
# package, never under home/) has that directory mounted read-only in each compose service of the
# service at /plugins/<source>/<package>, and ANFS_<FIRST>_PLUGINS (_ANFS_UI_PLUGINS for ui.plugin)
# lists those paths, colon-separated, in the order ppm lists them. pcm's own mounts, so no
# allow_mounts in its container.yml. Read at every `up` (the override is written then): a package
# installed or removed takes `pcm up <service>` again, which recreates the container as its
# override changed.
# ppm is called by its name (tests define a ppm function). Sourced by ~/.local/bin/pcm.

# Service $1's plugins: meta path; empty when none
manifest_plugins() { manifest_get "$1" plugins; }

# The variable a meta path's plugins are listed in: ui.plugin -> _ANFS_UI_PLUGINS
plugins_env_name() {
  local first="${1%%.*}"
  first="${first//-/_}"
  echo "ANFS_${first^^}_PLUGINS"
}

# A plugin directory a package may declare: relative, inside it, not home/ (linked into $HOME)
plugin_dir_ok() {
  local d="${1%/}"
  [[ -n "$d" && "$d" != /* && "$d" != "~"* && "/$d/" != *"/../"* && "/$d/" != *"/./"* && "$d" != home &&
     "$d" != home/* && "$d" =~ ^[A-Za-z0-9._/-]+$ ]]
}

# The installed packages that declare meta path $1, one per line: org|package|dir|host dir.
# host dir is the plugin's directory resolved (a local source's link followed), in whichever of
# the organisation's sources has the package; empty when it does not exist or the value is not
# a directory a package may declare.
plugin_list() {
  local path="$1" json src pkg rel dir i
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  json=$(ppm list --meta "$path" --json 2>/dev/null) || return 0
  [[ -n "$json" ]] || return 0
  [[ ${#GITSRC_NAMES[@]} -gt 0 ]] || gitsrc_collect
  while IFS=$'\t' read -r src pkg rel; do
    [[ -n "$src" && -n "$pkg" ]] || continue
    dir=""
    if plugin_dir_ok "$rel"; then
      for i in "${!GITSRC_NAMES[@]}"; do
        [[ "${GITSRC_ORGS[$i]}" == "$src" ]] || continue
        gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
        [[ -d "$REPLY/packages/$pkg" ]] || continue
        dir=$(cd -P "$REPLY/packages/$pkg/${rel%/}" 2>/dev/null && pwd) || dir=""
        break
      done
    fi
    printf '%s|%s|%s|%s\n' "$src" "$pkg" "$rel" "$dir"
  done < <(yq -p json -o tsv '.[] | select(.status == "installed" or .status == "outdated")
    | [(.package | sub("/.*"; "")), (.package | sub(".*/"; "")), (.value // "" | tostring)]' - <<< "$json" 2>/dev/null)
}

# The environment and volume lines of service $1's override, into PLUGIN_ENV (NAME: "value"
# lines) and PLUGIN_VOLUMES (volume lines); a plugin whose directory is missing is left out
plugin_override() {
  local path src pkg rel dir paths=""
  PLUGIN_ENV="" PLUGIN_VOLUMES=""
  path=$(manifest_plugins "$1")
  [[ -n "$path" ]] || return 0
  while IFS='|' read -r src pkg rel dir; do
    [[ -n "$dir" ]] || continue
    PLUGIN_VOLUMES+="      - \"$dir:/plugins/$src/$pkg:ro\""$'\n'
    paths+=":/plugins/$src/$pkg"
  done < <(plugin_list "$path")
  PLUGIN_ENV="      $(plugins_env_name "$path"): \"${paths#:}\""$'\n'
}

# validate: plugins: is a meta path, and every installed package that declares it names a
# directory it has
check_plugins() {
  local svc="$1" path src pkg rel dir
  path=$(manifest_plugins "$svc")
  [[ -n "$path" ]] || return 0
  if [[ ! "$path" =~ ^[a-z][a-z0-9_-]*(\.[a-z0-9_-]+)*$ ]]; then
    v_error "$svc" "container.yml: plugins '$path' is a path under package.yml's meta: (ui.plugin)"
    return 0
  fi
  while IFS='|' read -r src pkg rel dir; do
    if ! plugin_dir_ok "$rel"; then
      v_error "$svc" "plugin $src/$pkg: meta.$path '$rel' is a directory inside the package, not under home/"
    elif [[ -z "$dir" ]]; then
      v_error "$svc" "plugin $src/$pkg: meta.$path names $rel, which $src/$pkg does not have"
    fi
  done < <(plugin_list "$path")
  return 0
}
