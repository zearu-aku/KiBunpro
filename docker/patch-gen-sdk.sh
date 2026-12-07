#!/bin/sh
# Makes the KindleModding SDK installer (gen-sdk.sh) work inside "docker build".
#
# Usage: patch-gen-sdk.sh path/to/gen-sdk.sh
#
# The installer loop-mounts each firmware's root filesystem image, which is
# not allowed in an unprivileged container. It only copies /usr/lib and /lib
# out of the mount, so those two directories are extracted with debugfs
# instead, and the final unmount (which would fail) is dropped.
# Fails loudly if the installer no longer contains the expected lines.

set -eu

SCRIPT="$1"

MOUNT_LINE='sudo mount -o loop rootfs.img mnt'
FINAL_UMOUNT='    sudo umount ./cache/${tc_target}/firmware*/mnt'

grep -qF "$MOUNT_LINE" "$SCRIPT" || { echo "patch-gen-sdk: mount line not found" >&2; exit 1; }
grep -qxF "$FINAL_UMOUNT" "$SCRIPT" || { echo "patch-gen-sdk: unmount line not found" >&2; exit 1; }

sed -i "s|$MOUNT_LINE|mkdir -p mnt/usr \&\& debugfs -R 'rdump /usr/lib mnt/usr' rootfs.img \&\& debugfs -R 'rdump /lib mnt' rootfs.img|" "$SCRIPT"
# The first unmount is wrapped in "set +e" and is harmless; remove only the
# last one, which runs with "set -e".
last_umount_line=$(grep -nxF "$FINAL_UMOUNT" "$SCRIPT" | tail -n 1 | cut -d: -f1)
sed -i "${last_umount_line}s|.*|    true # unmount not needed: nothing was mounted|" "$SCRIPT"

echo "patch-gen-sdk: patched $SCRIPT"
