-- wim's rules as SQL views over dsm's index (anfs-sujq3 Q2 b): what is derived of a store's items
-- (FORMAT.md 7, 7.1: progress from the indexed commits, the blocked-by graph, what waits on the
-- person), run by SQLite wherever the index is (dsm record list --sql: read-only, safe mode), the
-- list's rows and JSON emitted by SQLite itself. Read with the store's temp.dsm_params (source,
-- store, url) and temp.itm_ext (below), which wim's load writes first; then the query's
-- statements (_wim_views). Every table here is TEMP: the index is never written.
--
-- THE RULES (graph.sh's words; the awk there keeps them for validate and the writes). An item is
-- open while its state's category is not done or dropped (itm_cat's; else Quire's names). A
-- blocked_by_ids entry is satisfied when the item it names is done or dropped; an entry that names no item of the store is never satisfied unless
-- itm_ext says it names another store's done or dropped item (X), or this store's own, qualified
-- (R: read as its id). blocked: an open item with an unsatisfied entry. depth (an open item's):
-- the longest chain of open items before it, an unsatisfied entry of no item of the store one
-- step. unblocks_count (an open item's): the open items that wait on it, directly or through
-- others. blocks: the items whose blocked_by_ids names it, as written, in the items' order.
-- Progress: the commits whose Dsm-Item: is its id, in the counted repos its repo_names: names
-- (else all): merged on a default branch, unmerged on another; the branches named for it; active
-- (a branch, or a commit not merged), else merged; a rollup record's (an epic's) is n/m, the
-- records under it done or dropped of all, and it is done when they all are (crag Q5).

-- the store's values (dsm's) and the entries wim resolved in other stores
CREATE TEMP TABLE IF NOT EXISTS itm_ext(entry TEXT PRIMARY KEY, kind TEXT, own TEXT);
-- each store's workflow states and their categories (its quire.yml: egret, anfs-ucbxp), by its
-- source, when wim gives them: a store whose rows it lacks is read by Quire's state names (done
-- and dropped closed), as the store engine's own view read is (dsmd's: anfs-fk6i1 teaches it)
CREATE TEMP TABLE IF NOT EXISTS itm_cat(source TEXT, state TEXT, category TEXT, n INTEGER, PRIMARY KEY (source, state));
-- what can start: the store's last state of the open category, in its order (Quire's: ready)
CREATE TEMP VIEW itm_queue AS SELECT coalesce((SELECT c.state FROM itm_cat c
  WHERE c.source = (SELECT value FROM dsm_params WHERE key = 'source') AND c.category = 'open' ORDER BY c.n DESC LIMIT 1), 'ready') AS state;

-- the items: the first record of each id, by path (n: its place); their fields as wim reads them,
-- from the index's items table and its lists' (Quire's columns: spigot Q13): none "", a list its
-- entries joined by a blank (each entry's newlines and tabs blanks), else its text (a title's
-- newlines blanks)
CREATE TEMP TABLE itm_kv AS
SELECT r.path,
  coalesce(i.state, '') AS state, coalesce(i.kind, '') AS kind, coalesce(replace(i.title, char(10), ' '), '') AS title,
  coalesce(i.unit_id, '') AS unit_id,
  coalesce((SELECT group_concat(replace(replace(x.blocked_by_id, char(10), ' '), char(9), ' '), ' ')
    FROM (SELECT blocked_by_id FROM item_blocked_by WHERE item_id = i.id ORDER BY position) x), '') AS blocked_by,
  coalesce((SELECT group_concat(x.value, ' ') FROM (SELECT value FROM item_needs WHERE item_id = i.id ORDER BY position) x), '') AS needs,
  coalesce(i.created_at, '') AS created_at, coalesce(i.closed_at, '') AS closed_at, coalesce(i.priority, '') AS priority,
  coalesce((SELECT group_concat(replace(replace(x.value, char(10), ' '), char(9), ' '), ' ')
    FROM (SELECT value FROM item_tags WHERE item_id = i.id ORDER BY position) x), '') AS tags,
  coalesce((SELECT group_concat(replace(replace(x.value, char(10), ' '), char(9), ' '), ' ')
    FROM (SELECT value FROM item_repo_names WHERE item_id = i.id ORDER BY position) x), '') AS repo_names,
  coalesce(i.epic_id, '') AS epic_id, coalesce(i.parent_id, '') AS parent_id
FROM records r JOIN items i ON i.id = r.id
WHERE r.type = 'items';
CREATE UNIQUE INDEX temp.itm_kv_path ON itm_kv(path);
CREATE TEMP TABLE itm_stored AS
SELECT row_number() OVER (ORDER BY r.path) AS n, r.path, r.id, coalesce(r.name, '') AS name,
  coalesce(r.blob_sha, '') AS blob, r.markers, r.done_tasks_count, r.tasks_count,
  (SELECT f.fields FROM record_fields f WHERE f.path = r.path) AS fm,
  coalesce(v.state, '') AS state, coalesce(v.kind, '') AS kind, coalesce(v.title, '') AS title,
  coalesce(v.unit_id, '') AS unit_id, coalesce(v.blocked_by, '') AS blocked_by, coalesce(v.needs, '') AS needs,
  coalesce(v.created_at, '') AS created_at, coalesce(v.closed_at, '') AS closed_at, coalesce(v.priority, '') AS priority,
  coalesce(v.tags, '') AS tags, coalesce(v.repo_names, '') AS repo_names,
  coalesce(v.epic_id, '') AS epic_id, coalesce(v.parent_id, '') AS parent_id,
  (CASE WHEN EXISTS (SELECT 1 FROM itm_cat c WHERE c.source = (SELECT value FROM dsm_params WHERE key = 'source'))
     THEN coalesce((SELECT c.category FROM itm_cat c WHERE c.source = (SELECT value FROM dsm_params WHERE key = 'source')
       AND c.state = coalesce(v.state, '')), 'open') NOT IN ('done', 'dropped')
     ELSE coalesce(v.state, '') NOT IN ('done', 'dropped') END) AS open
FROM (SELECT min(path) AS path FROM records WHERE type = 'items' GROUP BY id) m
  JOIN records r ON r.path = m.path LEFT JOIN itm_kv v ON v.path = r.path;
CREATE UNIQUE INDEX temp.itm_stored_id ON itm_stored(id);

-- What Quire's declarations derive (crag Q2, Q5), never written. The kinds with the rollup
-- capability (item.yml's capabilities.rollup.kinds) are wim's rows; a store engine with none
-- (dsmd) reads Quire's own (epic), as it reads Quire's state names until rocket (anfs-fk6i1). The
-- fields are the ones these views read: epic_id inherits through parent_id (x-quire-inherit), and
-- a record is under (capabilities.rollup.under) its epic_id, its own or inherited, else its
-- parent_id
CREATE TEMP TABLE IF NOT EXISTS itm_rollup(source TEXT, kind TEXT, PRIMARY KEY (source, kind));
CREATE TEMP TABLE itm_rk AS
SELECT kind FROM itm_rollup WHERE source = (SELECT value FROM dsm_params WHERE key = 'source')
UNION SELECT 'epic' WHERE NOT EXISTS (SELECT 1 FROM itm_rollup WHERE source = (SELECT value FROM dsm_params WHERE key = 'source'));
-- the epic an item with none of its own inherits: the first up its parent_id chain that has one
CREATE TEMP TABLE itm_inherit AS
WITH RECURSIVE ch(id, node, k) AS (
  SELECT s.id, s.parent_id, 1 FROM itm_stored s
  WHERE s.epic_id = '' AND s.parent_id <> '' AND s.kind NOT IN (SELECT kind FROM itm_rk)
  UNION ALL
  SELECT ch.id, p.parent_id, ch.k + 1 FROM ch JOIN itm_stored p ON p.id = ch.node
  WHERE p.epic_id = '' AND p.parent_id <> '' AND ch.k < 64)
SELECT ch.id, min(p.epic_id) AS epic_id FROM ch JOIN itm_stored p ON p.id = ch.node WHERE p.epic_id <> '' GROUP BY ch.id;
CREATE UNIQUE INDEX temp.itm_inherit_id ON itm_inherit(id);
-- the record each is under (one each: a tree), and each rollup record's: the records under it, of
-- no rollup kind (total), and those done or dropped (closed)
CREATE TEMP TABLE itm_up AS
SELECT s.id, coalesce(nullif(s.epic_id, ''), h.epic_id, nullif(s.parent_id, '')) AS up
FROM itm_stored s LEFT JOIN itm_inherit h ON h.id = s.id
WHERE coalesce(nullif(s.epic_id, ''), h.epic_id, nullif(s.parent_id, '')) IS NOT NULL;
CREATE INDEX temp.itm_up_up ON itm_up(up);
CREATE TEMP TABLE itm_rollups AS
WITH RECURSIVE dn(root, id, k) AS (
  SELECT id, id, 0 FROM itm_stored WHERE kind IN (SELECT kind FROM itm_rk)
  UNION
  SELECT dn.root, u.id, dn.k + 1 FROM dn JOIN itm_up u ON u.up = dn.id WHERE dn.k < 64 AND u.id <> dn.root)
SELECT dn.root AS id, count(DISTINCT dn.id) AS total, count(DISTINCT CASE WHEN NOT s.open THEN dn.id END) AS closed
FROM dn JOIN itm_stored s ON s.id = dn.id WHERE dn.k > 0 AND s.kind NOT IN (SELECT kind FROM itm_rk) GROUP BY dn.root;
CREATE UNIQUE INDEX temp.itm_rollups_id ON itm_rollups(id);
-- the items as the views read them: a rollup record of an open state with records under it, all
-- done or dropped, is done (the store's first state of the done category), derived
CREATE TEMP TABLE itm_items AS
SELECT s.n, s.path, s.id, s.name, s.blob, s.markers, s.done_tasks_count, s.tasks_count, s.fm,
  CASE WHEN d.done THEN coalesce((SELECT c.state FROM itm_cat c WHERE c.source = (SELECT value FROM dsm_params WHERE key = 'source')
    AND c.category = 'done' ORDER BY c.n LIMIT 1), 'done') ELSE s.state END AS state,
  s.kind, s.title, s.unit_id, s.blocked_by, s.needs, s.created_at, s.closed_at, s.priority, s.tags, s.repo_names,
  s.epic_id, s.parent_id, coalesce(nullif(s.epic_id, ''), h.epic_id, '') AS effective_epic_id,
  CASE WHEN d.rollup THEN CAST(coalesce(r.total, 0) AS TEXT) ELSE '' END AS rollup_count,
  CASE WHEN d.rollup THEN CAST(coalesce(r.closed, 0) AS TEXT) ELSE '' END AS rollup_done_count,
  (s.open AND NOT d.done) AS open
FROM itm_stored s LEFT JOIN itm_inherit h ON h.id = s.id LEFT JOIN itm_rollups r ON r.id = s.id
  JOIN (SELECT x.id, (x.kind IN (SELECT kind FROM itm_rk)) AS rollup,
      (x.kind IN (SELECT kind FROM itm_rk) AND x.open AND coalesce(y.total, 0) > 0 AND y.closed = y.total) AS done
    FROM itm_stored x LEFT JOIN itm_rollups y ON y.id = x.id) d ON d.id = s.id
ORDER BY s.n;
CREATE UNIQUE INDEX temp.itm_items_id ON itm_items(id);

-- each blocked_by_ids entry as written (its words): the item, its place, the entry's
CREATE TEMP TABLE itm_entries AS
WITH RECURSIVE sp(id, n, rest, e, k) AS (
  SELECT id, n, blocked_by || ' ', NULL, 0 FROM itm_items WHERE blocked_by <> ''
  UNION ALL
  SELECT id, n, substr(rest, instr(rest, ' ') + 1), substr(rest, 1, instr(rest, ' ') - 1), k + 1 FROM sp WHERE rest <> '')
SELECT id, n, k, e FROM sp WHERE e <> '';
CREATE INDEX temp.itm_entries_e ON itm_entries(e, n, k);

-- the graph's edges, an entry once an item (this store's own, qualified, read as its id): x
-- blocked by e; known, e an item of the store; open, e's; ext, another store's done or dropped
CREATE TEMP TABLE itm_edges AS
SELECT g.x, g.e, (i.id IS NOT NULL) AS known, coalesce(i.open, 0) AS open,
  (i.id IS NULL AND EXISTS (SELECT 1 FROM itm_ext t WHERE t.entry = g.e AND t.kind = 'X')) AS ext
FROM (SELECT DISTINCT x.id AS x, coalesce(t.own, x.e) AS e
  FROM itm_entries x LEFT JOIN itm_ext t ON t.entry = x.e AND t.kind = 'R') g
  LEFT JOIN itm_items i ON i.id = g.e;
CREATE INDEX temp.itm_edges_x ON itm_edges(x);
-- an open item's open predecessors (not itself): what it waits on
CREATE TEMP TABLE itm_pred AS
SELECT g.x, g.e FROM itm_edges g JOIN itm_items i ON i.id = g.x AND i.open WHERE g.known AND g.open AND g.e <> g.x;
CREATE INDEX temp.itm_pred_x ON itm_pred(x);
CREATE INDEX temp.itm_pred_e ON itm_pred(e);
-- unsatisfied entries (an open item, or no item of the store and not another's done one); those
-- of no item, one step of depth each item
CREATE TEMP TABLE itm_unsat AS
SELECT x, e, known FROM itm_edges WHERE (known AND open) OR (NOT known AND NOT ext);
CREATE INDEX temp.itm_unsat_x ON itm_unsat(x);
CREATE TEMP TABLE itm_xd AS SELECT DISTINCT x FROM itm_unsat WHERE NOT known;
CREATE UNIQUE INDEX temp.itm_xd_x ON itm_xd(x);
-- the entries of no item of the store that wim has not resolved: another store's, or none
CREATE TEMP VIEW itm_unknown AS
SELECT DISTINCT x.e AS entry FROM itm_entries x
WHERE NOT EXISTS (SELECT 1 FROM itm_items i WHERE i.id = x.e) AND NOT EXISTS (SELECT 1 FROM itm_ext t WHERE t.entry = x.e);

-- depth: the longest chain of open items before an open item (a simple chain: a loop once)
CREATE TEMP TABLE itm_depth AS
WITH RECURSIVE ch(root, node, len, seen) AS (
  SELECT id, id, 0, ' ' || id || ' ' FROM itm_items WHERE open
  UNION ALL
  SELECT ch.root, p.e, ch.len + 1, ch.seen || p.e || ' ' FROM ch JOIN itm_pred p ON p.x = ch.node
  WHERE instr(ch.seen, ' ' || p.e || ' ') = 0)
SELECT root AS id, max(len + (node IN itm_xd)) AS depth FROM ch GROUP BY root;
CREATE UNIQUE INDEX temp.itm_depth_id ON itm_depth(id);
-- unblocks_count: the open items waiting on an open item, directly or through others
CREATE TEMP TABLE itm_unblocks AS
WITH RECURSIVE re(root, node) AS (
  SELECT id, id FROM itm_items WHERE open
  UNION
  SELECT re.root, p.x FROM re JOIN itm_pred p ON p.e = re.node)
SELECT root AS id, count(*) - 1 AS unblocks FROM re GROUP BY root;
CREATE UNIQUE INDEX temp.itm_unblocks_id ON itm_unblocks(id);
-- blocks: what names it in blocked_by_ids, as written, in the items' order
CREATE TEMP TABLE itm_blocks AS
SELECT e AS id, group_concat(id, ' ') AS blocks, json_group_array(id) AS blocks_json
FROM (SELECT e, id FROM itm_entries ORDER BY e, n, k) GROUP BY e;
CREATE UNIQUE INDEX temp.itm_blocks_id ON itm_blocks(id);

-- progress: each commit naming an item (in its repos), in the store's order of them
CREATE TEMP TABLE itm_commits AS
SELECT i.id, rp.name AS repo, c.short_sha, c.merged, c.subject, rp.position AS rpos, c.position AS cpos, x.position AS xpos
FROM commit_items x JOIN itm_items i ON i.id = x.record_id
  JOIN commits c ON c.repo_path = x.repo_path AND c.sha = x.commit_sha
  JOIN repos rp ON rp.path = x.repo_path AND rp.counted = 1
WHERE x.kind = 'id' AND (i.repo_names = '' OR instr(' ' || i.repo_names || ' ', ' ' || rp.name || ' ') > 0);
CREATE TEMP TABLE itm_progress AS
SELECT id, sum(merged = 1) AS merged, sum(merged <> 1) AS unmerged,
  group_concat(repo || '@' || short_sha, ' ') AS commits, json_group_array(repo || '@' || short_sha) AS commits_json
FROM (SELECT * FROM itm_commits ORDER BY id, rpos, merged DESC, cpos, xpos) GROUP BY id;
CREATE UNIQUE INDEX temp.itm_progress_id ON itm_progress(id);
CREATE TEMP TABLE itm_branches AS
SELECT id, group_concat(word, ' ') AS branches, json_group_array(word) AS branches_json FROM (
  SELECT b.record_id AS id, rp.name || ':' || b.branch_name AS word, min(rp.position * 1000000 + br.position) AS o
  FROM branch_records b JOIN branches br ON br.repo_path = b.repo_path AND br.name = b.branch_name
    JOIN repos rp ON rp.path = b.repo_path AND rp.counted = 1
    JOIN itm_items i ON i.id = b.record_id
  WHERE i.repo_names = '' OR instr(' ' || i.repo_names || ' ', ' ' || rp.name || ' ') > 0
  GROUP BY b.record_id, word ORDER BY b.record_id, o) GROUP BY id;
CREATE UNIQUE INDEX temp.itm_branches_id ON itm_branches(id);
-- the commits naming a row of a unit's catalog (<unit>#<slug>): counted by wim's catalogs
-- (items.sh, _wim_progress), which the index does not hold
CREATE TEMP VIEW itm_row_commits AS
SELECT x.record_id FROM commit_items x JOIN repos rp ON rp.path = x.repo_path AND rp.counted = 1
WHERE x.kind = 'row' AND substr(x.record_id, 1, instr(x.record_id, '#') - 1) IN (SELECT id FROM records WHERE type = 'units');

-- the list: each item's values, as words; fm its front matter as written
CREATE TEMP VIEW itm_list AS
SELECT i.n, i.id, i.name, i.kind, i.state, i.fm,
  CASE WHEN i.rollup_count <> '' THEN i.rollup_done_count || '/' || i.rollup_count
    WHEN b.id IS NOT NULL OR coalesce(p.unmerged, 0) > 0 THEN 'active' WHEN coalesce(p.merged, 0) > 0 THEN 'merged' ELSE '' END AS progress,
  i.unit_id, i.title, (SELECT value FROM dsm_params WHERE key = 'source') || i.path AS path, i.needs,
  replace(coalesce(i.markers ->> '$."Needs the person".text', ''), char(10), ' ') AS needs_line,
  coalesce(CAST(i.markers ->> '$."Needs the person".line' AS TEXT), '') AS needs_at,
  i.blocked_by AS blocked_by_ids, coalesce(k.blocks, '') AS blocks, k.blocks_json, i.created_at, i.closed_at, i.priority,
  i.tags, i.repo_names, coalesce(p.merged, 0) AS merged, coalesce(p.unmerged, 0) AS unmerged,
  coalesce(b.branches, '') AS branches, b.branches_json, coalesce(p.commits, '') AS commits, p.commits_json,
  CASE WHEN i.tasks_count IS NOT NULL THEN coalesce(CAST(i.done_tasks_count AS TEXT), '') ELSE '' END AS done_tasks_count,
  coalesce(CAST(i.tasks_count AS TEXT), '') AS tasks_count,
  coalesce((SELECT value FROM dsm_params WHERE key = 'url') || '/items/' || i.id, '') AS url,
  coalesce((SELECT value FROM dsm_params WHERE key = 'store'), '') AS store,
  CASE WHEN i.open AND EXISTS (SELECT 1 FROM itm_unsat u WHERE u.x = i.id) THEN 'true' ELSE 'false' END AS blocked,
  CASE WHEN i.open THEN CAST(coalesce(d.depth, 0) AS TEXT) ELSE '' END AS depth,
  CASE WHEN i.open THEN CAST(coalesce(u.unblocks, 0) AS TEXT) ELSE '' END AS unblocks_count,
  i.blob AS version, i.epic_id, i.parent_id, i.effective_epic_id, i.rollup_count, i.rollup_done_count
FROM itm_items i
  LEFT JOIN itm_progress p ON p.id = i.id LEFT JOIN itm_branches b ON b.id = i.id
  LEFT JOIN itm_blocks k ON k.id = i.id LEFT JOIN itm_depth d ON d.id = i.id LEFT JOIN itm_unblocks u ON u.id = i.id;

-- the list's JSON, an item each (wim list --json's records: wim list reads them in the columns its
-- declaration gives, Quire's and wim's: anfs_rows_sql): its front matter as the index keeps it,
-- every field Quire has or will have with no word here (trinket, anfs-y3nnh), then what wim
-- derives over it (its state, a rollup record's; its title one line, needs a word, priority a
-- number, which the index keeps as text) and beside it (a string empty is null, a list's words an
-- array, a number a number)
CREATE TEMP VIEW itm_list_json AS
SELECT n, id, json_patch(CASE WHEN json_valid(fm) AND json_type(fm) = 'object' THEN fm ELSE '{}' END,
  json_object('id', nullif(id, ''), 'name', nullif(name, ''), 'state', nullif(state, ''),
  'title', nullif(title, ''), 'needs', nullif(needs, ''),
  'priority', CASE WHEN priority GLOB '[0-9]*' AND json_valid(priority) THEN json(priority) ELSE nullif(priority, '') END,
  'progress', nullif(progress, ''), 'path', nullif(path, ''), 'needs_line', nullif(needs_line, ''),
  'needs_at', CAST(nullif(needs_at, '') AS INTEGER), 'blocks', json(coalesce(blocks_json, '[]')),
  'merged', merged, 'unmerged', unmerged, 'branches', json(coalesce(branches_json, '[]')),
  'commits', json(coalesce(commits_json, '[]')), 'done_tasks_count', json(nullif(done_tasks_count, '')),
  'tasks_count', json(nullif(tasks_count, '')), 'url', nullif(url, ''), 'store', nullif(store, ''),
  'blocked', json(blocked), 'depth', json(nullif(depth, '')), 'unblocks_count', json(nullif(unblocks_count, '')),
  'version', nullif(version, ''), 'effective_epic_id', nullif(effective_epic_id, ''),
  'rollup_count', json(nullif(rollup_count, '')), 'rollup_done_count', json(nullif(rollup_done_count, '')))) AS json
FROM itm_list;

-- the units (wim list --kind unit's rows, its JSON: the view wim.units, anfs-a58qo): the first record of
-- each id, by path; its state and objective as wim reads them (an array's items joined by a
-- blank, an objective's newlines blanks); its items, those open (not done or dropped) and done
-- (done or dropped), each a number as text, as wim list --kind unit --json gives them; over its
-- front matter as the index keeps it (Quire's fields of a unit: trinket, anfs-y3nnh)
CREATE TEMP VIEW itm_unit_list_json AS
SELECT u.n, u.id, json_patch(CASE WHEN json_valid(u.fm) AND json_type(u.fm) = 'object' THEN u.fm ELSE '{}' END,
  json_object('id', nullif(u.id, ''), 'state', nullif(u.state, ''),
  'items', CAST(coalesce(c.items, 0) AS TEXT), 'open', CAST(coalesce(c.open, 0) AS TEXT),
  'done', CAST(coalesce(c.done, 0) AS TEXT), 'objective', nullif(u.objective, ''), 'kind', 'unit',
  'path', nullif((SELECT value FROM dsm_params WHERE key = 'source') || u.path, ''),
  'url', nullif(coalesce((SELECT value FROM dsm_params WHERE key = 'url') || '/units/' || u.id, ''), ''))) AS json
FROM (SELECT row_number() OVER (ORDER BY r.path) AS n, r.path, r.id,
    (SELECT f.fields FROM record_fields f WHERE f.path = r.path) AS fm,
    coalesce(k.state, '') AS state, replace(coalesce(k.objective, ''), char(10), ' ') AS objective
  FROM (SELECT min(path) AS path FROM records WHERE type = 'units' GROUP BY id) m JOIN records r ON r.path = m.path
    LEFT JOIN units k ON k.id = r.id) u
  LEFT JOIN (SELECT unit_id, count(*) AS items, sum(open) AS open, sum(NOT open) AS done FROM itm_items
    WHERE unit_id <> '' GROUP BY unit_id) c ON c.unit_id = u.id;
