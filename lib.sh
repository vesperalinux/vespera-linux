# Helpers. Source after config.sh.
die() { echo "ERROR: $*" >&2; exit 1; }

need_root() {
    [ "$(id -u)" -eq 0 ] || die "run this as root (su -, or sudo)"
    export PATH="$PATH:/usr/sbin:/sbin"   # plain "su" on Debian leaves these out
}

mount_lfs() {
    mkdir -p "$LFS"
    mountpoint -q "$LFS" || mount -L "$LFS_LABEL" "$LFS" ||
        die "cannot mount the disk labelled $LFS_LABEL (did you run 01-disk.sh?)"
    # The 32-bit tree uses the sources already downloaded for the 64-bit one.
    if [ "$VESPERA_ARCH" != x86_64 ]; then
        mkdir -p /mnt/lfs
        mountpoint -q /mnt/lfs || mount -L LFS /mnt/lfs || die "cannot mount the 64-bit disk (label LFS)"
        mkdir -p "$LFS/sources"
        mountpoint -q "$LFS/sources" || mount --bind /mnt/lfs/sources "$LFS/sources"
    fi
}

# Environment for the unprivileged 'lfs' user (book section 4.4).
# Restarts the calling script with a clean environment.
enter_lfs_env() {
    [ "$(id -un)" = lfs ] || die "run this as the lfs user (see README)"
    if [ -z "${LFS_CLEAN:-}" ]; then
        exec env -i LFS_CLEAN=1 HOME="$HOME" TERM="${TERM:-linux}" JOBS="$JOBS" \
            VESPERA_ARCH="$VESPERA_ARCH" /bin/bash "$PWD/$(basename "$0")" "$@"
    fi
    set +h
    umask 022
    export LC_ALL=POSIX
    export PATH="$LFS/tools/bin:/usr/bin"
    export CONFIG_SITE="$LFS/usr/share/config.site"
    export LFS LFS_TGT
    export MAKEFLAGS="-j$JOBS"
    mountpoint -q "$LFS" || die "$LFS is not mounted; run 03-prepare.sh as root"
}

# run_logged <step-name> <directory> <function>
# Runs the function in the directory, logs its output, and remembers
# success so a re-run skips the step.
run_logged() {
    local name=$1 dir=$2 func=$3 rc
    local stamp="$LFS/logs/$name.done" log="$LFS/logs/$name.log"
    echo "==> $name (log: $log)"
    local start=$SECONDS
    set +e
    ( set -eo pipefail; cd "$dir"; "$func" ) >"$log" 2>&1
    rc=$?
    set -e
    if [ $rc -ne 0 ]; then
        tail -n 30 "$log" >&2
        die "$name failed; full log in $log"
    fi
    touch "$stamp"
    echo "    done in $((SECONDS - start)) s"
}

# step <step-name> <function>: a step with no source package.
step() {
    if [ -e "$LFS/logs/$1.done" ]; then echo "--- $1: already done"; return; fi
    run_logged "$1" / "$2"
}

# build <step-name> <tarball-pattern> <function>
# Unpacks the tarball into a fresh directory and runs the function in it.
build() {
    local name=$1 pattern=$2 func=$3 tarball
    local dir="$LFS/build/$name"
    if [ -e "$LFS/logs/$name.done" ]; then echo "--- $name: already built"; return; fi

    tarball=$(compgen -G "$LFS/sources/$pattern" | head -n1 || true)
    [ -n "$tarball" ] || die "no source matching $pattern"
    rm -rf "$dir"; mkdir -p "$dir"
    tar -xf "$tarball" -C "$dir" --strip-components=1
    run_logged "$name" "$dir" "$func"
    rm -rf "$dir"
}

need_chroot() { [ -n "${IN_CHROOT:-}" ] || die "run this through 06-chroot.sh"; }

# Book section 7.3: virtual file systems for the chroot. Safe to repeat.
mount_virtual() {
    mkdir -p "$LFS"/{dev,proc,sys,run}
    mountpoint -q "$LFS/dev"     || mount --bind /dev "$LFS/dev"
    mountpoint -q "$LFS/dev/pts" || mount -t devpts devpts -o gid=5,mode=0620 "$LFS/dev/pts"
    mountpoint -q "$LFS/proc"    || mount -t proc proc "$LFS/proc"
    mountpoint -q "$LFS/sys"     || mount -t sysfs sysfs "$LFS/sys"
    mountpoint -q "$LFS/run"     || mount -t tmpfs tmpfs "$LFS/run"
    if [ -h "$LFS/dev/shm" ]; then
        install -d -m 1777 "$LFS$(realpath /dev/shm)"
    else
        mountpoint -q "$LFS/dev/shm" || mount -t tmpfs -o nosuid,nodev tmpfs "$LFS/dev/shm"
    fi
}

umount_virtual() {
    local d p
    # Another chroot session may still be running (for example a kernel
    # build while applications are built): then leave everything mounted.
    for p in /proc/[0-9]*; do
        [ "$(readlink "$p/root" 2>/dev/null)" = "$LFS" ] && return 0
    done
    for d in sys proc run; do
        if mountpoint -q "$LFS/$d"; then umount "$LFS/$d"; fi
    done
    # /dev with everything mounted below it (pts, shm).
    if mountpoint -q "$LFS/dev"; then
        umount -R "$LFS/dev" || umount -R -l "$LFS/dev"
    fi
}

# Unpack GCC's three maths libraries inside the GCC source tree.
unpack_gcc_deps() {
    local lib file
    for lib in mpfr gmp mpc; do
        file=$(compgen -G "$LFS/sources/$lib-*.tar.*" | head -n1)
        mkdir "$lib"
        tar -xf "$file" -C "$lib" --strip-components=1
    done
    sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64
}
