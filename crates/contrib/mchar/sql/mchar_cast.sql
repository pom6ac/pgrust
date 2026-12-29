-- Run with psql -XqAt -v ON_ERROR_STOP=1 against mchar 2.2.2 on both servers.
BEGIN;
CREATE TEMP TABLE m8_cast (c mchar(2), v mvarchar(2), cu mchar, vu mvarchar);
INSERT INTO m8_cast DEFAULT VALUES;
UPDATE m8_cast SET c = 'x'::mvarchar;
UPDATE m8_cast SET v = 'x'::mchar;
UPDATE m8_cast SET cu = 'x '::mvarchar, vu = 'x'::mchar(3);
SELECT encode(mchar_send(c), 'hex'), encode(mvarchar_send(v), 'hex'),
       encode(mchar_send(cu), 'hex'), encode(mvarchar_send(vu), 'hex') FROM m8_cast;

-- Both cross-type assignments truncate, including a padded fixed source.
UPDATE m8_cast SET c = '😀яZ'::mvarchar(3), v = 'abc'::mchar(3),
                   cu = 'Я '::mvarchar(2), vu = 'Я '::mchar;
SELECT encode(mchar_send(c), 'hex'), encode(mvarchar_send(v), 'hex'),
       encode(mchar_send(cu), 'hex'), encode(mvarchar_send(vu), 'hex') FROM m8_cast;
UPDATE m8_cast SET c = vu, v = 'x'::mchar(3), cu = v, vu = c;
SELECT encode(mchar_send(c), 'hex'), encode(mvarchar_send(v), 'hex'),
       encode(mchar_send(cu), 'hex'), encode(mvarchar_send(vu), 'hex') FROM m8_cast;
UPDATE m8_cast SET c = NULL::mvarchar, v = NULL::mchar;
SELECT c IS NULL, v IS NULL FROM m8_cast;

-- Implicit function arguments and explicit casts.
SELECT encode(mchar_send('x '::mvarchar), 'hex'), encode(mvarchar_send('x'::mchar(2)), 'hex'),
       encode(mchar_send('abc'::mvarchar::mchar(2)), 'hex'),
       encode(mvarchar_send('abc'::mchar::mvarchar(2)), 'hex');

CREATE TEMP TABLE _Const2018 (_Fld2019 mchar(36) NOT NULL, _Fld243 numeric(7,0), _RecordKey bytea);
INSERT INTO _Const2018 VALUES ('', 0, '\x01');
UPDATE _Const2018 SET _Fld2019 = '00000000-0000-0000-0000-000000000001'::mvarchar
WHERE _RecordKey = '\x01'::bytea AND _Fld243 = CAST(0 AS numeric)
RETURNING _Fld2019;
ROLLBACK;
