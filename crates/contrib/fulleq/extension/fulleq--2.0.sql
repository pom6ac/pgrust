
-- NULLs compare equal. Use the type equality operator for non-NULL inputs.

CREATE FUNCTION isfulleq_bool(bool, bool) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=bool, RIGHTARG=bool, PROCEDURE=isfulleq_bool,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_bytea(bytea, bytea) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=bytea, RIGHTARG=bytea, PROCEDURE=isfulleq_bytea,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_char(char, char) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=char, RIGHTARG=char, PROCEDURE=isfulleq_char,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_name(name, name) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=name, RIGHTARG=name, PROCEDURE=isfulleq_name,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_int8(int8, int8) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=int8, RIGHTARG=int8, PROCEDURE=isfulleq_int8,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_int2(int2, int2) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=int2, RIGHTARG=int2, PROCEDURE=isfulleq_int2,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_int4(int4, int4) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=int4, RIGHTARG=int4, PROCEDURE=isfulleq_int4,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_text(text, text) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=text, RIGHTARG=text, PROCEDURE=isfulleq_text,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_oid(oid, oid) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=oid, RIGHTARG=oid, PROCEDURE=isfulleq_oid,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_xid(xid, xid) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=xid, RIGHTARG=xid, PROCEDURE=isfulleq_xid,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_cid(cid, cid) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=cid, RIGHTARG=cid, PROCEDURE=isfulleq_cid,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_oidvector(oidvector, oidvector) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=oidvector, RIGHTARG=oidvector, PROCEDURE=isfulleq_oidvector,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_float4(float4, float4) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=float4, RIGHTARG=float4, PROCEDURE=isfulleq_float4,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_float8(float8, float8) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=float8, RIGHTARG=float8, PROCEDURE=isfulleq_float8,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_macaddr(macaddr, macaddr) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=macaddr, RIGHTARG=macaddr, PROCEDURE=isfulleq_macaddr,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_inet(inet, inet) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=inet, RIGHTARG=inet, PROCEDURE=isfulleq_inet,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_cidr(cidr, cidr) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=cidr, RIGHTARG=cidr, PROCEDURE=isfulleq_cidr,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_varchar(varchar, varchar) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=varchar, RIGHTARG=varchar, PROCEDURE=isfulleq_varchar,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_date(date, date) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=date, RIGHTARG=date, PROCEDURE=isfulleq_date,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_time(time, time) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=time, RIGHTARG=time, PROCEDURE=isfulleq_time,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_timestamp(timestamp, timestamp) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=timestamp, RIGHTARG=timestamp, PROCEDURE=isfulleq_timestamp,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_timestamptz(timestamptz, timestamptz) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=timestamptz, RIGHTARG=timestamptz, PROCEDURE=isfulleq_timestamptz,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_interval(interval, interval) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=interval, RIGHTARG=interval, PROCEDURE=isfulleq_interval,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);

CREATE FUNCTION isfulleq_timetz(timetz, timetz) RETURNS boolean
  LANGUAGE SQL IMMUTABLE CALLED ON NULL INPUT
  RETURN $1 IS NOT DISTINCT FROM $2;
CREATE OPERATOR == (LEFTARG=timetz, RIGHTARG=timetz, PROCEDURE=isfulleq_timetz,
                    COMMUTATOR='==', RESTRICT=eqsel, JOIN=eqjoinsel);
