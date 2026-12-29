-- 1C DemoApprovalsAI: a fixed-width code compared with a varying literal.
BEGIN;
CREATE TEMP TABLE _Reference85 (_IDRRef bytea, _Code mchar(9), _Marked boolean, _Folder boolean, _Fld1089 boolean);
CREATE UNIQUE INDEX ON _Reference85 (_Code, _IDRRef);
INSERT INTO _Reference85 VALUES ('b','Demo',false,true,false), ('a','DEMO',false,true,false),
    ('c','demo',true,true,false), ('d','other',false,true,false), ('e',NULL,false,true,false);
ANALYZE _Reference85;
SET LOCAL enable_seqscan = off;
SELECT T1._IDRRef FROM _Reference85 T1
WHERE (T1._Code = 'demo'::mvarchar) AND (T1._Marked = FALSE) AND (T1._Folder) = TRUE AND (T1._Fld1089 = FALSE)
ORDER BY (T1._IDRRef) LIMIT 2;
SELECT _IDRRef FROM _Reference85 WHERE 'DEMO '::mvarchar = _Code ORDER BY _IDRRef;
SELECT _IDRRef FROM _Reference85 WHERE _Code > 'demo'::mvarchar ORDER BY _IDRRef;
SELECT 'Я'::mchar(9) = 'я '::mvarchar, 'B'::mvarchar > 'a'::mchar, NULL::mchar = 'x'::mvarchar;
-- Every cross-type strategy in icase_ops, including equal keys and NULL.
SELECT i, a < b, a <= b, a = b, a >= b, a > b, b < a, b <= a, b = a, b >= a, b > a
FROM (VALUES (1,'a'::mchar,'A '::mvarchar), (2,'a','b'), (3,'b','A'), (4,NULL,'a')) t(i,a,b)
ORDER BY i;
ROLLBACK;
