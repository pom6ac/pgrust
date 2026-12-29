-- D4051: a Hash Right Semi Join builds the filtered side of this 1C IN query.
-- Run with psql -XqAt -v ON_ERROR_STOP=1. Expected rows: 1|a, f, \x78|a.
SELECT * FROM (VALUES (1,'a'::mvarchar),(2,'b'),(3,'c')) a(i,v)
WHERE i IN (SELECT j FROM generate_series(1,1000) b(j))
AND v IN ('a'::mvarchar,'x'::mvarchar);

-- Leave both tables unanalyzed so the small filtered input stays under Hash.
BEGIN;
CREATE TEMP TABLE m9_src (id bytea, name mvarchar(300));
CREATE TEMP TABLE m9_ids (id bytea);
CREATE TEMP SEQUENCE m9_calls;
INSERT INTO m9_src VALUES ('x','a'), ('y','b'), ('z','c'), (NULL,'a'), ('x',NULL);

-- Empty outer: neither the effect nor the error in the build may run.
SELECT id, name FROM m9_src
WHERE id IN (SELECT id FROM m9_ids) AND name IN ('a'::mvarchar, 'b'::mvarchar)
  AND nextval('m9_calls') > 0;
SELECT is_called FROM m9_calls; -- f
SELECT id, name FROM m9_src
WHERE id IN (SELECT id FROM m9_ids) AND name IN ('a'::mvarchar, 'b'::mvarchar)
  AND 1 / (length(name) - 1) = 1;

-- Two probes match the same row. Only one copy reaches the drain.
INSERT INTO m9_ids VALUES ('x'), ('x'), ('z'), (NULL);
SELECT id, name FROM m9_src
WHERE id IN (SELECT id FROM m9_ids) AND name IN ('a'::mvarchar, 'b'::mvarchar);
-- \x78|a
ROLLBACK;
