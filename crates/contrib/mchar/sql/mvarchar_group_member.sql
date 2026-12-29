-- 1C ApprovalsAI: v disappears from grpColIdx, but the join still reads it.
BEGIN;
CREATE TEMP TABLE m(t timestamp, k bytea, v mvarchar(100));
INSERT INTO m VALUES ('2026-01-01','x','A'), ('2026-01-02','x','A');
ANALYZE m;
SELECT m.* FROM
    (SELECT k, v, max(t) AS t FROM m WHERE v IN ('A'::mvarchar) GROUP BY k,v) g
    JOIN m USING (k,v,t);
-- 2026-01-02 00:00:00|\x78|A

-- Ordered input. The first spelling of the group differs from both the
-- predicate constant and the spelling of the latest matching row.
INSERT INTO m VALUES ('2025-12-31','x','a '), ('2026-01-03','x','B'),
                     ('2026-01-04','x',NULL), ('2026-01-05','y','a');
CREATE INDEX ON m(k,v,t);
ANALYZE m;
SET LOCAL enable_seqscan = off;
SET LOCAL enable_hashagg = off;
SELECT g.k, g.v, m.t, m.v FROM
    (SELECT k, v, max(t) AS t FROM m WHERE v = 'A'::mvarchar GROUP BY k,v) g
    JOIN m USING (k,v,t) ORDER BY g.k;
-- \x78|a |2026-01-02 00:00:00|A
-- \x79|a|2026-01-05 00:00:00|a
ROLLBACK;
