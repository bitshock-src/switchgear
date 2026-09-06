ARG BUILDPLATFORM
ARG WEBPKI_ROOTS=false
ARG BUILD_IMAGE_AMD64
ARG BUILD_IMAGE_ARM64

FROM --platform=$BUILDPLATFORM ${BUILD_IMAGE_AMD64} AS builder-amd64
FROM --platform=$BUILDPLATFORM ${BUILD_IMAGE_ARM64} AS builder-arm64

ARG TARGETARCH
FROM builder-${TARGETARCH} AS builder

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

COPY perf/Cargo.toml ./perf/Cargo-src.toml

RUN sed '/^\[dependencies\]/q' ./perf/Cargo-src.toml > ./perf/Cargo.toml

RUN mkdir -p ./perf/src && touch ./perf/src/lib.rs

RUN cargo build --release && \
    cp /app/target/${RUST_MUSL_CROSS_TARGET}/release/swgr /app/swgr

FROM scratch AS webpki-roots-true
COPY --from=builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt

FROM scratch AS webpki-roots-false

FROM webpki-roots-$WEBPKI_ROOTS AS final
COPY --from=builder /app/swgr /usr/sbin/swgr
COPY server/config/persistence.yaml /etc/swgr/config.yaml
ENV RUST_LOG=info
CMD ["service", "--config", "/etc/swgr/config.yaml"]
ENTRYPOINT ["/usr/sbin/swgr"]
