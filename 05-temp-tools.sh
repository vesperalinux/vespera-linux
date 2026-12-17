#!/bin/bash
# Book chapter 6: temporary tools, cross-compiled. Run as the lfs user.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
enter_lfs_env "$@"

# Most packages are a plain configure / make / install.
std() {   # std <path-to-config.guess> [extra configure options]
    local guess=$1; shift
    ./configure --prefix=/usr --host="$LFS_TGT" --build="$("$guess")" "$@"
    make
    make DESTDIR="$LFS" install
}

m4()        { std build-aux/config.guess; }
coreutils() {
    std build-aux/config.guess --enable-install-program=hostname \
                               --enable-no-install-program=kill,uptime
    mv "$LFS/usr/bin/chroot" "$LFS/usr/sbin"
    mkdir -p "$LFS/usr/share/man/man8"
    mv "$LFS/usr/share/man/man1/chroot.1" "$LFS/usr/share/man/man8/chroot.8"
    sed -i 's/"1"/"8"/' "$LFS/usr/share/man/man8/chroot.8"
}
diffutils() { std ./build-aux/config.guess gl_cv_func_strcasecmp_works=y; }
findutils() { std build-aux/config.guess --localstatedir=/var/lib/locate; }
gawk()      { sed -i 's/extras//' Makefile.in; std build-aux/config.guess; }
grep_pkg()  { std ./build-aux/config.guess; }
gzip_pkg()  { ./configure --prefix=/usr --host="$LFS_TGT"; make; make DESTDIR="$LFS" install; }
make_pkg()  { std build-aux/config.guess; }
patch_pkg() { std build-aux/config.guess; }
sed_pkg()   { std ./build-aux/config.guess; }
tar_pkg()   { std build-aux/config.guess; }

ncurses() {
    mkdir build
    pushd build
    ../configure --prefix="$LFS/tools" AWK=gawk
    make -C include
    make -C progs tic
    install progs/tic "$LFS/tools/bin"
    popd
    ./configure --prefix=/usr --host="$LFS_TGT" --build="$(./config.guess)" \
        --mandir=/usr/share/man --with-manpage-format=normal \
        --with-shared --without-normal --with-cxx-shared \
        --without-debug --without-ada --disable-stripping AWK=gawk
    make
    make DESTDIR="$LFS" install
    ln -sfn libncursesw.so "$LFS/usr/lib/libncurses.so"
    sed -e 's/^#if.*XOPEN.*$/#if 1/' -i "$LFS/usr/include/curses.h"
}

bash_pkg() {
    std support/config.guess --without-bash-malloc
    ln -sfn bash "$LFS/bin/sh"
}

file_pkg() {
    mkdir build
    pushd build
    ../configure --disable-bzlib --disable-libseccomp --disable-xzlib --disable-zlib
    make
    popd
    ./configure --prefix=/usr --host="$LFS_TGT" --build="$(./config.guess)"
    make FILE_COMPILE="$PWD/build/src/file"
    make DESTDIR="$LFS" install
    rm "$LFS/usr/lib/libmagic.la"
}

xz_pkg() {
    std build-aux/config.guess --disable-static --docdir=/usr/share/doc/xz
    rm "$LFS/usr/lib/liblzma.la"
}

binutils_pass2() {
    sed '6031s/$add_dir//' -i ltmain.sh
    mkdir build; cd build
    ../configure --prefix=/usr --build="$(../config.guess)" --host="$LFS_TGT" \
        --disable-nls --enable-shared --enable-gprofng=no --disable-werror \
        --enable-64-bit-bfd --enable-new-dtags --enable-default-hash-style=gnu
    make
    make DESTDIR="$LFS" install
    rm "$LFS"/usr/lib/lib{bfd,ctf,ctf-nobfd,opcodes,sframe}.{a,la}
}

gcc_pass2() {
    unpack_gcc_deps
    sed '/thread_header =/s/@.*@/gthr-posix.h/' \
        -i libgcc/Makefile.in libstdc++-v3/include/Makefile.in
    mkdir build; cd build
    ../configure --build="$(../config.guess)" --host="$LFS_TGT" --target="$LFS_TGT" \
        --prefix=/usr --with-build-sysroot="$LFS" \
        --enable-default-pie --enable-default-ssp --disable-nls --disable-multilib \
        --disable-libatomic --disable-libgomp --disable-libquadmath \
        --disable-libsanitizer --disable-libssp --disable-libvtv \
        --enable-languages=c,c++ LDFLAGS_FOR_TARGET=-L"$PWD/$LFS_TGT/libgcc"
    make
    make DESTDIR="$LFS" install
    ln -sfn gcc "$LFS/usr/bin/cc"
}

build 6.02-m4        'm4-[0-9]*.tar.xz'        m4
build 6.03-ncurses   'ncurses-[0-9]*.tgz'      ncurses
build 6.04-bash      'bash-[0-9]*.tar.gz'      bash_pkg
build 6.05-coreutils 'coreutils-[0-9]*.tar.xz' coreutils
build 6.06-diffutils 'diffutils-[0-9]*.tar.xz' diffutils
build 6.07-file      'file-[0-9]*.tar.gz'      file_pkg
build 6.08-findutils 'findutils-[0-9]*.tar.xz' findutils
build 6.09-gawk      'gawk-[0-9]*.tar.xz'      gawk
build 6.10-grep      'grep-[0-9]*.tar.xz'      grep_pkg
build 6.11-gzip      'gzip-[0-9]*.tar.xz'      gzip_pkg
build 6.12-make      'make-[0-9]*.tar.gz'      make_pkg
build 6.13-patch     'patch-[0-9]*.tar.xz'     patch_pkg
build 6.14-sed       'sed-[0-9]*.tar.xz'       sed_pkg
build 6.15-tar       'tar-[0-9]*.tar.xz'       tar_pkg
build 6.16-xz        'xz-[0-9]*.tar.xz'        xz_pkg
build 6.17-binutils2 'binutils-[0-9]*.tar.xz'  binutils_pass2
build 6.18-gcc2      'gcc-[0-9]*.tar.xz'       gcc_pass2

echo "Temporary tools finished. Chapter 7 (chroot) comes next."
