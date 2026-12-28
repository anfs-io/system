# iso's commands (anfs/iso): bin/iso calls iso_cli after cli.sh and table.sh, and so does
# tests/iso.bats. Each command is a cmd_iso_* function of core's lib/anfs/iso.sh, the library pmm
# and a stick writer call too, mapped onto the tool's own name here: the command line is the
# tool's, the store and the catalog the library's.

iso_cli() {
  cli_cmd list "The ISOs in the store

ISO STATUS ARCH VERSION FILE SIZE, a row for each release a file is (a file
two entries name is two rows):
  verified    its sha256 is recorded
  unverified  none is
  outdated    a release its entry has moved on from (iso prune deletes it)
  unlisted    no entry names it
  unknown     a catalog cannot be read
  partial     a download not finished
A pattern takes some: iso ls 'deb*', iso ls --file='*arm64*'; a status:
iso ls --status=outdated,unlisted. The catalog's entries, in the same
columns: iso catalog ls" \
    --table "ISO:iso STATUS:status ARCH:architecture VERSION:version FILE:file SIZE:size"
  cli_cmd pull "Download releases into the store and verify them

<id> is the newest release (found now when no iso catalog pull has), <id>@13 the
newest 13.x, <id>@13.7.0 that one; a glob over the ids each of them
('fedora*'). A file that is there is left. -n says what it would download." \
    --opt "-f --force: Download again" --opt "--arch ARCH: amd64 or arm64 (default: ANFS_ISO_ARCH)" \
    --opt "-n --dry-run: Say what would be downloaded, with no page read; download nothing" \
    --arg "iso..." --changes
  cli_cmd remove "Delete ISOs from the store

Ids (every release of it in the store), <id>@<version>, file names, or a glob
over either. The entry stays: pull fetches it again when it has a url (a file
iso catalog create copied in, or one no entry names, is gone for good). Entries of your
own: iso catalog rm. -n says what would be deleted and changes nothing." --changes \
    --opt "-n --dry-run: Say what would be deleted; change nothing" \
    --opt "-y --yes: Do not ask before deleting" --arg "stored..."
  cli_cmd path "Print a release's path in the store, there or not" \
    --opt "--arch ARCH: amd64 or arm64 (default: ANFS_ISO_ARCH)" --arg "iso" --result text
  cli_cmd prune "Delete the files in the store no entry names now

Strays and outdated releases. Refused while a catalog cannot be read, or when
there are no entries at all. -n says what would be deleted." --changes \
    --opt "-n --dry-run: Say what would be deleted; change nothing" \
    --opt "-y --yes: Do not ask before deleting"
  cli_group catalog "The catalog: the ISOs you could have (iso source: where they come from)"
  cli_cmd "catalog list" "The catalog's entries, and whether the store has each

ISO STATUS ARCH VERSION FILE SIZE (as iso ls), one row per entry and
architecture: present, unverified, missing (not in the store: iso pull),
invalid (its file name), or unresolved (a product whose release no iso catalog pull
has found yet). ISO is <org>/<id>: the catalog whose entry counts
(yours are local/). A pattern takes some (iso catalog ls 'deb*'); what the
store does not have: iso catalog ls --status=missing" \
    --table "ISO:iso STATUS:status ARCH:architecture VERSION:version FILE:file SIZE:size :name :catalog"
  cli_cmd "catalog show" "Each entry: where it is defined, its releases, files and sums

An id, or a glob over the ids. A product shows its find: steps and templates,
then per architecture the release found; a fixed entry its URLs and sum, and
the other ids that name the same file." --arg "iso..." \
    --detail "$ANFS_ISO_SHOW_DETAIL" --detail-json array
  cli_cmd "catalog create" "Add an entry of your own, from a URL or a file

In ~/.config/anfs/isos.yml, first in priority. A URL is recorded, and fetched
by pull; a file is copied into the store and pinned by its sha256. The id is
the file's name without its extension unless given." \
    --opt "--id ID: Its id" --opt "--name TEXT: A description" --opt "--arch ARCH: amd64 or arm64" \
    --opt "--sha256 HEX: Pin the content" --opt "--checksum-url URL: The publisher's checksum file" \
    --opt "-f --force: Replace the entry of that id" --arg "url-or-file"
  cli_cmd "catalog remove" "Drop entries of your own from the catalog; their files stay

Ids or a glob over them, in ~/.config/anfs/isos.yml (iso rm deletes files)." --changes \
    --opt "-n --dry-run: Say which entries would be removed; change nothing" \
    --opt "-y --yes: Do not ask before removing" --arg "iso..."
  cli_cmd "catalog pull" "Ask the publishers for each product's newest release

A product is an entry with find: steps (the pages its publisher lists its
releases in). What they say is kept (~/.cache/anfs/iso-releases.tsv), so
catalog ls, show and pull read it with no network. ISO STATUS ARCH VERSION
WAS: new, updated, same, or failed (the last release found is kept). -n says
which products it would ask about." --arg "[iso...]" \
    --opt "-n --dry-run: Say the products it would ask; read no page, keep nothing" \
    --table "ISO:iso STATUS:status ARCH:architecture VERSION:version WAS:was :file" --changes
  cli_group source "The sources: the catalog files the entries come from"
  cli_cmd "source list" "Each source's catalog file, in priority order, and its entry count

SOURCE CATALOG ENTRIES STATUS: yours (~/.config/anfs/isos.yml, source local)
first, then each source's isos/isos.yml. ok; unreadable (not a list of entries
with ids: its entries count for nothing); none yet (yours, before iso catalog create).
A source is added and removed with anfs source create|remove." \
    --table "SOURCE:source CATALOG:catalog ENTRIES:entries STATUS:status"
  cli_cmd "source path" "Print a source's catalog directory, or the one an id is in

A source (iso source ls), or an id: the directory of the catalog
whose entry counts. None: yours, ~/.config/anfs." --arg "[source]" --result text
  cli_cmd "source cd" "Change to a source's catalog directory (needs the iso shell function)

A source's isos/ directory, or the one with the catalog that defines an
id. None: yours, ~/.config/anfs (where iso catalog create writes)." --arg "[source]"
  # The tool's names for the commands: defined here, not when iso.sh is sourced, so pmm's and
  # another tool's own cmd_list and the like are never touched
  cmd_list() { _anfs_iso_list_store; }
  cmd_catalog_list() { _anfs_iso_list_catalog; }
  cmd_source_cd() { echo "iso source cd needs the iso shell function (source ~/.config/sh/10-lib/anfs.sh)" >&2; exit 1; }
  cmd_source_path() { _anfs_iso_catalog_path "$@"; }
  cmd_source_list() { cmd_iso_catalogs "$@"; }
  cmd_catalog_remove() { _anfs_iso_remove_entries "$@"; }
  cmd_catalog_pull() { cmd_iso_update "$@"; }
  cmd_catalog_show() { cmd_iso_show "$@"; }
  cmd_pull() { cmd_iso_pull "$@"; }
  cmd_catalog_create() { cmd_iso_add "$@"; }
  cmd_remove() { _anfs_iso_remove_files "$@"; }
  cmd_path() { cmd_iso_path "$@"; }
  cmd_prune() { cmd_iso_prune "$@"; }
}
