SELECT 'Я'::mvarchar <> 'я '::mvarchar, 'x'::mvarchar <> 'y'::mvarchar,
       (NULL::mvarchar <> 'x'::mvarchar) IS NULL, (NULL::mvarchar <> NULL::mvarchar) IS NULL;
SELECT id FROM (VALUES (1,'a'::mvarchar,'A '::mvarchar),(2,'b','c'),(3,NULL,'x')) t(id,a,b)
GROUP BY id HAVING max(a) <> max(b) ORDER BY id;
