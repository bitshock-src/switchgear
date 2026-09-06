# syntax=docker/dockerfile:1.7

# Single-target, same shape as the upstream rust-musl-cross image it derives from.
# Build once per musl target; each build is itself multi-platform (amd64 + arm64 build
# hosts), so ./Dockerfile can pick the target and still compile natively from either host.
#
#   docker buildx build --platform linux/amd64,linux/arm64 \
#     --build-arg MUSL_TARGET=aarch64-musl \
#     -t <registry>/musl-rust-aarch64-musl:<tag> -f build.Dockerfile .
#
# Digest-pinned because rust-cross publishes floating tags only. Both must be manifest-list
# digests; a per-platform digest collapses the image to a single build host.
ARG MUSL_CROSS_X86_64=ghcr.io/rust-cross/rust-musl-cross:x86_64-musl@sha256:ce75e9174325d4fbb3de85c309e2d7ca29f7500169bc4b5d2c611ff7e86d549a
ARG MUSL_CROSS_AARCH64=ghcr.io/rust-cross/rust-musl-cross:aarch64-musl@sha256:ecae5dd62d1c938c14f8071d36c16fa699860aace03bfb5284fb1216474d2643
ARG MUSL_TARGET

FROM ${MUSL_CROSS_X86_64}  AS donor-x86_64-musl
FROM ${MUSL_CROSS_AARCH64} AS donor-aarch64-musl

FROM donor-${MUSL_TARGET}

# Keep in sync with rust-toolchain.toml / workspace rust-version. Donor ships 1.96.1.
ARG RUST_VERSION=1.97.1
ARG PROTOC_VERSION=25.1

RUN rustup toolchain install ${RUST_VERSION} --profile minimal && \
    rustup default ${RUST_VERSION} && \
    rustup target add ${RUST_MUSL_CROSS_TARGET}

# protoc for components/build.rs. The donor is Ubuntu 22.04, which has no protobuf-compiler
# candidate at all, and whose protoc would be 3.12 anyway -- proto3 `optional` in
# cln/node.proto needs >= 3.15. So take the upstream release build.
RUN apt-get update && apt-get install -y --no-install-recommends unzip && \
    rm -rf /var/lib/apt/lists/* && \
    case "$(uname -m)" in \
      x86_64)  PROTOC_ARCH=x86_64 ;; \
      aarch64) PROTOC_ARCH=aarch_64 ;; \
      *) echo "unsupported build host arch: $(uname -m)" && exit 1 ;; \
    esac && \
    curl -fsSL -o /tmp/protoc.zip \
      "https://github.com/protocolbuffers/protobuf/releases/download/v${PROTOC_VERSION}/protoc-${PROTOC_VERSION}-linux-${PROTOC_ARCH}.zip" && \
    unzip -q /tmp/protoc.zip -d /usr/local bin/protoc 'include/*' && \
    chmod +x /usr/local/bin/protoc && \
    rm /tmp/protoc.zip && \
    protoc --version

# cmake (aws-lc-sys) and clang/libclang are already present in the donor image.
# No cargo config needed: the donor sets CARGO_BUILD_TARGET, the linker, and the
# TARGET_CC/TARGET_AR family that the `cc` crate reads -- all of which work precisely
# because this image serves one target.
