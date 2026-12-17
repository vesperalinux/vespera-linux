#!/bin/bash
# Download dosfstools (for 23-uefi.sh). GRUB's source is already in the LFS
# sources. Run as root on the host. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

dest=$LFS/sources/apps
mkdir -p "$dest"; cd "$dest"
f=dosfstools-4.2.tar.gz
[ -s $f ] || wget --no-verbose https://github.com/dosfstools/dosfstools/releases/download/v4.2/$f
if [ -f uefi-sha256.txt ]; then
    sha256sum -c --quiet uefi-sha256.txt || die "$f changed since its checksum was recorded"
else
    sha256sum $f > uefi-sha256.txt
fi
echo "dosfstools source is present."
