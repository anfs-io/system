-- rsm's views over dsm's index (scholar, anfs-9w5zq): a store's reports, rsm report list's rows,
-- run by SQLite wherever the index is (dsm record list --view rsm on disk, dsmd over its snapshot,
-- which anfsd forwards dsm.record.list {view: rsm} to). Read with the store's temp.dsm_params
-- (source, store, url); every table here is TEMP: the index is never written.
--
-- A report is a record of type reports (Quire's document of kind report, rsm's): the first record of each
-- id, by path. Its name is derived, never stored: its title, then the date of generated.at (else
-- created_at), "Release notes, 2026-12-29"; when it was written, generated_at, is generated.at (else
-- created_at) whole. The order is rsm's, oldest first: by its window's end (else when it was
-- written), then its path.

CREATE TEMP TABLE rsm_reports AS
SELECT row_number() OVER (ORDER BY coalesce(r.front_matter ->> '$.window_to_at', r.front_matter ->> '$.created_at', ''), r.path) AS n,
  r.path, r.id, coalesce(r.blob_sha, '') AS blob, r.front_matter AS fm
FROM (SELECT min(path) AS path FROM records WHERE type = 'reports' GROUP BY id) m JOIN records r ON r.path = m.path;

-- a value of the front matter as rsm report list --json gives it (anfs_table's: a string empty is
-- null; a count or a score a number, null when absent or not one: the index keeps a scalar as text
-- or as a number, as YAML parsed it, so a number is read from its text, and made JSON where the
-- object is built: a view keeps no value's JSON subtype)
CREATE TEMP VIEW rsm_report_list AS
SELECT n, id, fm, blob,
  nullif(CAST(fm ->> '$.title' AS TEXT), '') AS title,
  nullif(coalesce(CAST(fm ->> '$.generated.at' AS TEXT), CAST(fm ->> '$.created_at' AS TEXT), ''), '') AS generated_at,
  nullif(substr(coalesce(CAST(fm ->> '$.generated.at' AS TEXT), CAST(fm ->> '$.created_at' AS TEXT), ''), 1, 10), '') AS day,
  CAST(fm ->> '$.blocking_count' AS TEXT) AS blocking_count,
  CAST(fm ->> '$.minor_count' AS TEXT) AS minor_count,
  CAST(fm ->> '$.coverage' AS TEXT) AS coverage,
  CAST(fm ->> '$.claim_accuracy' AS TEXT) AS claim_accuracy,
  CAST(fm ->> '$.docs_accuracy' AS TEXT) AS docs_accuracy,
  CAST(fm ->> '$.misses_count' AS TEXT) AS misses_count,
  (SELECT value FROM dsm_params WHERE key = 'source') || path AS path,
  coalesce((SELECT value FROM dsm_params WHERE key = 'url') || '/reports/' || id, '') AS url
FROM rsm_reports;

CREATE TEMP VIEW rsm_report_list_num AS
SELECT n, id, fm, blob, title, generated_at, day, path, url,
  CASE WHEN blocking_count GLOB '[0-9]*' AND json_valid(blocking_count) THEN blocking_count END AS blocking_count,
  CASE WHEN minor_count GLOB '[0-9]*' AND json_valid(minor_count) THEN minor_count END AS minor_count,
  CASE WHEN coverage GLOB '[0-9]*' AND json_valid(coverage) THEN coverage END AS coverage,
  CASE WHEN claim_accuracy GLOB '[0-9]*' AND json_valid(claim_accuracy) THEN claim_accuracy END AS claim_accuracy,
  CASE WHEN docs_accuracy GLOB '[0-9]*' AND json_valid(docs_accuracy) THEN docs_accuracy END AS docs_accuracy,
  CASE WHEN misses_count GLOB '[0-9]*' AND json_valid(misses_count) THEN misses_count END AS misses_count
FROM rsm_report_list;

CREATE TEMP VIEW rsm_report_list_json AS
SELECT n, id, json_object(
  'id', nullif(id, ''),
  'name', nullif(coalesce(title, '') || CASE WHEN title IS NOT NULL AND day IS NOT NULL THEN ', ' ELSE '' END || coalesce(day, ''), ''),
  'entry', nullif(CAST(fm ->> '$.entry' AS TEXT), ''),
  'findings_count', CASE WHEN blocking_count IS NOT NULL OR minor_count IS NOT NULL
    THEN coalesce(CAST(blocking_count AS INTEGER), 0) + coalesce(CAST(minor_count AS INTEGER), 0) END,
  'coverage', json(coverage),
  'title', title,
  'report_definition', nullif(CAST(fm ->> '$.report_definition' AS TEXT), ''),
  'space_id', nullif(CAST(fm ->> '$.space_id' AS TEXT), ''),
  'store_id', nullif(CAST(fm ->> '$.store_id' AS TEXT), ''),
  'audience', nullif(CAST(fm ->> '$.audience' AS TEXT), ''),
  'window_from_at', nullif(CAST(fm ->> '$.window_from_at' AS TEXT), ''),
  'window_to_at', nullif(CAST(fm ->> '$.window_to_at' AS TEXT), ''),
  'generated_at', generated_at,
  'blocking_count', json(blocking_count),
  'minor_count', json(minor_count),
  'claim_accuracy', json(claim_accuracy),
  'docs_accuracy', json(docs_accuracy),
  'misses_count', json(misses_count),
  'item_ids', json(CASE json_type(fm, '$.item_ids') WHEN 'array' THEN
    (SELECT json_group_array(CAST(e.value AS TEXT)) FROM json_each(fm, '$.item_ids') e WHERE CAST(e.value AS TEXT) <> '') ELSE '[]' END),
  'done_item_ids', json(CASE json_type(fm, '$.done_item_ids') WHEN 'array' THEN
    (SELECT json_group_array(CAST(e.value AS TEXT)) FROM json_each(fm, '$.done_item_ids') e WHERE CAST(e.value AS TEXT) <> '') ELSE '[]' END),
  'dropped_item_ids', json(CASE json_type(fm, '$.dropped_item_ids') WHEN 'array' THEN
    (SELECT json_group_array(CAST(e.value AS TEXT)) FROM json_each(fm, '$.dropped_item_ids') e WHERE CAST(e.value AS TEXT) <> '') ELSE '[]' END),
  'added_item_ids', json(CASE json_type(fm, '$.added_item_ids') WHEN 'array' THEN
    (SELECT json_group_array(CAST(e.value AS TEXT)) FROM json_each(fm, '$.added_item_ids') e WHERE CAST(e.value AS TEXT) <> '') ELSE '[]' END),
  'path', nullif(path, ''),
  'url', nullif(url, ''),
  'version', nullif(blob, '')) AS json
FROM rsm_report_list_num;
