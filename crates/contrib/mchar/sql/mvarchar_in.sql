-- A single backend reuses the same Gravity template for different long IN lists.
-- The last member and a trailing scalar parameter must both bind to the new plan.
CREATE TEMP TABLE in_names (filename mvarchar(128), partno int);
INSERT INTO in_names VALUES ('last',1), ('other',2), ('first',3), (NULL,4);
SELECT format('PREPARE in_%s AS SELECT partno FROM in_names WHERE filename IN (%s) AND partno <> $%s ORDER BY filename, partno;
               EXECUTE in_%s(%s, 2); DEALLOCATE in_%s;',
              ord, string_agg('$' || i || '::mvarchar', ',' ORDER BY i), n+1,
              ord, string_agg(CASE WHEN i=1 THEN '''first''' WHEN i=n THEN '''last'''
                                   WHEN i=2 THEN 'NULL' ELSE '''other''' END, ',' ORDER BY i), ord)
FROM (VALUES (1,100),(2,36),(3,101),(4,17),(5,16),(6,2)) AS sizes(ord,n)
CROSS JOIN LATERAL generate_series(1,n) AS g(i)
GROUP BY ord,n ORDER BY ord
\gexec
DROP TABLE in_names;
