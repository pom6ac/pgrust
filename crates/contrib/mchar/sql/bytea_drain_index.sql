-- D2129: Hash Right Join below a Nested Loop Left Join with an independent
-- btree scan on c. Keep c unanalyzed and give b more rows than a.
BEGIN;
CREATE TEMP TABLE a(k bytea);
CREATE TEMP TABLE b(k bytea);
CREATE TEMP TABLE c(g numeric PRIMARY KEY, k bytea, ok boolean);
INSERT INTO a VALUES ('x');
INSERT INTO b VALUES ('x'), ('z'), ('z'), ('q');
INSERT INTO b SELECT NULL FROM generate_series(1, 30);
INSERT INTO c VALUES (0, 'x', true);
ANALYZE a;
ANALYZE b;

-- Matched probe row and matching index entry: \x78|\x78|t
SELECT a.k, b.k, c.ok FROM a
LEFT JOIN b ON a.k = b.k
LEFT JOIN c ON c.k = a.k AND c.g = 0
LIMIT 1;

-- Unmatched build row, empty index scan: \x70||
UPDATE a SET k = 'p';
SELECT a.k, b.k, c.ok FROM a
LEFT JOIN b ON a.k = b.k
LEFT JOIN c ON c.k = a.k AND c.g = 1
LIMIT 1;
ROLLBACK;
