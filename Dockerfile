ARG BUILDPLATFORM
ARG WEBPKI_ROOTS=false

FROM --platform=$BUILDPLATFORM bitshock/linux-musl-rust:1.100.1 AS builder

WORKDIR /app
COPY Cargo.toml ./
COPY Cargo.lock ./

COPY server/src ./server/src
COPY server/Cargo.toml ./server/Cargo.toml

COPY service-api/src ./service-api/src
COPY service-api/Cargo.toml ./service-api/Cargo.toml

COPY service/src ./service/src
COPY service/Cargo.toml ./service/Cargo.toml

COPY components/src ./components/src
COPY components/Cargo.toml ./components/Cargo.toml
COPY components/proto ./components/proto
COPY components/build.rs ./components/build.rs

COPY error/src ./error/src
COPY error/Cargo.toml ./error/Cargo.toml

COPY metrics/src ./metrics/src
COPY metrics/Cargo.toml ./metrics/Cargo.toml

COPY pingora/src ./pingora/src
COPY pingora/Cargo.toml ./pingora/Cargo.toml

COPY migration/src ./migration/src
COPY migration/Cargo.toml ./migration/Cargo.toml

COPY src ./src

COPY testing/Cargo.toml ./testing/Cargo-src.toml

RUN sed '/^\[dependencies\]/q' ./testing/Cargo-src.toml > ./testing/Cargo.toml

RUN mkdir -p ./testing/src && touch ./testing/src/lib.rs

ARG TARGETPLATFORM

RUN case ${TARGETPLATFORM} in \
         "linux/amd64") echo "RUST_TARGET=x86_64-unknown-linux-musl" > /app/build.env ;; \
         "linux/arm64") echo "RUST_TARGET=aarch64-unknown-linux-musl" > /app/build.env ;; \
         *) echo "Unsupported platform: ${TARGETPLATFORM}" && exit 1 ;; \
    esac

RUN . /app/build.env && \
    cargo build --release \
    --config /opt/rust/linux-musl-rust.toml \
    --target ${RUST_TARGET} && \
    cp /app/target/${RUST_TARGET}/release/swgr /app/swgr

FROM scratch AS webpki-roots-true
COPY --from=builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt

FROM scratch AS webpki-roots-false

FROM webpki-roots-$WEBPKI_ROOTS AS final
COPY --from=builder /app/swgr /usr/sbin/swgr
COPY server/config/persistence.yaml /etc/swgr/config.yaml
ENV RUST_LOG=info
CMD ["service", "--config", "/etc/swgr/config.yaml"]
ENTRYPOINT ["/usr/sbin/swgr"]

