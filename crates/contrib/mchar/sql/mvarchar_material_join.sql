-- D1108: INSERT reads a Materialize over a nested loop with mvarchar equality.
-- Keep a large estimate on a and small ones on b and c to get that inner plan.
BEGIN;
SET LOCAL enable_mergejoin = off;
SET LOCAL enable_hashjoin = off;
CREATE TEMP TABLE a(k mvarchar);
CREATE TEMP TABLE b(k mvarchar);
CREATE TEMP TABLE c(k mvarchar);
CREATE TEMP TABLE d(k mvarchar);
INSERT INTO a VALUES ('A'),('a'),('x'),(NULL);
INSERT INTO b VALUES ('a'),('X'),(NULL);
INSERT INTO c VALUES ('A'),('x'),('x'),(NULL);
ANALYZE b;
ANALYZE c;

INSERT INTO d SELECT a.k FROM a JOIN (b JOIN c ON b.k=c.k) ON a.k=b.k;
-- Expect A, a, x, x. Order by wire bytes to separate case-insensitive ties.
SELECT k FROM d ORDER BY mvarchar_send(k);
ROLLBACK;
