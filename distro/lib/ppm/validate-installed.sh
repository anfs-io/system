#!/usr/bin/env bash
# ppm installation validate: every installed package's links, as they are on this machine, in the
# validate group's rows (lib/anfs/validate.sh, anfs-g2buy): cli_validate_installed. Read-only.
#
# What a package placed is its tracker's (files: the links into its home/, a directory link as one
# path; links: the links out of the tree, {dest, src}); copies (files: in package.yml) are the
# user's and not checked. Each path is checked with lib/anfs/link.sh, one anfs_link_check over
# every package (one readlink for every link). A row a path (rule link, field files or links), its
# state in the detail:
#   ok          the link ppm made (link.sh's ok); or a higher installed layer of the same package
#               holds it ("held by <source>'s layer"): the layer rule of _pkg_layer_link (anfs-d7ro)
#   fail        missing (nothing there), wrong (a link to anything else, dangling or not), in the
#               way (a file or a directory there, or on the way), missing src (the package no
#               longer has the file, or a links: entry's src is not there); fix: ppm install -r,
#               or -f for what is in the way
#   warn        gone: no source has the package any more, nothing to check against; fix: ppm remove
# A layer is higher when it comes first in the sources' order; one the lists do not place (its
# source not listed now) holds its link as installed, as install leaves it. The names are packages
# (pcm, anfs/pcm, anfs/): only theirs; none, every installed package's.

# <path> in ~ form, into REPLY (anfs_display's, without its fork)
_ppm_v_tilde() {
  case "$1" in
    "$HOME"/*) REPLY="~/${1#"$HOME"/}" ;;
    *) REPLY="$1"
       [[ -z "${_ANFS_HOME_REAL:-}" || "$1" != "$_ANFS_HOME_REAL"/* ]] || REPLY="~/${1#"$_ANFS_HOME_REAL"/}" ;;
  esac
}

cli_validate_installed() {
  local q state path tab=$'\t' us=$'\x1f' kind tr p src owner s2 layer n=0 w hit
  local -a rows=() trackers=() args=() keys=() rels=() why=()
  local -A order=() held=() lists=() total=() home_of=()

  collect_repos 2>/dev/null || true
  for n in "${!REPO_NAMES[@]}"; do order[${REPO_NAMES[$n]}]=$n; done
  for tr in "$_PPM_INSTALLED_DIR"/*/*.yml; do
    [[ -f "$tr" ]] || continue
    if (( $# )); then
      q="${tr#"$_PPM_INSTALLED_DIR"/}" q="${q%.yml}" hit=false
      for w in "$@"; do [[ "$q" == "$w" || "${q#*/}" == "$w" || "$w" == "${q%%/*}/" ]] && hit=true; done
      $hit || continue
    fi
    trackers+=("$tr")
  done

  # Every tracker's files and links in one yq (a seed, with no version, is no install)
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/ppm-validate.XXXXXX")
  if [[ ${#trackers[@]} -gt 0 ]]; then
    while IFS="$tab" read -r kind tr p src; do
      [[ -n "$p" ]] || continue
      q="${tr#"$_PPM_INSTALLED_DIR"/}" q="${q%.yml}"
      if [[ "$kind" == l ]]; then
        rows+=("src$us$q$us$p$us$src")
        continue
      fi
      held["$q$us$p"]=1
      rows+=("link$us$q$us$p$us")
    # (filename in each branch: a variable bound to it is empty past the first file, yq 4.55)
    done < <(yq -N -r 'select(has("version")) |
        ((.files // [])[] | "f\t" + filename + "\t" + .),
        ((.links // [])[] | "l\t" + filename + "\t" + .dest + "\t" + .src)' "${trackers[@]}" 2>/dev/null)
  fi

  # The links into a home/: one list per package, checked together
  local r i
  for i in "${!rows[@]}"; do
    IFS="$us" read -r kind q p src <<< "${rows[$i]}"
    [[ "$kind" == link ]] || continue
    local home=""
    ! ppm_pkg_dir_reply "$q" 2>/dev/null || home="$REPLY/home"
    # a layer the lists do not place (its organisation not listed now) is checked where it is
    # checked out, when one of the organisation's checkouts alone has it (anfs-d7ro)
    if [[ -z "$home" ]] && ! is_repo_name "${q%%/*}" 2>/dev/null; then
      local -a hs=()
      local h
      for h in "$_ANFS_SOURCES_DIR/${q%%/*}"/*/packages/"${q#*/}"/home; do [[ ! -d "$h" ]] || hs+=("$h"); done
      [[ ${#hs[@]} -ne 1 ]] || home="${hs[0]}"
    fi
    if [[ ! -d "$home" ]]; then
      why[$i]=gone
    elif [[ ! -e "$home/$p" && ! -L "$home/$p" ]]; then
      why[$i]="missing src"
    else
      if [[ -z "${lists[$q]:-}" ]]; then
        lists[$q]="$tmp/${#lists[@]}"
        : > "${lists[$q]}"
        home_of[$q]="$home"
      fi
      printf '%s\n' "$p" >> "${lists[$q]}"
      keys+=("$i")
    fi
  done
  if [[ ${#keys[@]} -gt 0 ]]; then
    # the triplets in the order the rows were queued: each package's list holds its rows in order
    local -a pkgs=()
    for i in "${keys[@]}"; do
      IFS="$us" read -r _ q _ _ <<< "${rows[$i]}"
      [[ -n "${total[$q]:-}" ]] || { total[$q]=1; pkgs+=("$q"); args+=("${home_of[$q]}" "$_PPM_ROOT" "${lists[$q]}"); }
    done
    anfs_link_check "${args[@]}" > /dev/null || { rm -rf -- "$tmp"; anfs_die "installation validate: could not read the links"; }
    # _ANFS_ST is in triplet order: map it back through each package's rows
    n=0
    for q in "${pkgs[@]}"; do
      for i in "${keys[@]}"; do
        IFS="$us" read -r _ r _ _ <<< "${rows[$i]}"
        [[ "$r" == "$q" ]] || continue
        why[$i]="${_ANFS_ST[$n]}"
        n=$((n + 1))
      done
    done
  fi

  rm -rf -- "$tmp"

  # The rows: the layer rule for a wrong link, the links out of the tree
  local fix field
  for i in "${!rows[@]}"; do
    IFS="$us" read -r kind q p src <<< "${rows[$i]}"
    layer="" field=files
    if [[ "$kind" == src ]]; then
      state=$(anfs_link_src_state "$_PPM_ROOT/$p" "$src") field=links
    else
      state="${why[$i]}" src=""
      if [[ "$state" == wrong ]] && owner=$(anfs_link_owner "$_PPM_ROOT/$p"); then
        s2="${owner%%/*}"
        if [[ "$s2" != "${q%%/*}" && "$owner" == "$s2/packages/${q#*/}/home/$p" && -n "${held["$s2/${q#*/}$us$p"]:-}" ]] &&
           ! [[ -n "${order[$s2]:-}" && -n "${order[${q%%/*}]:-}" && ${order[$s2]} -gt ${order[${q%%/*}]} ]]; then
          state=ok layer="$s2"
        fi
      fi
    fi
    _ppm_v_tilde "$_PPM_ROOT/$p"; path="$REPLY"
    [[ -z "$src" ]] || { _ppm_v_tilde "$src"; path+=" -> $REPLY"; }
    case "$state" in
      ok) anfs_finding "$q" link ok "$path${layer:+: held by the layer of $layer}" file="$_PPM_ROOT/$p" field="$field" ;;
      gone) anfs_finding "$q" link warn "$path: gone (no source has the package: nothing to check against)" \
              file="$_PPM_ROOT/$p" field="$field" fix="ppm remove $q" ;;
      *)
        fix="ppm install -r $q"
        [[ "$state" != "in the way" ]] || fix="ppm install -f $q"
        anfs_finding "$q" link fail "$path: $state" file="$_PPM_ROOT/$p" field="$field" fix="$fix" ;;
    esac
  done
}
