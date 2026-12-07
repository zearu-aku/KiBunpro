# Build environment for cross-compiling KiBunpro for Kindle firmware 5.16.3+
# (armhf, the "kindlehf" target).
#
# It contains:
#   - the prebuilt kindlehf toolchain from koxtoolchain,
#   - the KindleModding Kindle SDK, which fills the toolchain's sysroot with
#     the libraries of the real 5.16.3 firmware (GTK 2, GLib, libcurl, ...)
#     and generates a Meson cross file.
#
# The toolchain is an x86_64 binary, so the image is always linux/amd64. On
# Apple Silicon it runs under emulation.
#
# Build and use it through scripts/build-kindle-docker.sh.

FROM --platform=linux/amd64 debian:trixie-slim

ARG KOXTOOLCHAIN_VERSION=2026.08
ARG KINDLE_SDK_COMMIT=b4a6c99d718a7cf74935f36105c62491b4336a61

ENV TC_TARGET=arm-kindlehf-linux-gnueabihf
ENV TC_DIR=/opt/x-tools/arm-kindlehf-linux-gnueabihf
ENV KINDLE_SDK_CROSS_FILE=/opt/x-tools/arm-kindlehf-linux-gnueabihf/meson-crosscompile.txt
# gen-sdk.sh uses $USER when fixing file ownership.
ENV USER=root

# Host tools: Vala (it only generates C, so it runs on the host), Meson,
# the GTK 2 .vapi files, and what the SDK needs to build KindleTool and
# unpack the firmware images.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git zstd xz-utils zip sudo \
        build-essential pkg-config meson ninja-build python3 \
        valac libgtk2.0-dev \
        libarchive-dev nettle-dev zlib1g-dev e2fsprogs \
    && rm -rf /var/lib/apt/lists/*

# Prebuilt koxtoolchain (kindlehf).
RUN mkdir -p /opt/x-tools \
    && curl -fL "https://github.com/koreader/koxtoolchain/releases/download/${KOXTOOLCHAIN_VERSION}/kindlehf.tar.zst" \
        | tar --zstd -x -C /opt \
    && test -x "${TC_DIR}/bin/${TC_TARGET}-gcc"

# Kindle SDK, pinned to a known commit.
RUN git clone https://github.com/KindleModding/kindle-sdk.git /opt/kindle-sdk \
    && cd /opt/kindle-sdk \
    && git checkout "${KINDLE_SDK_COMMIT}" \
    && git submodule update --init --recursive --depth 1

# gen-sdk.sh loop-mounts the firmware's root filesystem, which needs a
# privileged container. Docker builds are not privileged, so the two
# directories the script reads (/usr/lib and /lib) are extracted with
# debugfs instead, and the matching unmount at the end is removed.
COPY patch-gen-sdk.sh /opt/patch-gen-sdk.sh
RUN sh /opt/patch-gen-sdk.sh /opt/kindle-sdk/gen-sdk.sh \
    && cd /opt/kindle-sdk \
    && ./gen-sdk.sh kindlehf "${TC_DIR}" \
    && rm -rf /opt/kindle-sdk/cache \
    && test -f "${KINDLE_SDK_CROSS_FILE}"

WORKDIR /src
