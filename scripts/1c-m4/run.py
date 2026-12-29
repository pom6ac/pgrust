"""Local arm64 M4 stand. Registration with the 1C cluster is a separate step."""
import argparse
import ipaddress
import json
from pathlib import Path
import subprocess as sp
import time

ROOT = Path(__file__).resolve().parents[2]
NAME = 'pgrust-m4'
IMAGE = 'pgrust-dev:m4'
VOLUME = NAME + '-data'
NETWORK = '1c-pgrust_default'
DATABASES = ('ib_m4', 'ib_m4_restore')
STACK = ['--ulimit', 'stack=67108864:67108864']


def docker(*args, sql=None):
    return sp.check_output(['docker', *args], input=sql, text=True, cwd=ROOT).strip()


def query(sql, db='postgres'):
    return docker('exec', '-i', NAME, 'psql', '-XqAt', '-v', 'ON_ERROR_STOP=1',
                  '-h', '/tmp', '-U', 'postgres', '-d', db, sql=sql)


def build():
    if docker('version', '--format', '{{.Server.Os}}/{{.Server.Arch}}') != 'linux/arm64':
        raise SystemExit('Use a native Linux arm64 Docker engine')
    sp.run(['docker', 'build', '--platform', 'linux/arm64', '--progress', 'plain',
            '-t', IMAGE, '-f', 'scripts/1c-m4/Dockerfile', '.'], check=True, cwd=ROOT)


def start():
    network = json.loads(docker('network', 'inspect', NETWORK))[0]
    server = next(c for c in network['Containers'].values() if c['Name'] == '1c-server')
    ip = str(ipaddress.IPv4Interface(server['IPv4Address']).ip)
    if NAME in docker('ps', '-a', '--format', '{{.Names}}').splitlines():
        raise SystemExit(f'{NAME} already exists. Use docker start {NAME} if stopped.')
    if VOLUME not in docker('volume', 'ls', '-q').splitlines():
        docker('volume', 'create', '--label', 'stand=' + NAME, VOLUME)
    if docker('volume', 'inspect', VOLUME, '-f', '{{.Labels.stand}}') != NAME:
        raise SystemExit('Refusing to attach an unrelated volume')
    mount = ['-v', VOLUME + ':/data']
    docker('run', '--rm', '--network', 'none', *STACK, *mount, IMAGE, 'sh', '-ec', """
        if ! test -s "$PGDATA/PG_VERSION"; then
            initdb -D "$PGDATA" --locale=en_US.utf8 --encoding UTF8 -U postgres \
                --auth-local=trust --auth-host=reject
            echo "host all postgres $1/32 trust" >> "$PGDATA/pg_hba.conf"
        fi
        grep -Fxq "host all postgres $1/32 trust" "$PGDATA/pg_hba.conf"
    """, 'init', ip)
    docker('run', '-d', '--name', NAME, '--network', NETWORK, *STACK, *mount,
           '--restart', 'unless-stopped', IMAGE)
    for _ in range(60):
        if sp.run(['docker', 'exec', NAME, 'pg_isready', '-q', '-h', '/tmp',
                   '-U', 'postgres']).returncode == 0:
            print(query('SHOW data_directory; SHOW plan_cache_mode;'))
            return
        time.sleep(1)
    raise SystemExit(f'See docker logs {NAME}')


def create():
    # Keep the temporary ibcmd address reserved for the duration of its trust rule.
    if set(query('SELECT datname FROM pg_database;').splitlines()).intersection(DATABASES):
        raise SystemExit('An M4 database already exists')
    helper = NAME + '-ibcmd'
    docker('run', '-d', '--platform', 'linux/amd64', '--name', helper, '--network',
           NETWORK, '--user', 'usr1cv8', '--entrypoint', 'sleep',
           '1c-server:8.3.27.2490', 'infinity')
    try:
        ip = ipaddress.IPv4Address(docker('inspect', '-f',
            '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}', helper))
        docker('exec', NAME, 'sh', '-ec', """
            cd "$PGDATA"
            test ! -e pg_hba.before-ibcmd
            cp pg_hba.conf pg_hba.before-ibcmd
            echo "host all postgres $1/32 trust" >> pg_hba.conf
        """, 'add', str(ip))
        try:
            query('SELECT pg_reload_conf();')
            time.sleep(1)
            for db in DATABASES:
                print(docker('exec', helper, 'timeout', '150',
                      '/opt/1cv8/x86_64/8.3.27.2490/ibcmd', 'infobase', 'create',
                      '--create-database', '--data=/tmp/' + db, '--dbms=PostgreSQL',
                      '--db-server=' + NAME, '--db-name=' + db, '--db-user=postgres'))
        finally:
            docker('exec', NAME, 'sh', '-ec',
                   'cd "$PGDATA" && mv pg_hba.before-ibcmd pg_hba.conf')
            query('SELECT pg_reload_conf();')
            time.sleep(1)
    finally:
        docker('rm', '-f', helper)


def probe():
    for db in DATABASES:
        if query('SHOW plan_cache_mode;', db) != 'auto':
            raise SystemExit(f'{db}: expected plan_cache_mode=auto')
        print(db, query("""SHOW plan_cache_mode;
            SELECT extname, extversion FROM pg_extension ORDER BY 1;
            SELECT count(*) FROM pg_tables WHERE schemaname='public';""", db))
        for test in ['fulleq/sql/fulleq.sql', 'mchar/sql/mvarchar_max.sql',
                     'mchar/sql/mvarchar_in.sql', 'mchar/sql/mvarchar_ne.sql']:
            result = query((ROOT / 'crates/contrib' / test).read_text(), db)
            print(test, result)
            lines = result.splitlines()
            if test.endswith('mvarchar_in.sql') and lines != ['3', '1'] * 6:
                raise SystemExit(f'{db}: wrong IN results')
            if test.endswith('mvarchar_ne.sql') and lines != ['f|t|t|t', '2']:
                raise SystemExit(f'{db}: wrong mvarchar inequality results')
            if test.endswith('fulleq.sql'):
                pairs = [f'{a}|{b}' for a in range(1, 6) for b in range(1, 6)
                         if (a - 1) // 2 == (b - 1) // 2]
                if (len(lines) != 54 or any(not row.endswith('|t|f|f|t|f') for row in lines[:25])
                        or lines[25:27] != ['char|t|f|f', 't|t|f|t'] or lines[27:] != pairs * 3):
                    raise SystemExit(f'{db}: wrong NULL comparisons or JOIN results')


if __name__ == '__main__':
    actions = dict(build=build, start=start, create=create, probe=probe)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('steps', nargs='+', choices=actions)
    for step in parser.parse_args().steps:
        actions[step]()
