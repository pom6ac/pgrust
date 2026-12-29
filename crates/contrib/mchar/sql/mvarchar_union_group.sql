-- D1486: INSERT drains both arms. Keep GroupAggregate over a full Sort.
BEGIN;
SET LOCAL enable_hashagg = off;
CREATE TEMP TABLE m(k mvarchar(100));
CREATE TEMP TABLE r(k mvarchar(100), n numeric(12,0));
INSERT INTO m VALUES ('A'), ('B'), ('B');
INSERT INTO r
SELECT k, 1::numeric(12,0) FROM m
UNION ALL SELECT k, count(*) FROM m GROUP BY k;
-- A|1 twice, B|1 twice and B|2 once.
SELECT * FROM r ORDER BY k, n;
ROLLBACK;

-- An index supplies the bytea prefix (Incremental Sort on the remaining key).
BEGIN;
SET LOCAL enable_hashagg = off;
SET LOCAL enable_sort = off;
CREATE TEMP TABLE m(tag bytea, k mvarchar(100));
CREATE INDEX ON m(tag);
CREATE TEMP TABLE r(tag bytea, k mvarchar(100), n numeric(12,0));
INSERT INTO m VALUES ('x','A'), ('y','B'), ('y','B');
INSERT INTO r
SELECT tag, k, 0::numeric(12,0) FROM m
UNION ALL SELECT tag, k, count(*) FROM m GROUP BY tag, k;
SELECT * FROM r ORDER BY tag, n;
ROLLBACK;
