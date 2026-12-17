#!/bin/bash
# Book chapter 5: the cross-toolchain. Run as the lfs user.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
enter_lfs_env "$@"

binutils_pass1() {
    mkdir build; cd build
    ../configure --prefix="$LFS/tools" \
                 --with-sysroot="$LFS" \
                 --target="$LFS_TGT"   \
                 --disable-nls       \
                 --enable-gprofng=no \
                 --disable-werror    \
                 --enable-new-dtags  \
                 --enable-default-hash-style=gnu
    make
    make install
}

gcc_pass1() {
    unpack_gcc_deps
    mkdir build; cd build
    ../configure                  \
        --target="$LFS_TGT"       \
        --prefix="$LFS/tools"     \
        --with-glibc-version=2.42 \
        --with-sysroot="$LFS"     \
        --with-newlib             \
        --without-headers         \
        --enable-default-pie      \
        --enable-default-ssp      \
        --disable-nls             \
        --disable-shared          \
        --disable-multilib        \
        --disable-threads         \
        --disable-libatomic       \
        --disable-libgomp         \
        --disable-libquadmath     \
        --disable-libssp          \
        --disable-libvtv          \
        --disable-libstdcxx       \
        --enable-languages=c,c++
    make
    make install
    cd ..
    cat gcc/limitx.h gcc/glimits.h gcc/limity.h > \
        "$(dirname "$("$LFS_TGT-gcc" -print-libgcc-file-name)")/include/limits.h"
}

linux_headers() {
    make mrproper
    make headers
    find usr/include -type f ! -name '*.h' -delete
    cp -r usr/include "$LFS/usr"
}

glibc() {
    case $VESPERA_ARCH in
        x86_64) ln -sfn ../lib/ld-linux-x86-64.so.2 "$LFS/lib64/ld-linux-x86-64.so.2"
                ln -sfn ../lib/ld-linux-x86-64.so.2 "$LFS/lib64/ld-lsb-x86-64.so.3" ;;
        i586)   ln -sfn ld-linux.so.2 "$LFS/lib/ld-lsb.so.3" ;;
    esac
    patch -Np1 -i "$(compgen -G "$LFS/sources/glibc-*-fhs-1.patch")"
    mkdir build; cd build
    echo "rootsbindir=/usr/sbin" > configparms
    ../configure                             \
          --prefix=/usr                      \
          --host="$LFS_TGT"                  \
          --build="$(../scripts/config.guess)" \
          --disable-nscd                     \
          libc_cv_slibdir=/usr/lib           \
          --enable-kernel=5.4
    make
    make DESTDIR="$LFS" install
    sed '/RTLDLIST=/s@/usr@@g' -i "$LFS/usr/bin/ldd"

    # Sanity check: a test program must use the new system's loader.
    echo 'int main(){}' | "$LFS_TGT-gcc" -x c - -o a.out
    readelf -l a.out | grep -q ": $LOADER]"
}

libstdcxx() {
    mkdir build; cd build
    ../libstdc++-v3/configure      \
        --host="$LFS_TGT"          \
        --build="$(../config.guess)" \
        --prefix=/usr              \
        --disable-multilib         \
        --disable-nls              \
        --disable-libstdcxx-pch    \
        --with-gxx-include-dir="/tools/$LFS_TGT/include/c++/$("$LFS_TGT-gcc" -dumpfullversion)"
    make
    make DESTDIR="$LFS" install
    rm "$LFS"/usr/lib/lib{stdc++{,exp,fs},supc++}.la
}

build 5.1-binutils-pass1 'binutils-[0-9]*.tar.xz' binutils_pass1
build 5.2-gcc-pass1      'gcc-[0-9]*.tar.xz'      gcc_pass1
build 5.3-linux-headers  'linux-[0-9]*.tar.xz'    linux_headers
build 5.4-glibc          'glibc-[0-9]*.tar.xz'    glibc
build 5.5-libstdcxx      'gcc-[0-9]*.tar.xz'      libstdcxx

echo "Cross-toolchain finished. Next: run 05-temp-tools.sh the same way (see README)."
