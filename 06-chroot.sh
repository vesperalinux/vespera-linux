#!/bin/bash
# Run one of the build scripts inside the new system (book 7.2 to 7.4).
# Usage, as root:  ./06-chroot.sh 07-chroot-tools.sh [arguments for it]
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_root
mount_lfs

script=${1:-}
[ -n "$script" ] && [ -f "$script" ] || die "usage: $0 <script to run inside the chroot>"

# 7.2: from now on everything on the LFS disk belongs to root.
for d in usr var etc tools lib64 build logs; do
    if [ -e "$LFS/$d" ]; then chown --from lfs -R root:root "$LFS/$d"; fi
done

mount_virtual
trap umount_virtual EXIT

# The chroot cannot see this folder, so put a copy of the scripts inside it.
mkdir -p "$LFS/root"
rm -rf "$LFS/root/vespera-build"
cp -r "$PWD" "$LFS/root/vespera-build"

path=/usr/bin:/usr/sbin
run=()
if [ "$VESPERA_ARCH" = i586 ]; then
    # A 32-bit system built on a 64-bit PC: "setarch i686" makes the kernel
    # report a 32-bit CPU, and this small uname wrapper turns "i686" into
    # "i586", so every configure script builds for i586 (Pentium, AMD K6),
    # not i686, whose CMOV instruction the K6 does not have.
    # /build is never copied into the images.
    mkdir -p "$LFS/build/bin"
    cat > "$LFS/build/bin/uname" << "EOF"
#!/bin/sh
/usr/bin/uname "$@" | sed 's/i686/i586/g'
EOF
    chmod 755 "$LFS/build/bin/uname"
    path=/build/bin:$path
    run=(setarch i686)
fi

"${run[@]}" chroot "$LFS" /usr/bin/env -i \
    HOME=/root TERM="${TERM:-linux}" PATH="$path" \
    IN_CHROOT=1 VESPERA_ARCH="$VESPERA_ARCH" JOBS="$JOBS" MAKEFLAGS="-j$JOBS" \
    /bin/bash "/root/vespera-build/$script" "${@:2}"
