-- Run with psql in a test database with fasttrun installed.
-- The caller needs CREATE on public. No permanent objects survive rollback.
\set ON_ERROR_STOP on
\set VERBOSITY terse
CREATE TEMP TABLE ft_test (id int PRIMARY KEY, payload text) ON COMMIT PRESERVE ROWS;
INSERT INTO ft_test VALUES (1, repeat('x', 5000)), (2, 'second');
ANALYZE ft_test;

BEGIN;
SELECT fasttruncate('pg_temp.ft_test');
SELECT count(*) AS after_truncate FROM ft_test;
SELECT relpages, reltuples FROM pg_class WHERE oid = 'ft_test'::regclass;
ROLLBACK;

SELECT count(*) AS after_rollback FROM ft_test;
INSERT INTO ft_test VALUES (1, 'reused');
SELECT fasttruncate(NULL) IS NULL AS strict;
SELECT id, payload FROM ft_test;
SELECT fasttruncate('FT_TEST');
SELECT fasttruncate('ft_test');
SELECT count(*) AS after_reuse FROM ft_test;

CREATE TEMP TABLE "ft.Test" (i int);
INSERT INTO "ft.Test" VALUES (1);
SELECT fasttruncate('pg_temp."ft.Test"');
SELECT count(*) AS quoted FROM "ft.Test";

BEGIN;
CREATE TABLE public.ft_test (id int);
INSERT INTO public.ft_test VALUES (42);
INSERT INTO pg_temp.ft_test VALUES (3, 'temp');
SELECT fasttruncate('ft_test');
SELECT count(*) AS temp_rows FROM pg_temp.ft_test;
SAVEPOINT before_error;
\set ON_ERROR_STOP off
SELECT fasttruncate('public.ft_test');
\echo permanent :SQLSTATE
\set ON_ERROR_STOP on
ROLLBACK TO before_error;
SELECT id AS preserved FROM public.ft_test;
ROLLBACK;

\set ON_ERROR_STOP off
SELECT fasttruncate('pg_temp.ft_test_pkey');
\echo index :SQLSTATE
SELECT fasttruncate('pg_temp.ft_missing');
\echo missing :SQLSTATE
SELECT fasttruncate('pg_temp..ft_test');
\echo malformed :SQLSTATE
\set ON_ERROR_STOP on
DROP TABLE pg_temp.ft_test, pg_temp."ft.Test";
