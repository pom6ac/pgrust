FROM debian:bookworm AS build
RUN test "$(dpkg --print-architecture)" = arm64 && apt-get update && \
    apt-get install -y --no-install-recommends build-essential git bison flex \
      libicu-dev libreadline-dev zlib1g-dev perl pkg-config && \
    useradd -m builder
USER builder
WORKDIR /home/builder
COPY --chown=builder:builder 0001-1C_FULL.patch .
COPY --chown=builder:builder postgresql-18.6/ postgresql-18.6/
WORKDIR /home/builder/postgresql-18.6
# The source ZIP lacks Unix executable bits. Only run its contents here.
RUN --network=none set -ex; \
    echo '13ad948a729ccb26a7c890a53662053506109d917e12fa263c18f614dfbe1b6d  ../0001-1C_FULL.patch' | sha256sum -c -; \
    git apply --check ../0001-1C_FULL.patch; git apply ../0001-1C_FULL.patch; \
    chmod +x configure config/*; \
    find src contrib -type f \( -name '*.sh' -o -name '*.pl' \) -exec chmod +x {} +; \
    ./configure --prefix=/opt/pg --with-icu; \
    make -s -j3; make -s -C contrib -j3; \
    make -s install DESTDIR=/home/builder/out; \
    make -s -C contrib install DESTDIR=/home/builder/out

FROM debian:bookworm
RUN apt-get update && apt-get install -y --no-install-recommends \
      locales libicu72 libreadline8 zlib1g && rm -rf /var/lib/apt/lists/* && \
    localedef -i en_US -f UTF-8 en_US.UTF-8 && \
    useradd -m postgres && install -d -m 700 -o postgres -g postgres /data
COPY --from=build /home/builder/out/opt/pg/ /opt/pg/
ENV PATH="/opt/pg/bin:${PATH}" PGDATA=/data/pgdata LANG=en_US.UTF-8
USER postgres
CMD set -eu; \
    if [ ! -s "$PGDATA/PG_VERSION" ]; then \
      initdb --no-autoconfig -E UTF8 --locale=en_US.UTF-8 --auth-local=peer --auth-host=reject; \
      echo 'host oracle1c probe all trust' >> "$PGDATA/pg_hba.conf"; \
    fi; \
    exec postgres -c listen_addresses='*'
