#!/bin/sh
# Builds the Kindle package inside Docker, so nothing has to be installed
# on the host except Docker itself.
#
# Usage: scripts/build-kindle-docker.sh
#
# The first run builds the "kibunpro-kindle-sdk" image (toolchain and Kindle
# SDK). This downloads about 1.5 GB, including two firmware images from
# Amazon, and takes a while. Later runs reuse the image.
#
# Output: dist/kibunpro.zip, ready to unpack in /mnt/us/extensions.

set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="kibunpro-kindle-sdk"

docker build --platform linux/amd64 -t "$IMAGE" "$ROOT/docker"

# Run as the current user so the files in build-kindle/ and dist/ are not
# owned by root.
docker run --rm --platform linux/amd64 \
    --user "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -v "$ROOT:/src" \
    -w /src \
    "$IMAGE" \
    scripts/package-kindle.sh
