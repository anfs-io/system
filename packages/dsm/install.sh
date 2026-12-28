# anfs/dsm
#
# Installs dsm (~/.local/bin/dsm), the document store manager: the docs stores each space's
# space.yml names in dsm.stores (found through wsm), their items, units, documents, questions and the
# register, and its library (~/.local/lib/anfs/tools/dsm, one link), which a tool above dsm (a workflow
# layer's guard, brief and reports) sources to read the stores in process.
#
# ~/.config/anfs/tools/dsm/dsm.env (the settings) is linked; nothing else is written into ~/.config/anfs/tools/dsm. The
# index of each store is in $XDG_CACHE_HOME/anfs/tools/dsm/<store id>.sqlite3, built on its first read.

post_install() {
  local stores
  stores=$("$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/home/.local/bin/dsm" store list 2>/dev/null | cut -f1 | paste -sd, - | sed 's/,/, /g') || stores=""
  if [[ -n "$stores" ]]; then
    user_message "dsm finds the document stores $stores (dsm store list); a store from before dsm: dsm migrate <its clone> (dsm validate says which)"
  else
    user_message "dsm found no document store here: a space names its own in its space.yml, dsm: {stores: {docs: <repository name>}} (dsm help stores)"
  fi
}

post_remove() {
  user_message "Left in place: each document store's .anfs/store.yml and .anfs/commits-map.tsv, and \$XDG_CACHE_HOME/anfs/tools/dsm (the indexes: deleting them loses nothing)."
}
