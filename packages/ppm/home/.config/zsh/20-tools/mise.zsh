# mise's completion and mconf in zsh (core/ppm). Activation is 00-env/mise.zsh. zcomp and
# load_conf come from stack/zsh; ppm doesn't depend on that package.

command -v mise >/dev/null 2>&1 || return

(( $+functions[zcomp] )) && zcomp mise

# load_conf is looked up at call time, so mconf only needs stack/zsh when it runs
mconf() {
  (( $+functions[load_conf] )) || { echo "mconf needs load_conf (stack/zsh)" >&2; return 1; }
  local dir=$XDG_CONFIG_HOME/mise/conf.d file="." ext="toml"
  load_conf "$@"
}
