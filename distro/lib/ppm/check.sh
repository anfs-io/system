#!/usr/bin/env bash
# ppm check: every installed package's links, as they are on this machine. Read-only.
#
# What a package placed is its tracker's (files: the links into its home/, a directory link as one
# path; links: the links out of the tree, {dest, src}); copies (files: in package.yml) are the
# user's and not checked. Each path is checked with lib/anfs/link.sh, one anfs_link_check over
# every package (one readlink for every link), and gets a status:
#   ok          the link ppm made (link.sh's ok); or a higher installed layer of the same package
#               holds it (layer: that source): the layer rule of _pkg_layer_link (anfs-d7ro)
#   missing     nothing there
#   wrong       a link to anything else, dangling or not
#   in the way  a file or a directory there, or on the way
#   missing src the package no longer has the file (or a links: entry's src is not there)
#   gone        no source has the package any more (ppm list's gone): nothing to check against
# A layer is higher when it comes first in the sources' order; one the lists do not place (its
# source not listed now) holds its link as installed, as install leaves it.
#
# Rows: PACKAGE STATUS PATH, and in --json the layer that holds an ok link and a links: entry's
# target. A terminal shows what is not ok (--all: every path); --json and a pipe every path. The
# patterns are packages (pcm, anfs/pcm); --status=missing filters. Exit 1 when a path the run
# covers is not ok.

cmd_check() {
  local q state path tab=$'\t' us=$'\x1f' kind tr p src owner s2 layer n=0 bad=0 all=${CLI_OPT[all]:-false}
  local -a rows=() trackers=() args=() keys=() rels=() why=()
  local -A order=() held=() lists=() total=() home_of=()

  collect_repos 2>/dev/null || true
  for n in ${REPO_NAMES[@]+"${!REPO_NAMES[@]}"}; do order[${REPO_NAMES[$n]}]=$n; done
  for tr in "$PPM_INSTALLED_DIR"/*/*.yml; do [[ -f "$tr" ]] && trackers+=("$tr"); done

  # Every tracker's files and links in one yq (a seed, with no version, is no install)
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/ppm-check.XXXXXX")
  if [[ ${#trackers[@]} -gt 0 ]]; then
    while IFS="$tab" read -r kind tr p src; do
      [[ -n "$p" ]] || continue
      q="${tr#"$PPM_INSTALLED_DIR"/}" q="${q%.yml}"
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
      for h in "$ANFS_SOURCES_HOME/${q%%/*}"/*/packages/"${q#*/}"/home; do [[ ! -d "$h" ]] || hs+=("$h"); done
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
      [[ -n "${total[$q]:-}" ]] || { total[$q]=1; pkgs+=("$q"); args+=("${home_of[$q]}" "$PPM_ROOT" "${lists[$q]}"); }
    done
    anfs_link_check "${args[@]}" > /dev/null || { rm -rf -- "$tmp"; echo "ppm: check: could not read the links" >&2; return 1; }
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
  local out=() line
  for i in "${!rows[@]}"; do
    IFS="$us" read -r kind q p src <<< "${rows[$i]}"
    layer=""
    if [[ "$kind" == src ]]; then
      state=$(anfs_link_src_state "$PPM_ROOT/$p" "$src")
    else
      state="${why[$i]}" src=""
      if [[ "$state" == wrong ]] && owner=$(anfs_link_owner "$PPM_ROOT/$p"); then
        s2="${owner%%/*}"
        if [[ "$s2" != "${q%%/*}" && "$owner" == "$s2/packages/${q#*/}/home/$p" && -n "${held["$s2/${q#*/}$us$p"]:-}" ]] &&
           ! [[ -n "${order[$s2]:-}" && -n "${order[${q%%/*}]:-}" && ${order[$s2]} -gt ${order[${q%%/*}]} ]]; then
          state=ok layer="$s2"
        fi
      fi
    fi
    line="$q$us$state$us$PPM_ROOT/$p$us$layer$us$src"
    anfs_list_match "$line" || continue
    out+=("$state$us$line")
  done

  # The summary and the exit: what the run covers (the patterns and filters), --all or not
  local -A by=()
  local summary="" k
  for line in ${out[@]+"${out[@]}"}; do
    state="${line%%"$us"*}"
    by[$state]=$(( ${by[$state]:-0} + 1 ))
    [[ "$state" == ok ]] || bad=$((bad + 1))
  done
  for k in ok missing wrong "in the way" "missing src" gone; do
    [[ -z "${by[$k]:-}" ]] || summary+="${summary:+, }${by[$k]} $k"
  done

  local terse=false
  if ! anfs_json_on && [[ "${ANFS_TABLE:-}" != json ]] && ! $all && [[ -t 1 || "${ANFS_TABLE:-}" == aligned ]]; then
    terse=true
  fi
  {
    for line in ${out[@]+"${out[@]}"}; do
      state="${line%%"$us"*}"
      ! $terse || [[ "$state" != ok ]] || continue
      anfs_row "${line#*"$us"}"
    done
  } | if [[ ${#out[@]} -eq 0 ]]; then
    ANFS_TABLE_EMPTY="no installed package's links$(! anfs_list_filtering || echo " match")" anfs_table
  else
    ANFS_TABLE_EMPTY="every link is ok" anfs_table
  fi
  anfs_json_on || [[ "${ANFS_TABLE:-}" == json || ${#out[@]} -eq 0 ]] || echo "ppm: check: ${#out[@]} paths: $summary" >&2
  [[ $bad -eq 0 ]] || return 1
}
