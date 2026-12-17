FROM gcc:15-trixie AS build
RUN apt-get update && apt-get install -y --no-install-recommends libsqlite3-dev libssl-dev
WORKDIR /src/hilen
COPY hilen/bootstrap bootstrap
RUN mkdir seed && tar xzf bootstrap/compiler.tar.gz -C seed && cd seed && gcc -std=c23 -pthread -ffunction-sections -fdata-sections -Wl,--gc-sections program.c std/*.c -lm -latomic -o hl
COPY hilen/compiler compiler
COPY hilen/standalone standalone
COPY hilen/std std
RUN seed/hl standalone target/compiler
COPY hilen/libraries libraries
RUN mkdir -p target/native && cd target/native && \
    gcc -std=gnu23 -O2 -DHILEN_SQLITE -c ../../libraries/db/native/database.c -o sqlite.o && ar rcs libhilen_sqlite.a sqlite.o && \
    gcc -std=gnu23 -O2 -fPIC -c ../../libraries/crypto/native/crypto.c -o crypto.o && gcc -shared -o libhilen_crypto.so crypto.o -lcrypto && \
    gcc -std=gnu23 -O2 -fPIC -c ../../libraries/tls/native/tls.c -o tls.o && gcc -shared -o libhilen_tls.so tls.o -lssl -lcrypto
WORKDIR /src/registry
COPY *.hl hilen.toml index.html ./
RUN ../hilen/target/compiler/program -O2 .
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl libsqlite3-0 libatomic1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /src/registry/target/registry /usr/local/bin/registry
COPY --from=build /src/hilen/target/native/*.so /usr/lib/
USER 1000:1000
ENTRYPOINT ["registry"]
