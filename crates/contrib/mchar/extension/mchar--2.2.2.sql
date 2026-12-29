-- Partial 1C surface. Only mvarchar has pattern support.
CREATE FUNCTION mchartypmod_in(cstring[]) RETURNS integer
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchartypmod_out(integer) RETURNS cstring
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;

CREATE TYPE mchar;
CREATE FUNCTION mchar_in(cstring, oid, integer) RETURNS mchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_out(mchar) RETURNS cstring
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_recv(internal, oid, integer) RETURNS mchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_send(mchar) RETURNS bytea
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE TYPE mchar (
  INPUT = mchar_in, OUTPUT = mchar_out, RECEIVE = mchar_recv, SEND = mchar_send,
  TYPMOD_IN = mchartypmod_in, TYPMOD_OUT = mchartypmod_out,
  INTERNALLENGTH = variable, STORAGE = extended
);
CREATE FUNCTION mchar(mchar, integer, boolean) RETURNS mchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE CAST (mchar AS mchar) WITH FUNCTION mchar(mchar, integer, boolean) AS IMPLICIT;
CREATE FUNCTION length(mchar) RETURNS integer
  AS 'MODULE_PATHNAME', 'mchar_length' LANGUAGE C IMMUTABLE STRICT;

CREATE TYPE mvarchar;
CREATE FUNCTION mvarchar_in(cstring, oid, integer) RETURNS mvarchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_out(mvarchar) RETURNS cstring
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_recv(internal, oid, integer) RETURNS mvarchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_send(mvarchar) RETURNS bytea
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE TYPE mvarchar (
  INPUT = mvarchar_in, OUTPUT = mvarchar_out, RECEIVE = mvarchar_recv, SEND = mvarchar_send,
  TYPMOD_IN = mchartypmod_in, TYPMOD_OUT = mchartypmod_out,
  INTERNALLENGTH = variable, STORAGE = extended
);
CREATE FUNCTION mvarchar(mvarchar, integer, boolean) RETURNS mvarchar
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE CAST (mvarchar AS mvarchar) WITH FUNCTION mvarchar(mvarchar, integer, boolean) AS IMPLICIT;

-- Fixed values already include their padding in the shared UTF-16LE layout.
CREATE FUNCTION mvarchar_mchar(mvarchar, integer, boolean) RETURNS mchar
  AS 'MODULE_PATHNAME', 'mchar' LANGUAGE C IMMUTABLE STRICT;
CREATE CAST (mvarchar AS mchar) WITH FUNCTION mvarchar_mchar(mvarchar, integer, boolean) AS IMPLICIT;

-- Unlike mvarchar self-coercion, 1C truncates mchar even on assignment.
CREATE FUNCTION mchar_mvarchar_impl(mchar, integer, boolean) RETURNS mvarchar
  AS 'MODULE_PATHNAME', 'mvarchar' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_mvarchar(mchar, integer, boolean) RETURNS mvarchar
  LANGUAGE SQL IMMUTABLE STRICT
  RETURN mchar_mvarchar_impl($1, $2, true);
CREATE CAST (mchar AS mvarchar) WITH FUNCTION mchar_mvarchar(mchar, integer, boolean) AS IMPLICIT;

CREATE FUNCTION length(mvarchar) RETURNS integer
  AS 'MODULE_PATHNAME', 'mvarchar_length' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION substr(mvarchar, integer, integer) RETURNS mvarchar
  AS 'MODULE_PATHNAME', 'mvarchar_substring' LANGUAGE C IMMUTABLE STRICT;

CREATE FUNCTION mvarchar_like(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE OPERATOR ~~ (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_like);
CREATE FUNCTION like_escape(mvarchar, mvarchar) RETURNS mvarchar
  AS 'MODULE_PATHNAME', 'mvarchar_like_escape' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_notlike(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE OPERATOR !~~ (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_notlike,
                     NEGATOR='~~', RESTRICT=nlikesel, JOIN=nlikejoinsel);

CREATE FUNCTION mvarchar_icase_cmp(mvarchar, mvarchar) RETURNS integer
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_icase_lt(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_icase_le(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_icase_eq(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_icase_ge(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_icase_gt(mvarchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME' LANGUAGE C IMMUTABLE STRICT;
CREATE OPERATOR <  (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_lt);
CREATE OPERATOR <= (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_le);
CREATE OPERATOR =  (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_eq,
                    COMMUTATOR='=', RESTRICT=eqsel, JOIN=eqjoinsel, MERGES);
CREATE OPERATOR >= (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_ge);
CREATE OPERATOR >  (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_gt);
CREATE OPERATOR FAMILY icase_ops USING btree;
CREATE OPERATOR CLASS mvarchar_icase_ops DEFAULT FOR TYPE mvarchar USING btree FAMILY icase_ops AS
  OPERATOR 1 <, OPERATOR 2 <=, OPERATOR 3 =, OPERATOR 4 >=, OPERATOR 5 >,
  FUNCTION 1 mvarchar_icase_cmp(mvarchar, mvarchar);

-- Both types store UTF-16LE and compare without trailing spaces.
CREATE FUNCTION mchar_icase_cmp(mchar, mchar) RETURNS integer
  AS 'MODULE_PATHNAME', 'mvarchar_icase_cmp' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_icase_lt(mchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_lt' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_icase_le(mchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_le' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_icase_eq(mchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_eq' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_icase_ge(mchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_ge' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_icase_gt(mchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_gt' LANGUAGE C IMMUTABLE STRICT;
CREATE OPERATOR <  (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=mchar_icase_lt,
                    RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR <= (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=mchar_icase_le,
                    RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR =  (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=mchar_icase_eq,
                    COMMUTATOR='=', RESTRICT=eqsel, JOIN=eqjoinsel, MERGES);
CREATE OPERATOR >= (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=mchar_icase_ge,
                    RESTRICT=scalargtsel, JOIN=scalargtjoinsel);
CREATE OPERATOR >  (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=mchar_icase_gt,
                    RESTRICT=scalargtsel, JOIN=scalargtjoinsel);
CREATE OPERATOR CLASS mchar_icase_ops DEFAULT FOR TYPE mchar USING btree FAMILY icase_ops AS
  OPERATOR 1 <, OPERATOR 2 <=, OPERATOR 3 =, OPERATOR 4 >=, OPERATOR 5 >,
  FUNCTION 1 mchar_icase_cmp(mchar, mchar);

-- 1C max retains the second spelling when the comparison is equal.
CREATE FUNCTION mvarchar_larger(mvarchar, mvarchar) RETURNS mvarchar
  LANGUAGE SQL IMMUTABLE STRICT
  RETURN CASE WHEN $1 > $2 THEN $1 ELSE $2 END;
CREATE AGGREGATE max(mvarchar) (
  SFUNC = mvarchar_larger, STYPE = mvarchar, SORTOP = >
);

-- NULLs compare equal. Use the type equality operator for non-NULL inputs.

CREATE FUNCTION isfulleq_mchar(mchar, mchar) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=mchar, RIGHTARG=mchar, PROCEDURE=isfulleq_mchar,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_mvarchar(mvarchar, mvarchar) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=isfulleq_mvarchar,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

-- 1C compares grouped MAX results in HAVING.
CREATE FUNCTION mvarchar_icase_ne(mvarchar, mvarchar) RETURNS boolean
  LANGUAGE SQL IMMUTABLE STRICT
  RETURN mvarchar_icase_cmp($1, $2) <> 0;
CREATE OPERATOR <> (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_icase_ne,
                    COMMUTATOR='<>', NEGATOR='=', RESTRICT=neqsel, JOIN=neqjoinsel);

-- Both implicit casts are available. Resolve mixed comparisons directly and
-- provide all five B-tree strategies and the comparator for each direction.
CREATE FUNCTION mc_mv_icase_cmp(mchar, mvarchar) RETURNS integer
  AS 'MODULE_PATHNAME', 'mvarchar_icase_cmp' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mc_mv_icase_lt(mchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_lt' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mc_mv_icase_le(mchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_le' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mc_mv_icase_eq(mchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_eq' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mc_mv_icase_ge(mchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_ge' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mc_mv_icase_gt(mchar, mvarchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_gt' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_cmp(mvarchar, mchar) RETURNS integer
  AS 'MODULE_PATHNAME', 'mvarchar_icase_cmp' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_lt(mvarchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_lt' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_le(mvarchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_le' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_eq(mvarchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_eq' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_ge(mvarchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_ge' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mv_mc_icase_gt(mvarchar, mchar) RETURNS boolean
  AS 'MODULE_PATHNAME', 'mvarchar_icase_gt' LANGUAGE C IMMUTABLE STRICT;

CREATE OPERATOR < (LEFTARG=mchar, RIGHTARG=mvarchar, PROCEDURE=mc_mv_icase_lt,
  COMMUTATOR='>', RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR <= (LEFTARG=mchar, RIGHTARG=mvarchar, PROCEDURE=mc_mv_icase_le,
  COMMUTATOR='>=', RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR = (LEFTARG=mchar, RIGHTARG=mvarchar, PROCEDURE=mc_mv_icase_eq,
  COMMUTATOR='=', RESTRICT=eqsel, JOIN=eqjoinsel, MERGES);
CREATE OPERATOR >= (LEFTARG=mchar, RIGHTARG=mvarchar, PROCEDURE=mc_mv_icase_ge,
  COMMUTATOR='<=', RESTRICT=scalargtsel, JOIN=scalargtjoinsel);
CREATE OPERATOR > (LEFTARG=mchar, RIGHTARG=mvarchar, PROCEDURE=mc_mv_icase_gt,
  COMMUTATOR='<', RESTRICT=scalargtsel, JOIN=scalargtjoinsel);
CREATE OPERATOR < (LEFTARG=mvarchar, RIGHTARG=mchar, PROCEDURE=mv_mc_icase_lt,
  COMMUTATOR='>', RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR <= (LEFTARG=mvarchar, RIGHTARG=mchar, PROCEDURE=mv_mc_icase_le,
  COMMUTATOR='>=', RESTRICT=scalarltsel, JOIN=scalarltjoinsel);
CREATE OPERATOR = (LEFTARG=mvarchar, RIGHTARG=mchar, PROCEDURE=mv_mc_icase_eq,
  COMMUTATOR='=', RESTRICT=eqsel, JOIN=eqjoinsel, MERGES);
CREATE OPERATOR >= (LEFTARG=mvarchar, RIGHTARG=mchar, PROCEDURE=mv_mc_icase_ge,
  COMMUTATOR='<=', RESTRICT=scalargtsel, JOIN=scalargtjoinsel);
CREATE OPERATOR > (LEFTARG=mvarchar, RIGHTARG=mchar, PROCEDURE=mv_mc_icase_gt,
  COMMUTATOR='<', RESTRICT=scalargtsel, JOIN=scalargtjoinsel);

ALTER OPERATOR FAMILY icase_ops USING btree ADD
  FUNCTION 1 mc_mv_icase_cmp(mchar, mvarchar),
  OPERATOR 1 < (mchar, mvarchar),
  OPERATOR 2 <= (mchar, mvarchar),
  OPERATOR 3 = (mchar, mvarchar),
  OPERATOR 4 >= (mchar, mvarchar),
  OPERATOR 5 > (mchar, mvarchar),
  FUNCTION 1 mv_mc_icase_cmp(mvarchar, mchar),
  OPERATOR 1 < (mvarchar, mchar),
  OPERATOR 2 <= (mvarchar, mchar),
  OPERATOR 3 = (mvarchar, mchar),
  OPERATOR 4 >= (mvarchar, mchar),
  OPERATOR 5 > (mvarchar, mchar);
