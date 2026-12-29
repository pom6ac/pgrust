-- 1C ApprovalsAI: a counted Unique above an Incremental Sort with a bytea prefix.
BEGIN;
SET LOCAL enable_seqscan = off;
SET LOCAL enable_hashagg = off;
SET LOCAL enable_sort = off;
CREATE TEMP TABLE m(k bytea, n numeric(10,0), v mvarchar(20));
CREATE INDEX ON m(k);
INSERT INTO m VALUES ('abcdefgh1',2,'A'),('abcdefgh1',1,'A'),('abcdefgh2',0,'B');
ANALYZE m;
CREATE TEMP TABLE r(k bytea, n numeric(10,0), flag numeric(1,0));
INSERT INTO r SELECT DISTINCT k,n,1::numeric FROM m WHERE v <> ''::mvarchar ORDER BY 1 LIMIT 1;
SELECT * FROM r;
-- \x616263646566676831|1|1
ROLLBACK;

-- The first unbounded load takes 32 rows and reads the next prefix's first
-- row. All order words tie. Evaluating row 34 would divide by zero.
BEGIN;
SET LOCAL enable_seqscan = off;
SET LOCAL enable_hashagg = off;
SET LOCAL enable_sort = off;
CREATE TEMP TABLE m(k bytea, n integer);
CREATE INDEX ON m(k);
INSERT INTO m SELECT ('abcdefgh'||lpad(i::text,2,'0'))::bytea,i FROM generate_series(1,80) i;
ANALYZE m;
SELECT DISTINCT k, 99/(34-n) FROM m ORDER BY 1 LIMIT 1;
-- \x61626364656667683031|3
ROLLBACK;
