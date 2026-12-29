"""Build/start the isolated 1C reference and collect PostgreSQL v3 samples."""
import argparse
import csv
import json
import os
from pathlib import Path
import platform
import socket
from struct import pack, unpack
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
ART = Path(".vendor/ref-artifacts")
NAME = "pgrust-1c-ref"
IMAGE = NAME + ":18.6"
PORT = 5455


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True).strip()


def build():
    if platform.machine() not in ("arm64", "aarch64") or docker(
            "version", "--format", "{{.Server.Os}}/{{.Server.Arch}}") != "linux/arm64":
        raise SystemExit("Native Linux arm64 Docker engine on ARM required")
    with (ART / "build.log").open("w") as log:
        subprocess.run(["docker", "build", "--platform", "linux/arm64", "--progress", "plain",
                        "-t", IMAGE, "-f", "scripts/1c-reference/Dockerfile",
                        ".vendor/1c-pg-18.6/sources"], check=True, stdout=log, stderr=subprocess.STDOUT)


def start():
    # On a name collision Docker refuses to create the container.
    docker("network", "create", NAME)
    docker("volume", "create", NAME + "-data")
    docker("run", "-d", "--platform", "linux/arm64", "--name", NAME, "--network", NAME,
           "-v", NAME + "-data:/data", "-p", f"127.0.0.1:{PORT}:5432", IMAGE)
    for _ in range(60):
        if subprocess.run(["docker", "exec", NAME, "pg_isready", "-q"]).returncode == 0:
            break
        time.sleep(1)
    else:
        raise SystemExit(f"See docker logs {NAME}")
    setup()


def setup():
    with (ART / "setup.log").open("w") as log:
        print(docker("image", "inspect", "-f", "{{.Id}} {{.Os}}/{{.Architecture}}", IMAGE),
              docker("port", NAME), docker("exec", NAME, "uname", "-m"),
              docker("exec", NAME, "dpkg-query", "-W", "libicu72"), sep="\n", file=log, flush=True)
        subprocess.run(["docker", "exec", "-i", NAME, "psql", "-X", "-a", "-v",
                        "ON_ERROR_STOP=1", "-d", "postgres"], text=True, check=True,
                       stdout=log, stderr=subprocess.STDOUT, input=r"""
SELECT 'CREATE ROLE probe LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname='probe') \gexec
SELECT 'CREATE DATABASE oracle1c' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname='oracle1c') \gexec
\connect oracle1c
SELECT version();
SHOW server_version;
SELECT datcollate, datctype FROM pg_database WHERE datname=current_database();
SHOW server_encoding;
SHOW client_encoding;
SHOW standard_conforming_strings;
SHOW search_path;
SHOW extension_control_path;
SELECT name, default_version, installed_version FROM pg_available_extensions
 WHERE name IN ('mchar','fasttrun','fulleq') ORDER BY 1;
BEGIN;
CREATE EXTENSION IF NOT EXISTS mchar;
CREATE EXTENSION IF NOT EXISTS fasttrun;
CREATE EXTENSION IF NOT EXISTS fulleq;
COMMIT;
SELECT extname, extversion, extnamespace::regnamespace FROM pg_extension ORDER BY 1;
SELECT typname, oid, typinput, typoutput, typreceive, typsend, typmodin, typmodout, typcollation
 FROM pg_type WHERE typname IN ('mchar','mvarchar') ORDER BY 1;
CREATE TEMP TABLE attrs (a mchar, b mchar(2), c mchar(256), d mvarchar, e mvarchar(2), f mvarchar(256));
SELECT attname, atttypid::regtype, atttypmod FROM pg_attribute
 WHERE attrelid='attrs'::regclass AND attnum > 0 ORDER BY attnum;
""")


def frame(tag, body=b""):
    return tag + pack("!I", 4 + len(body)) + body


def size(value):
    return -1 if value is None else len(value)


def field(value):
    return pack("!i", size(value)) + (value or b"")


def receive(stream):
    rows, error = [], None
    while True:
        tag, length = unpack("!cI", stream.read(5))
        if not 4 <= length <= 2**20:
            raise ValueError(length)
        body = stream.read(length - 4)
        if len(body) != length - 4:
            raise EOFError
        if tag == b"Z":
            return rows, error
        if tag == b"R" and body != bytes(4):
            raise RuntimeError("Unexpected authentication request")
        if tag == b"E":
            error = " ".join(x.decode() for x in body.split(b"\0") if x[:1] in (b"C", b"M"))
            if b"VFATAL\0" in body:
                raise RuntimeError(error)
        if tag == b"D":
            count, = unpack("!H", body[:2])
            row = []
            offset = 2
            for _ in range(count):
                n, = unpack("!i", body[offset:offset+4])
                offset += 4
                value = None if n == -1 else body[offset:offset+n]
                if n != size(value):
                    raise ValueError("Invalid DataRow length")
                offset += max(0, n)
                row.append(value)
            if offset != len(body):
                raise ValueError("Trailing DataRow bytes")
            rows.append(row)


def query(stream, sql, params=(), fmt=0, result=0):
    parse = b"\0" + sql.encode() + bytes(3)  # anonymous, infer parameter OIDs
    bind = bytes(2) + pack("!HHH", 1, fmt, len(params))
    bind += b"".join(map(field, params)) + pack("!HH", 1, result)
    stream.write(frame(b"P", parse) + frame(b"B", bind) + frame(b"E", bytes(5)) + frame(b"S"))
    stream.flush()
    return receive(stream)


def corpus(n):
    yield from (None, "", " ", "x", "x ", "x  ", "a", "A", "Я", "я", "е", "ё", "Ё", "😀",
                "Привет", "😀😀x", "x\t", "x\u00a0")
    for width in ([n] if n > 0 else [2, 256]):
        for suffix in ("", "b", "bc", "b ", "😀", "😀c"):
            yield "a" * (width - 1) + suffix
        yield "a" * (width - 2) + "😀😀"
        if width == 256:
            yield "a" * 254 + "😀😀x"


def hexval(value):
    return "NULL" if value is None else value.hex()


def printable(value):
    return json.dumps(value, ensure_ascii=False)


def measure(stream):
    with (ART / "send.tsv").open("w") as send_log, (ART / "bind.tsv").open("w") as bind_log:
        send = csv.writer(send_log, delimiter="\t", quoting=csv.QUOTE_NONE, quotechar=None)
        bind = csv.writer(bind_log, delimiter="\t", quoting=csv.QUOTE_NONE, quotechar=None)
        send.writerow("input type typmod hex bytes length output".split())
        bind.writerow("input type typmod formats param_bytes param_hex result_bytes result_hex error".split())
        for base in ("mchar", "mvarchar"):
            for n in (-1, 2, 256, 3):
                typ = base if n == -1 else f"{base}({n})"
                for value in (["x"] if n == 3 else dict.fromkeys(corpus(n))):
                    key = [printable(value), base, n]
                    raw = None if value is None else value.encode()
                    sql = f"SELECT encode({base}_send(v),'hex'),length(v),v FROM (SELECT $1::{typ} AS v) s"
                    rows, error = query(stream, sql, [raw])
                    if error:
                        raise ValueError(key, error)
                    (encoded, length, output), = rows
                    data = None if encoded is None else bytes.fromhex(encoded.decode())
                    send.writerow(key + [hexval(data), size(data), length.decode() if length else "NULL",
                                         printable(None if output is None else output.decode())])
                    for fmt, result in ((0, 0), (0, 1), (1, 0), (1, 1)):
                        param = data if fmt else raw
                        rows, error = query(stream, f"SELECT $1::{typ}", [param], fmt, result)
                        actual = rows[0][0] if rows else None
                        bind.writerow(key + [f"{fmt}->{result}", size(param), hexval(param),
                                             size(actual), hexval(actual), error])
                        if error or rows != [[data if result else output]]:
                            raise ValueError(key, fmt, result, error, rows)


def extra(stream):
    with (ART / "cases.log").open("w") as log:
        def run(sql, params=(), fmt=0, result=0):
            rows, error = query(stream, sql, params, fmt, result)
            print(f"{fmt}->{result}", sql, file=log)
            if params:
                print("fields", [field(p).hex() for p in params], file=log)
            if error:
                print(error, file=log)
            for row in rows:
                print(printable([None if v is None else v.hex() if result else v.decode()
                                 for v in row]), file=log)
            print(file=log, flush=True)

        run("SELECT current_user,current_database(),version(),current_setting('search_path')")
        run("SELECT encode(mchar_send('x'::mchar),'hex'), encode(mvarchar_send('Я'::mvarchar),'hex'), "
            "encode(mvarchar_send('Привет'::mvarchar(256)),'hex'), encode(mchar_send('x'::mchar(3)),'hex'), "
            "encode(mvarchar_send('😀'::mvarchar),'hex')")
        run("SELECT 'a'::mvarchar = 'A'::mvarchar, 'x'::mchar = 'x '::mchar, 'x '::mchar = 'x'::mchar")
        for t in ("mchar", "mvarchar"):
            run(f"SELECT 'Я'::{t} = 'я'::{t}, 'е'::{t} = 'ё'::{t}, 'x'::{t} = 'x '::{t}, ''::{t} = ' '::{t}")
            run(f"SELECT v FROM (VALUES ('a'::{t}),('A'),('Я'),('я'),('ё')) s(v) ORDER BY v")
            run(f"WITH s AS (SELECT x,x::{t} v FROM unnest(ARRAY['a','A','Я','я','ё','Ё','е','x','x ','x  ','',' ']) x) "
                'SELECT array_agg(x ORDER BY x COLLATE "C"),count(*) FROM s GROUP BY v ORDER BY v')
            run(f"SELECT 'Ab'::{t} LIKE 'a%', '😀'::{t} LIKE '_', 'ab'::{t} LIKE '_', 'x'::{t} LIKE 'x %', 'x '::{t} LIKE 'x %'")
            run(f"SELECT 'Ab'::{t} LIKE $1::{t}, 'Ab'::{t} NOT LIKE $1::{t}", [b"a%"])
            run(f"SELECT 'a%'::{t} LIKE 'a!%' ESCAPE '!'")
            run(f"SELECT 'a%'::{t} LIKE 'a!%'::mvarchar ESCAPE '!'::mvarchar")
            run(f"SELECT '😀'::{t}(2) LIKE '_', '😀'::{t}(2) LIKE '__', 'x'::{t}(2) LIKE 'x %'")
            for n in (2, 256):
                run(f"CREATE TEMP TABLE {t}{n} (v {t}({n}))")
                for suffix in ("c", " "):
                    run(f"INSERT INTO {t}{n} VALUES ($1) RETURNING length(v)", [b"a"*n + suffix.encode()])
            for h in ("78", "780079", "3dd8", "00de", "780000007900"):
                for result in (0, 1):
                    run(f"SELECT $1::{t}", [bytes.fromhex(h)], 1, result)
            run(f"SELECT encode({t}_send('😀😀x'::{t}(2)),'hex'), '😀😀x'::{t}(2)")
        run("SELECT 'a'::mvarchar LIKE 'a%' ESCAPE '!'")
        run("SELECT 'a'::mvarchar LIKE 'a%'::mvarchar ESCAPE '!'::mvarchar")
        run("SELECT 'a%'::text LIKE 'a!%' ESCAPE '!'")
        run("SELECT 'a%'::mvarchar LIKE $1::mvarchar ESCAPE '!'::mvarchar", [b"a!%"])
        run("SET search_path = pg_catalog")
        run("SELECT 'a'::public.mvarchar LIKE 'a%' ESCAPE '!'")
        run("SELECT 'a'::public.mvarchar LIKE 'a%'::public.mvarchar ESCAPE '!'::public.mvarchar")
        run("RESET search_path")
        run("CREATE TEMP TABLE _DbCopiesInfoBaseUse (_Id bytea, _Description mvarchar(256))")
        run("INSERT INTO _DbCopiesInfoBaseUse (_Id,_Description) VALUES($1,$2)", [b"\x01", b"x\x00"], 1)
        for result in (0, 1):
            run("SELECT _Id,_Description FROM _DbCopiesInfoBaseUse", result=result)


def probe():
    if docker("port", NAME, "5432/tcp") != f"127.0.0.1:{PORT}":
        raise SystemExit("Unexpected reference port")
    with socket.create_connection(("127.0.0.1", PORT), timeout=15) as sock, sock.makefile("rwb") as stream:
        stream.write(frame(b"", pack("!I", 196608) + b"user\0probe\0database\0oracle1c\0client_encoding\0UTF8\0\0"))
        stream.flush()
        receive(stream)
        measure(stream)
        extra(stream)
        stream.write(frame(b"X"))


if __name__ == "__main__":
    os.chdir(ROOT)
    ART.mkdir(parents=True, exist_ok=True)
    parser = argparse.ArgumentParser(description=__doc__)
    steps = {"build": build, "start": start, "probe": probe}
    parser.add_argument("step", choices=steps)
    steps[parser.parse_args().step]()
