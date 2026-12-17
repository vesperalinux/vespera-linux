#!/bin/bash
# Make the source bundle published with each Vespera Linux release.
# Most of the system is under the GPL, which requires the source code of the
# distributed programs to be available. The bundle has everything needed to
# rebuild the ISOs: every source tarball and patch, the build scripts, and
# the kernel configurations.
# Run as root on the host:  ./14-source.sh
# Output: /root/vespera-<version>-source.tar (not compressed again: the
# tarballs inside already are).
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs
SCRIPTS=$PWD

name=$DISTRO_ID-$DISTRO_VERSION-source
out=/root/$name.tar
tmp=$(mktemp -d /root/source-work.XXXXXX)     # on disk: /tmp may be a small RAM disk
dir=$tmp/$name
mkdir -p "$dir"/{sources,scripts,kernel-configs}

echo "Collecting sources..."
cp -r "$LFS"/sources/. "$dir/sources/"
cp -r "$SCRIPTS"/. "$dir/scripts/"
rm -rf "$dir/scripts/debug"       # my own debugging helpers, not needed to build
# Kernel configurations of both versions (64-bit and, if built, 32-bit).
for pair in x64:/mnt/lfs x86:/mnt/lfs32; do
    name_=${pair%%:*} root_=${pair#*:}
    if compgen -G "$root_/boot/config-*-lite" >/dev/null; then
        mkdir -p "$dir/kernel-configs/$name_"
        cp "$root_"/boot/config-*-lite "$dir/kernel-configs/$name_/"
    fi
done

cat > "$dir/README.txt" << EOF
$DISTRO_NAME $DISTRO_VERSION - source code

This bundle contains the complete source code used to build the
$DISTRO_NAME $DISTRO_VERSION ISOs (normal and Dev editions):

  sources/         the original source tarballs and patches, unchanged
                   (Linux From Scratch 12.4 package set, Linux
                   $KERNEL_VERSION and CIP Linux $KERNEL_OLD_VERSION)
  scripts/         the build scripts; scripts/README.md explains how to
                   rebuild the system and the ISOs from these sources
  kernel-configs/  the exact configuration of each kernel

Each program keeps its own licence; see the COPYING or LICENSE file inside
its tarball. Most are under the GNU General Public License.
EOF

(cd "$dir" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
tar -cf "$out" -C "$tmp" "$name"
rm -rf "$tmp"
ls -lh "$out"
echo "Source bundle ready: $out"
