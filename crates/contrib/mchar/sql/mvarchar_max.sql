SELECT mvarchar_larger('a','A'),mvarchar_larger('A','a'),mvarchar_larger('Z','b'),mvarchar_larger('a',NULL) IS NULL;
SELECT max(x) FROM (VALUES (NULL::mvarchar),('а'),('Б'),('в')) AS t(x);
SELECT max(x) IS NULL FROM (VALUES (NULL::mvarchar)) AS t(x);
SELECT max(x) IS NULL FROM (VALUES (NULL::mvarchar)) AS t(x) WHERE false;
SELECT max(CAST(x AS mvarchar(500))) FROM (VALUES ('a'::mvarchar), ('A')) AS t(x);
