-- Run with psql -XqAt -v ON_ERROR_STOP=1, with fulleq and mchar installed.
-- Exercise all overloads, including typed NULLs (an untyped pair is ambiguous).
SELECT format('SELECT %L, NULL::%s == NULL::%s, NULL::%s == %L::%s, %L::%s == NULL::%s, %L::%s == %L::%s, %L::%s == %L::%s;',
              t,t,t,t,x,t,x,t,t,x,t,x,t,x,t,y,t)
FROM (VALUES
 ('bool','true','false'), ('bytea','a','b'), ('name','a','b'),
 ('int8','1','2'), ('int2','1','2'), ('int4','1','2'), ('text','a','b'),
 ('oid','1','2'), ('xid','1','2'), ('cid','1','2'), ('oidvector','1 2','2 3'),
 ('float4','1','2'), ('float8','1','2'), ('macaddr','00:11:22:33:44:55','00:11:22:33:44:56'),
 ('inet','127.0.0.1','127.0.0.2'), ('cidr','10.0.0.0/8','11.0.0.0/8'), ('varchar','a','b'),
 ('date','2020-01-01','2020-01-02'), ('time','01:00','02:00'),
 ('timestamp','2020-01-01','2020-01-02'), ('timestamptz','2020-01-01 UTC','2020-01-02 UTC'),
 ('interval','1 day','2 days'), ('timetz','01:00+00','02:00+00'),
 ('mchar','Я','Ю'), ('mvarchar','Я','Ю')
) samples(t,x,y) ORDER BY t
\gexec
-- The reference char overload uses chareq on bpchar. Test NULL handling separately.
SELECT 'char', NULL::char == NULL::char, 'x'::char == NULL::char, NULL::char == 'x'::char;
SELECT 'Я'::mchar == 'я '::mchar, 'А '::mvarchar == 'а'::mvarchar,
       ''::mvarchar == NULL, ''::mvarchar == ' '::mvarchar;
CREATE TEMP TABLE eq_sample(id int, i int, m mchar(5), v mvarchar(5));
INSERT INTO eq_sample VALUES (1,NULL,NULL,NULL),(2,NULL,NULL,NULL),
 (3,1,'Я','Я'),(4,1,'я ','я '),(5,2,'X','X');
SELECT a.id,b.id FROM eq_sample a JOIN eq_sample b ON a.i == b.i ORDER BY 1,2;
SELECT a.id,b.id FROM eq_sample a JOIN eq_sample b ON a.m == b.m ORDER BY 1,2;
SELECT a.id,b.id FROM eq_sample a JOIN eq_sample b ON a.v == b.v ORDER BY 1,2;
DROP TABLE eq_sample;
