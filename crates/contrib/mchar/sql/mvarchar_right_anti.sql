-- D2129: 1C fills a register from a staging table with NOT EXISTS.
-- Leave both tables unanalyzed: the numeric key hashes, mvarchar stays
-- in the join filter. The btree scan compares only the leading column.
BEGIN;
CREATE TEMP TABLE dst (k numeric(7,0), a mvarchar(150), b mvarchar(150), UNIQUE(k,a,b));
CREATE TEMP TABLE src (LIKE dst);
INSERT INTO dst VALUES (0,'a','B');
INSERT INTO src VALUES (0,'A ','b'),(0,'a','C'),(1,'A','b'),(0,NULL,'d');

-- Bitmap scan. The first row matches across case and trailing spaces.
SAVEPOINT seed;
INSERT INTO dst SELECT * FROM src x WHERE NOT EXISTS
  (SELECT 1 FROM dst y WHERE y.k=0 AND x.a=y.a AND x.b=y.b AND x.k=y.k);
SELECT * FROM dst ORDER BY k,b;
ROLLBACK TO seed;

-- Index-only scan. Same four rows, including the NULL.
SET LOCAL enable_bitmapscan=off;
SET LOCAL enable_seqscan=off;
INSERT INTO dst SELECT * FROM src x WHERE NOT EXISTS
  (SELECT 1 FROM dst y WHERE y.k=0 AND x.a=y.a AND x.b=y.b AND x.k=y.k);
SELECT * FROM dst ORDER BY k,b;
ROLLBACK TO seed;

-- Heap scan, as on a recently vacuumed empty register.
SET LOCAL enable_bitmapscan=off;
SET LOCAL enable_indexscan=off;
INSERT INTO dst SELECT * FROM src x WHERE NOT EXISTS
  (SELECT 1 FROM dst y WHERE y.k=0 AND x.a=y.a AND x.b=y.b AND x.k=y.k);
SELECT * FROM dst ORDER BY k,b;
ROLLBACK;
