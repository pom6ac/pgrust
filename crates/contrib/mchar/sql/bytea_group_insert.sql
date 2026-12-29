-- 1C tt14: the planner drops two constant bytea keys, but INSERT still reads both.
-- Run with psql -XqAt -v ON_ERROR_STOP=1. Each plan should emit the same two rows.
BEGIN;
CREATE TEMP TABLE m10_src (k int, tag bytea, ref bytea, ok boolean);
CREATE TEMP TABLE m10_dst (k int, tag bytea, ref bytea, ok boolean);
INSERT INTO m10_src VALUES
    (1,'a','b',false), (1,'a','b',true), (2,'a','b',NULL),
    (2,'a','c',true), (2,NULL,'b',true), (3,'c','b',true);

SET LOCAL enable_hashagg = off;
INSERT INTO m10_dst
SELECT k, tag, ref, bool_or(ok) FROM m10_src
WHERE tag = 'a' AND ref = 'b' GROUP BY k, tag, ref;
SELECT * FROM m10_dst ORDER BY k;
-- 1|\x61|\x62|t
-- 2|\x61|\x62|

TRUNCATE m10_dst;
SET LOCAL enable_hashagg = on;
SET LOCAL enable_sort = off;
INSERT INTO m10_dst
SELECT k, tag, ref, bool_or(ok) FROM m10_src
WHERE tag = 'a' AND ref = 'b' GROUP BY k, tag, ref;
SELECT * FROM m10_dst ORDER BY k;
ROLLBACK;
