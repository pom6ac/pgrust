-- Compare psql -XqAt -v ON_ERROR_STOP=1 with the 1C 18.6 oracle (mchar in public).
BEGIN;
SET LOCAL search_path = public;
SET LOCAL standard_conforming_strings = on;
SELECT 'sample'::mvarchar LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar;
SELECT 'sample'::mvarchar LIKE 'sample',
       'a%b'::mvarchar LIKE 'A~%B'::mvarchar ESCAPE '~',
       'axb'::mvarchar NOT LIKE 'a~_b' ESCAPE '~'::mvarchar,
       'a~_x'::mvarchar NOT LIKE 'a~~~_%'::mvarchar ESCAPE '~'::mvarchar;
SELECT 'a\b'::mvarchar LIKE 'a\b'::mvarchar ESCAPE ''::mvarchar,
       'a%b'::mvarchar LIKE 'a\%b'::mvarchar ESCAPE '\'::mvarchar,
       'a_b'::mvarchar LIKE 'a😀_b'::mvarchar ESCAPE '😀'::mvarchar,
       (NULL::mvarchar NOT LIKE 'a'::mvarchar ESCAPE '~'::mvarchar) IS NULL;
SELECT encode(mvarchar_send(like_escape('a~\b\c~~d~%~_'::mvarchar,'~'::mvarchar)), 'hex'),
       encode(mvarchar_send(like_escape('Я%я_'::mvarchar,'я'::mvarchar)), 'hex'),
       like_escape('x'::mvarchar, NULL::mvarchar) IS NULL;

SELECT 'sample'::text LIKE 'sam%', 'a_b'::text LIKE 'a~_b'::text ESCAPE '~'::text,
       'axb' NOT LIKE 'a~_b' ESCAPE '~', 'A_b'::text ILIKE 'a~_b' ESCAPE '~',
       'A_b'::text NOT ILIKE 'a~_b' ESCAPE '~', 'a%b'::bytea LIKE 'a~%b'::bytea ESCAPE '~'::bytea;
SELECT 'a_b'::text SIMILAR TO 'a~_b' ESCAPE '~', 'axb' NOT SIMILAR TO 'a~_b' ESCAPE '~',
       'abc' SIMILAR TO 'a%', 'abc' NOT SIMILAR TO 'a%';

-- With two unknown arguments like_escape returns text. There is no
-- mvarchar ~~ text operator, nor is there an mvarchar ILIKE operator.
DO $$
BEGIN
    BEGIN
        PERFORM 'sample'::mvarchar LIKE 'sample' ESCAPE '~';
        RAISE EXCEPTION 'expected 42883 for mvarchar ~~ text';
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
    BEGIN
        PERFORM 'sample'::mvarchar ILIKE 'sample'::mvarchar ESCAPE '~'::mvarchar;
        RAISE EXCEPTION 'expected 42883 for mvarchar ~~* mvarchar';
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
    BEGIN
        PERFORM like_escape('x'::mvarchar, '~~'::mvarchar);
        RAISE EXCEPTION 'expected 22025 for two escape characters';
    EXCEPTION WHEN invalid_escape_sequence THEN NULL;
    END;
END
$$;

SET LOCAL search_path = pg_catalog;
DO $$
BEGIN
    PERFORM 'x'::public.mvarchar LIKE 'x'::public.mvarchar ESCAPE '~'::public.mvarchar;
    RAISE EXCEPTION 'expected 42883 with public hidden';
EXCEPTION WHEN undefined_function THEN NULL;
END
$$;
ROLLBACK;
