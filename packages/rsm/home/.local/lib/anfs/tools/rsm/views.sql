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
SELECT row_number() OVER (ORDER BY coalesce(k.window_to_at, d.created_at, ''), r.path) AS n,
  r.path, r.id, coalesce(r.blob_sha, '') AS blob, (SELECT f.fields FROM record_fields f WHERE f.path = r.path) AS fm,
  d.title, d.created_at, (SELECT g.value FROM document_generated g WHERE g.document_id = r.id AND g.key = 'at') AS generated_at,
  k.blocking_count, k.minor_count, k.coverage, k.claim_accuracy, k.docs_accuracy, k.misses_count
FROM (SELECT min(path) AS path FROM records WHERE type = 'reports' GROUP BY id) m JOIN records r ON r.path = m.path
  LEFT JOIN documents d ON d.id = r.id LEFT JOIN reports k ON k.id = r.id;

-- a value as rsm report list --json gives it (anfs_table's: a string empty is null; a count or a
-- score a number, null when absent or not one: the index keeps a field as written, text, so a
-- number is read from its text, and made JSON where the object is built: a view keeps no value's
-- JSON subtype); its columns the index's (Quire's documents and reports tables: spigot Q13)
CREATE TEMP VIEW rsm_report_list AS
SELECT n, id, fm, blob,
  nullif(title, '') AS title,
  nullif(coalesce(generated_at, created_at, ''), '') AS generated_at,
  nullif(substr(coalesce(generated_at, created_at, ''), 1, 10), '') AS day,
  blocking_count, minor_count, coverage, claim_accuracy, docs_accuracy, misses_count,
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

-- the list's JSON, a report each (rsm list --json's records: rsm list reads them in the columns its
-- declaration gives, Quire's and rsm's: anfs_rows_json): its front matter as the index keeps it,
-- every field Quire has with no word here (trinket, anfs-y3nnh), then what rsm derives over it
-- (its name, its findings' count, when it was written) and beside it (its path, url, version),
-- and its counts and scores numbers, which the index keeps as text
CREATE TEMP VIEW rsm_report_list_json AS
SELECT n, id, json_patch(CASE WHEN json_valid(fm) AND json_type(fm) = 'object' THEN fm ELSE '{}' END, json_object(
  'id', nullif(id, ''),
  'name', nullif(coalesce(title, '') || CASE WHEN title IS NOT NULL AND day IS NOT NULL THEN ', ' ELSE '' END || coalesce(day, ''), ''),
  'findings_count', CASE WHEN blocking_count IS NOT NULL OR minor_count IS NOT NULL
    THEN coalesce(CAST(blocking_count AS INTEGER), 0) + coalesce(CAST(minor_count AS INTEGER), 0) END,
  'coverage', json(coverage),
  'generated_at', generated_at,
  'blocking_count', json(blocking_count),
  'minor_count', json(minor_count),
  'claim_accuracy', json(claim_accuracy),
  'docs_accuracy', json(docs_accuracy),
  'misses_count', json(misses_count),
  'path', nullif(path, ''),
  'url', nullif(url, ''),
  'version', nullif(blob, ''))) AS json
FROM rsm_report_list_num;
