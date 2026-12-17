#!/bin/bash
# Download the long-term-support kernel (instead of the book's 6.16) and
# check it against kernel.org's checksum list. Run as root on the host.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

cd "$LFS/sources"
file=linux-$KERNEL_VERSION.tar.xz
base=https://cdn.kernel.org/pub/linux/kernel/v${KERNEL_VERSION%%.*}.x
[ -e "$file" ] || wget --timeout=30 --tries=3 "$base/$file"
# The checksum list comes from the main server: the CDN copy can be days old.
wget -q --timeout=30 --tries=3 -O kernel-sha256sums.asc \
    "https://www.kernel.org/pub/linux/kernel/v${KERNEL_VERSION%%.*}.x/sha256sums.asc"
grep " $file\$" kernel-sha256sums.asc | sha256sum -c - ||
    die "$file does not match kernel.org's checksum; delete it and run again"

# The CIP 5.10 kernel has no release tarballs: take the tagged release from
# CIP's git repository (git checks every object's hash) and pack it.
old=linux-$KERNEL_OLD_VERSION.tar.gz
if [ ! -e "$old" ]; then
    command -v git >/dev/null || apt-get install -y git
    tmp=$(mktemp -d)
    git clone -q --depth 1 --branch "v$KERNEL_OLD_VERSION" "$CIP_GIT" "$tmp/src"
    git -C "$tmp/src" archive --format=tar.gz --prefix="linux-$KERNEL_OLD_VERSION/" \
        -o "$PWD/$old.part" HEAD
    mv "$old.part" "$old"
    rm -rf "$tmp"
fi
echo "Kernel sources ready: $file, $old"
