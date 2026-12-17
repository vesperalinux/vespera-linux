#!/bin/bash
# Create the directory layout and the 'lfs' build user (book chapter 4).
# Safe to re-run; also re-mounts the LFS disk after a reboot.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

dirs="etc var tools build logs"
[ "$VESPERA_ARCH" = x86_64 ] && dirs="$dirs lib64"
for d in $dirs; do mkdir -p "$LFS/$d"; done
mkdir -p "$LFS"/usr/{bin,lib,sbin}
for i in bin lib sbin; do
    [ -e "$LFS/$i" ] || ln -s "usr/$i" "$LFS/$i"
done

getent group lfs >/dev/null || groupadd lfs
id lfs >/dev/null 2>&1 || useradd -s /bin/bash -g lfs -m -k /dev/null lfs
for d in $dirs; do chown lfs "$LFS/$d"; done
chown lfs "$LFS"/usr "$LFS"/usr/*

# The lfs user cannot read your home directory, so give it its own copy.
if [ "$PWD" != /home/lfs/lfs-scripts ]; then
    rm -rf /home/lfs/lfs-scripts
    cp -r "$PWD" /home/lfs/lfs-scripts
fi
chown -R lfs:lfs /home/lfs/lfs-scripts
chmod +x /home/lfs/lfs-scripts/*.sh
echo "Ready. Next: su - lfs -c /home/lfs/lfs-scripts/04-cross-toolchain.sh"
