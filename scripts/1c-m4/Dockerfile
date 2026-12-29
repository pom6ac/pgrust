FROM rust:1-bookworm AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential pkg-config libre2-dev ca-certificates git \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
RUN rustup toolchain install 1.96.0 --profile minimal --component rustfmt
ENV RUSTUP_TOOLCHAIN=1.96.0 CARGO_PROFILE_RELEASE_LTO=off CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_PROFILE_RELEASE_OPT_LEVEL=0 CARGO_BUILD_JOBS=1
RUN printf '%s\n' '#!/bin/sh' 'echo "linking with LLD" >&2' 'exec /usr/bin/cc -B"$(rustc --print sysroot)/lib/rustlib/aarch64-unknown-linux-gnu/bin/gcc-ld" -fuse-ld=lld -Wl,--threads=1 "$@"' > /usr/local/bin/cc && chmod +x /usr/local/bin/cc
COPY . .
RUN --mount=type=cache,id=m1-cargo,target=/usr/local/cargo/registry --mount=type=cache,id=m1-target,target=/src/target cargo build --timings --release --locked -p main_main -p initdb && mkdir /stage && cp -r target/release/postgres target/release/initdb target/release/share /stage/
FROM debian:12-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates postgresql-client libre2-9 locales \
 && rm -rf /var/lib/apt/lists/*
RUN localedef -i en_US -f UTF-8 en_US.UTF-8
COPY --from=builder /stage/postgres /stage/initdb /opt/pgrust/bin/
COPY --from=builder /stage/share/ /opt/pgrust/bin/share/
ENV PATH="/opt/pgrust/bin:${PATH}"
EXPOSE 5432
RUN mkdir /data && chown nobody /data
USER nobody
ENV PGDATA=/data/pgdata RUST_MIN_STACK=33554432
CMD ["postgres", "-k", "/tmp", "-c", "listen_addresses=*", "-c", "io_method=sync", "-c", "max_stack_depth=60000", "-c", "shared_buffers=32MB", "-c", "track_functions=all", "-c", "log_error_verbosity=verbose", "-c", "log_parameter_max_length=0"]
