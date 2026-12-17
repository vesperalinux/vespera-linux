#!/bin/bash
# Book chapter 8: the final system software.
# Runs inside the chroot:  ./06-chroot.sh 08-system.sh
#
# Differences from the book, on purpose:
# - Test suites are skipped (so Tcl, Expect and DejaGNU are not built).
# - GMP and libffi are built for any x86-64 CPU, not tuned to the build PC.
# - Only a few locales; no extra HTML documentation; Python without PGO.
# - Stripping is done later, from outside the chroot.
# - The root password is set later, by you.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot
SRC=/sources

# configure, make, make install
cmi() { ./configure --prefix=/usr "$@"; make; make install; }

# Python packages built from source with pip
pyinst() {
    pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps "$PWD"
    pip3 install --no-index --find-links dist "$1"
}

man_pages() { rm -fv man3/crypt*; make -R GIT=false prefix=/usr install; }
iana_etc()  { cp services protocols /etc; }

glibc_pkg() {
    patch -Np1 -i $SRC/glibc-2.42-fhs-1.patch
    sed -e '/unistd.h/i #include <string.h>' \
        -e '/libc_rwlock_init/c\
  __libc_rwlock_define_initialized (, reset_lock);\
  memcpy (&lock, &reset_lock, sizeof (lock));' \
        -i stdlib/abort.c
    mkdir build; cd build
    echo "rootsbindir=/usr/sbin" > configparms
    ../configure --prefix=/usr                   \
                 --disable-werror                \
                 --disable-nscd                  \
                 libc_cv_slibdir=/usr/lib        \
                 --enable-stack-protector=strong \
                 --enable-kernel=5.4
    make
    touch /etc/ld.so.conf
    sed '/test-installation/s@$(PERL)@echo not running@' -i ../Makefile
    make install
    sed '/RTLDLIST=/s@/usr@@g' -i /usr/bin/ldd

    localedef -i C     -f UTF-8 C.UTF-8
    localedef -i en_US -f UTF-8 en_US.UTF-8
    localedef -i en_GB -f UTF-8 en_GB.UTF-8
    localedef -i it_IT -f UTF-8 it_IT.UTF-8

    cat > /etc/nsswitch.conf << "EOF"
# Begin /etc/nsswitch.conf

passwd: files
group: files
shadow: files

hosts: files dns
networks: files

protocols: files
services: files
ethers: files
rpc: files

# End /etc/nsswitch.conf
EOF

    tar -xf $SRC/tzdata2025b.tar.gz
    ZONEINFO=/usr/share/zoneinfo
    mkdir -pv $ZONEINFO/{posix,right}
    for tz in etcetera southamerica northamerica europe africa antarctica \
              asia australasia backward; do
        zic -L /dev/null   -d $ZONEINFO       ${tz}
        zic -L /dev/null   -d $ZONEINFO/posix ${tz}
        zic -L leapseconds -d $ZONEINFO/right ${tz}
    done
    cp -v zone.tab zone1970.tab iso3166.tab $ZONEINFO
    zic -d $ZONEINFO -p America/New_York
    ln -sfv /usr/share/zoneinfo/$TIMEZONE /etc/localtime

    cat > /etc/ld.so.conf << "EOF"
# Begin /etc/ld.so.conf
/usr/local/lib
/opt/lib

# Add an include directory
include /etc/ld.so.conf.d/*.conf
EOF
    mkdir -pv /etc/ld.so.conf.d
}

zlib_pkg() { cmi; rm -fv /usr/lib/libz.a; }

bzip2_pkg() {
    patch -Np1 -i $SRC/bzip2-1.0.8-install_docs-1.patch
    sed -i 's@\(ln -s -f \)$(PREFIX)/bin/@\1@' Makefile
    sed -i "s@(PREFIX)/man@(PREFIX)/share/man@g" Makefile
    make -f Makefile-libbz2_so
    make clean
    make
    make PREFIX=/usr install
    cp -av libbz2.so.* /usr/lib
    ln -sfv libbz2.so.1.0.8 /usr/lib/libbz2.so
    cp -v bzip2-shared /usr/bin/bzip2
    for i in /usr/bin/{bzcat,bunzip2}; do ln -sfv bzip2 $i; done
    rm -fv /usr/lib/libbz2.a
}

xz_pkg()   { cmi --disable-static --docdir=/usr/share/doc/xz; }
lz4_pkg()  { make BUILD_STATIC=no PREFIX=/usr; make BUILD_STATIC=no PREFIX=/usr install; }
zstd_pkg() { make prefix=/usr; make prefix=/usr install; rm -fv /usr/lib/libzstd.a; }
file_pkg() { cmi; }

readline_pkg() {
    sed -i '/MV.*old/d' Makefile.in
    sed -i '/{OLDSUFF}/c:' support/shlib-install
    sed -i 's/-Wl,-rpath,[^ ]*//' support/shobj-conf
    ./configure --prefix=/usr --disable-static --with-curses --docdir=/usr/share/doc/readline
    make SHLIB_LIBS="-lncursesw"
    make install
}

m4_pkg() { cmi; }
bc_pkg() { CC='gcc -std=c99' ./configure --prefix=/usr -G -O3 -r; make; make install; }

flex_pkg() {
    cmi --docdir=/usr/share/doc/flex --disable-static
    ln -sfv flex   /usr/bin/lex
    ln -sfv flex.1 /usr/share/man/man1/lex.1
}

pkgconf_pkg() {
    cmi --disable-static --docdir=/usr/share/doc/pkgconf
    ln -sfv pkgconf   /usr/bin/pkg-config
    ln -sfv pkgconf.1 /usr/share/man/man1/pkg-config.1
}

binutils_pkg() {
    mkdir build; cd build
    ../configure --prefix=/usr       \
                 --sysconfdir=/etc   \
                 --enable-ld=default \
                 --enable-plugins    \
                 --enable-shared     \
                 --disable-werror    \
                 --enable-64-bit-bfd \
                 --enable-new-dtags  \
                 --with-system-zlib  \
                 --enable-default-hash-style=gnu
    make tooldir=/usr
    make tooldir=/usr install
    rm -rfv /usr/lib/lib{bfd,ctf,ctf-nobfd,gprofng,opcodes,sframe}.a /usr/share/doc/gprofng/
}

gmp_pkg() {
    # Generic build: the default would tune GMP to the build PC's CPU.
    cp -v configfsf.guess config.guess
    cp -v configfsf.sub   config.sub
    sed -i '/long long t1;/,+1s/()/(...)/' configure
    cmi --enable-cxx --disable-static --docdir=/usr/share/doc/gmp
}

mpfr_pkg() { cmi --disable-static --enable-thread-safe --docdir=/usr/share/doc/mpfr; }
mpc_pkg()  { cmi --disable-static --docdir=/usr/share/doc/mpc; }
attr_pkg() { cmi --disable-static --sysconfdir=/etc --docdir=/usr/share/doc/attr; }
acl_pkg()  { cmi --disable-static --docdir=/usr/share/doc/acl; }

libcap_pkg() {
    sed -i '/install -m.*STA/d' libcap/Makefile
    make prefix=/usr lib=lib
    make prefix=/usr lib=lib install
}

libxcrypt_pkg() {
    cmi --enable-hashes=strong,glibc --enable-obsolete-api=no \
        --disable-static --disable-failure-tokens
    # Also the old libcrypt.so.1, for prebuilt programs that still need it.
    make distclean
    ./configure --prefix=/usr --enable-hashes=strong,glibc --enable-obsolete-api=glibc \
                --disable-static --disable-failure-tokens
    make
    cp -av --remove-destination .libs/libcrypt.so.1* /usr/lib
}

shadow_pkg() {
    sed -i 's/groups$(EXEEXT) //' src/Makefile.in
    find man -name Makefile.in -exec sed -i 's/groups\.1 / /'   {} \;
    find man -name Makefile.in -exec sed -i 's/getspnam\.3 / /' {} \;
    find man -name Makefile.in -exec sed -i 's/passwd\.5 / /'   {} \;
    sed -e 's:#ENCRYPT_METHOD DES:ENCRYPT_METHOD YESCRYPT:' \
        -e 's:/var/spool/mail:/var/mail:'                   \
        -e '/PATH=/{s@/sbin:@@;s@/bin:@@}'                  \
        -i etc/login.defs
    touch /usr/bin/passwd
    ./configure --sysconfdir=/etc   \
                --disable-static    \
                --with-{b,yes}crypt \
                --without-libbsd    \
                --with-group-name-max-length=32
    make
    make exec_prefix=/usr install
    make -C man install-man
    pwconv
    grpconv
    mkdir -p /etc/default
    useradd -D --gid 999
    sed -i '/MAIL/s/yes/no/' /etc/default/useradd
}

gcc_pkg() {
    sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64
    mkdir build; cd build
    ../configure --prefix=/usr            \
                 LD=ld                    \
                 --enable-languages=c,c++ \
                 --enable-default-pie     \
                 --enable-default-ssp     \
                 --enable-host-pie        \
                 --disable-multilib       \
                 --disable-bootstrap      \
                 --disable-fixincludes    \
                 --with-system-zlib
    make
    make install
    local mach ver
    mach=$(gcc -dumpmachine); ver=$(gcc -dumpfullversion)
    chown -v -R root:root /usr/lib/gcc/$mach/$ver/include{,-fixed}
    ln -sfvr /usr/bin/cpp /usr/lib
    ln -sfv gcc.1 /usr/share/man/man1/cc.1
    ln -sfv ../../libexec/gcc/$mach/$ver/liblto_plugin.so /usr/lib/bfd-plugins/

    # Sanity check from the book: programs must use the system's loader.
    echo 'int main(){}' | cc -x c - -o a.out
    readelf -l a.out | grep ": $LOADER]"
    rm -v a.out

    mkdir -pv /usr/share/gdb/auto-load/usr/lib
    mv -v /usr/lib/*gdb.py /usr/share/gdb/auto-load/usr/lib
}

ncurses_pkg() {
    ./configure --prefix=/usr           \
                --mandir=/usr/share/man \
                --with-shared           \
                --without-debug         \
                --without-normal        \
                --with-cxx-shared       \
                --enable-pc-files       \
                --with-pkg-config-libdir=/usr/lib/pkgconfig
    make
    make DESTDIR=$PWD/dest install
    install -vm755 dest/usr/lib/libncursesw.so.6.5 /usr/lib
    rm -v  dest/usr/lib/libncursesw.so.6.5
    sed -e 's/^#if.*XOPEN.*$/#if 1/' -i dest/usr/include/curses.h
    cp -av dest/* /
    for lib in ncurses form panel menu ; do
        ln -sfv lib${lib}w.so /usr/lib/lib${lib}.so
        ln -sfv ${lib}w.pc    /usr/lib/pkgconfig/${lib}.pc
    done
    ln -sfv libncursesw.so /usr/lib/libcurses.so
}

sed_pkg()       { cmi; }
psmisc_pkg()    { cmi; }
gettext_pkg()   { cmi --disable-static --docdir=/usr/share/doc/gettext; chmod -v 0755 /usr/lib/preloadable_libintl.so; }
bison_pkg()     { cmi --docdir=/usr/share/doc/bison; }
grep_pkg()      { sed -i "s/echo/#echo/" src/egrep.sh; cmi; }
bash_pkg()      { cmi --without-bash-malloc --with-installed-readline --docdir=/usr/share/doc/bash; }
libtool_pkg()   { cmi; rm -fv /usr/lib/libltdl.a; }
gdbm_pkg()      { cmi --disable-static --enable-libgdbm-compat; }
gperf_pkg()     { cmi --docdir=/usr/share/doc/gperf; }
expat_pkg()     { cmi --disable-static --docdir=/usr/share/doc/expat; }

inetutils_pkg() {
    sed -i 's/def HAVE_TERMCAP_TGETENT/ 1/' telnet/telnet.c
    cmi --bindir=/usr/bin --localstatedir=/var --disable-logger --disable-whois \
        --disable-rcp --disable-rexec --disable-rlogin --disable-rsh --disable-servers
    mv -v /usr/{,s}bin/ifconfig
}

less_pkg() { cmi --sysconfdir=/etc; }

perl_pkg() {
    export BUILD_ZLIB=False
    export BUILD_BZIP2=0
    sh Configure -des                                          \
                 -D prefix=/usr                                \
                 -D vendorprefix=/usr                          \
                 -D privlib=/usr/lib/perl5/5.42/core_perl      \
                 -D archlib=/usr/lib/perl5/5.42/core_perl      \
                 -D sitelib=/usr/lib/perl5/5.42/site_perl      \
                 -D sitearch=/usr/lib/perl5/5.42/site_perl     \
                 -D vendorlib=/usr/lib/perl5/5.42/vendor_perl  \
                 -D vendorarch=/usr/lib/perl5/5.42/vendor_perl \
                 -D man1dir=/usr/share/man/man1                \
                 -D man3dir=/usr/share/man/man3                \
                 -D pager="/usr/bin/less -isR"                 \
                 -D useshrplib                                 \
                 -D usethreads
    make
    make install
}

xml_parser_pkg() { perl Makefile.PL; make; make install; }

intltool_pkg() {
    sed -i 's:\\\${:\\\$\\{:' intltool-update.in
    cmi
}

autoconf_pkg() { cmi; }
automake_pkg() { cmi --docdir=/usr/share/doc/automake; }

openssl_pkg() {
    ./config --prefix=/usr --openssldir=/etc/ssl --libdir=lib shared zlib-dynamic
    make
    sed -i '/INSTALL_LIBS/s/libcrypto.a libssl.a//' Makefile
    make MANSUFFIX=ssl install
}

libelf_pkg() {
    ./configure --prefix=/usr --disable-debuginfod --enable-libdebuginfod=dummy
    make
    make -C libelf install
    install -vm644 config/libelf.pc /usr/lib/pkgconfig
    rm -f /usr/lib/libelf.a
}

# Generic CPU (x86-64, or i586 for the 32-bit version) instead of the book's
# "native", which would tune libffi to the build PC's CPU.
libffi_pkg() { cmi --disable-static --with-gcc-arch=$GCC_ARCH; }

python_pkg() {
    cmi --enable-shared --with-system-expat --without-static-libpython
    cat > /etc/pip.conf << EOF
[global]
root-user-action = ignore
disable-pip-version-check = true
EOF
}

flit_core_pkg()  { pyinst flit_core; }
packaging_pkg()  { pyinst packaging; }
wheel_pkg()      { pyinst wheel; }
setuptools_pkg() { pyinst setuptools; }

ninja_pkg() {
    sed -i '/int Guess/a \
  int   j = 0;\
  char* jobs = getenv( "NINJAJOBS" );\
  if ( jobs != NULL ) j = atoi( jobs );\
  if ( j > 0 ) return j;\
' src/ninja.cc
    python3 configure.py --bootstrap --verbose
    install -vm755 ninja /usr/bin/
}

meson_pkg() { pyinst meson; }

kmod_pkg() {
    mkdir -p build; cd build
    meson setup --prefix=/usr .. --buildtype=release -D manpages=false
    ninja
    ninja install
}

coreutils_pkg() {
    patch -Np1 -i $SRC/coreutils-9.7-upstream_fix-1.patch
    patch -Np1 -i $SRC/coreutils-9.7-i18n-1.patch
    autoreconf -fv
    automake -af
    FORCE_UNSAFE_CONFIGURE=1 ./configure --prefix=/usr --enable-no-install-program=kill,uptime
    make
    make install
    mv -v /usr/bin/chroot /usr/sbin
    mv -v /usr/share/man/man1/chroot.1 /usr/share/man/man8/chroot.8
    sed -i 's/"1"/"8"/' /usr/share/man/man8/chroot.8
}

diffutils_pkg() { cmi; }

gawk_pkg() {
    sed -i 's/extras//' Makefile.in
    ./configure --prefix=/usr
    make
    rm -f /usr/bin/gawk-5.3.2
    make install
    ln -sfv gawk.1 /usr/share/man/man1/awk.1
}

findutils_pkg() { cmi --localstatedir=/var/lib/locate; }
groff_pkg()     { PAGE=$PAPER ./configure --prefix=/usr; make; make install; }

grub_pkg() {
    unset {C,CPP,CXX,LD}FLAGS
    echo depends bli part_gpt > grub-core/extra_deps.lst
    cmi --sysconfdir=/etc --disable-efiemu --disable-werror
    mkdir -p /usr/share/bash-completion/completions
    mv -v /etc/bash_completion.d/grub /usr/share/bash-completion/completions
}

gzip_pkg() { cmi; }

iproute2_pkg() {
    sed -i /ARPD/d Makefile
    rm -fv man/man8/arpd.8
    make NETNS_RUN_DIR=/run/netns
    make SBINDIR=/usr/sbin install
}

kbd_pkg() {
    patch -Np1 -i $SRC/kbd-2.8.0-backspace-1.patch
    sed -i '/RESIZECONS_PROGS=/s/yes/no/' configure
    sed -i 's/resizecons.8 //' docs/man/man8/Makefile.in
    cmi --disable-vlock
}

libpipeline_pkg() { cmi; }
make_pkg()        { cmi; }
patch_pkg()       { cmi; }
tar_pkg()         { FORCE_UNSAFE_CONFIGURE=1 ./configure --prefix=/usr; make; make install; }

texinfo_pkg() {
    sed 's/! $output_file eq/$output_file ne/' -i tp/Texinfo/Convert/*.pm
    cmi
    pushd /usr/share/info
      rm -fv dir
      for f in *; do install-info $f dir 2>/dev/null || true; done
    popd
}

vim_pkg() {
    echo '#define SYS_VIMRC_FILE "/etc/vimrc"' >> src/feature.h
    cmi
    ln -sfv vim /usr/bin/vi
    for L in /usr/share/man/{,*/}man1/vim.1; do
        ln -sfv vim.1 $(dirname $L)/vi.1
    done
    cat > /etc/vimrc << "EOF"
" Begin /etc/vimrc

" Ensure defaults are set before customizing settings, not after
source $VIMRUNTIME/defaults.vim
let skip_defaults_vim=1

set nocompatible
set backspace=2
set mouse=
syntax on
if (&term == "xterm") || (&term == "putty")
  set background=dark
endif

" End /etc/vimrc
EOF
}

markupsafe_pkg() { pyinst Markupsafe; }
jinja2_pkg()     { pyinst Jinja2; }

udev_pkg() {
    sed -e 's/GROUP="render"/GROUP="video"/' \
        -e 's/GROUP="sgx", //'               \
        -i rules.d/50-udev-default.rules.in
    sed -i '/systemd-sysctl/s/^/#/' rules.d/99-systemd.rules.in
    sed -e '/NETWORK_DIRS/s/systemd/udev/' -i src/libsystemd/sd-network/network-util.h
    mkdir -p build; cd build
    meson setup ..                  \
          --prefix=/usr             \
          --buildtype=release       \
          -D mode=release           \
          -D dev-kvm-mode=0660      \
          -D link-udev-shared=false \
          -D logind=false           \
          -D vconsole=false
    export udev_helpers=$(grep "'name' :" ../src/udev/meson.build | \
                          awk '{print $3}' | tr -d ",'" | grep -v 'udevadm')
    ninja udevadm systemd-hwdb                                           \
          $(ninja -n | grep -Eo '(src/(lib)?udev|rules.d|hwdb.d)/[^ ]*') \
          $(realpath libudev.so --relative-to .)                         \
          $udev_helpers
    install -vm755 -d {/usr/lib,/etc}/udev/{hwdb.d,rules.d,network}
    install -vm755 -d /usr/{lib,share}/pkgconfig
    install -vm755 udevadm                             /usr/bin/
    install -vm755 systemd-hwdb                        /usr/bin/udev-hwdb
    ln      -svfn  ../bin/udevadm                      /usr/sbin/udevd
    cp      -av    libudev.so{,*[0-9]}                 /usr/lib/
    install -vm644 ../src/libudev/libudev.h            /usr/include/
    install -vm644 src/libudev/*.pc                    /usr/lib/pkgconfig/
    install -vm644 src/udev/*.pc                       /usr/share/pkgconfig/
    install -vm644 ../src/udev/udev.conf               /etc/udev/
    install -vm644 rules.d/* ../rules.d/README         /usr/lib/udev/rules.d/
    install -vm644 $(find ../rules.d/*.rules \
                          -not -name '*power-switch*') /usr/lib/udev/rules.d/
    install -vm644 hwdb.d/*  ../hwdb.d/{*.hwdb,README} /usr/lib/udev/hwdb.d/
    install -vm755 $udev_helpers                       /usr/lib/udev
    install -vm644 ../network/99-default.link          /usr/lib/udev/network
    tar -xvf $SRC/udev-lfs-20230818.tar.xz
    make -f udev-lfs-20230818/Makefile.lfs install
    unset udev_helpers
    udev-hwdb update
}

man_db_pkg() {
    cmi --docdir=/usr/share/doc/man-db --sysconfdir=/etc --disable-setuid \
        --enable-cache-owner=bin --with-browser=/usr/bin/lynx \
        --with-vgrind=/usr/bin/vgrind --with-grap=/usr/bin/grap \
        --with-systemdtmpfilesdir= --with-systemdsystemunitdir=
}

procps_pkg() { cmi --docdir=/usr/share/doc/procps-ng --disable-static --disable-kill --enable-watch8bit; }

util_linux_pkg() {
    ./configure --bindir=/usr/bin     \
                --libdir=/usr/lib     \
                --runstatedir=/run    \
                --sbindir=/usr/sbin   \
                --disable-chfn-chsh   \
                --disable-login       \
                --disable-nologin     \
                --disable-su          \
                --disable-setpriv     \
                --disable-runuser     \
                --disable-pylibmount  \
                --disable-liblastlog2 \
                --disable-static      \
                --without-python      \
                --without-systemd     \
                --without-systemdsystemunitdir        \
                ADJTIME_PATH=/var/lib/hwclock/adjtime \
                --docdir=/usr/share/doc/util-linux
    make
    make install
}

e2fsprogs_pkg() {
    mkdir build; cd build
    ../configure --prefix=/usr --sysconfdir=/etc --enable-elf-shlibs \
                 --disable-libblkid --disable-libuuid --disable-uuidd --disable-fsck
    make
    make install
    rm -fv /usr/lib/{libcom_err,libe2p,libext2fs,libss}.a
    gunzip -fv /usr/share/info/libext2fs.info.gz
    install-info --dir-file=/usr/share/info/dir /usr/share/info/libext2fs.info
    sed 's/metadata_csum_seed,//' -i /etc/mke2fs.conf
}

sysklogd_pkg() {
    cmi --sysconfdir=/etc --runstatedir=/run --without-logger --disable-static \
        --docdir=/usr/share/doc/sysklogd
    cat > /etc/syslog.conf << "EOF"
# Begin /etc/syslog.conf

auth,authpriv.* -/var/log/auth.log
*.*;auth,authpriv.none -/var/log/sys.log
daemon.* -/var/log/daemon.log
kern.* -/var/log/kern.log
mail.* -/var/log/mail.log
user.* -/var/log/user.log
*.emerg *

# Do not open any internet ports.
secure_mode 2

# End /etc/syslog.conf
EOF
}

sysvinit_pkg() {
    patch -Np1 -i $SRC/sysvinit-3.14-consolidated-1.patch
    make
    make install
}

cleanup_pkg() {
    find /tmp -mindepth 1 -delete
    find /usr/lib /usr/libexec -name \*.la -delete
    find /usr -depth -name "$(uname -m)-lfs-linux-gnu*" | xargs rm -rf
}

build 8.03-man-pages  'man-pages-[0-9]*.tar.xz'   man_pages
build 8.04-iana-etc   'iana-etc-[0-9]*.tar.gz'    iana_etc
build 8.05-glibc      'glibc-[0-9]*.tar.xz'       glibc_pkg
build 8.06-zlib       'zlib-[0-9]*.tar.gz'        zlib_pkg
build 8.07-bzip2      'bzip2-[0-9]*.tar.gz'       bzip2_pkg
build 8.08-xz         'xz-[0-9]*.tar.xz'          xz_pkg
build 8.09-lz4        'lz4-[0-9]*.tar.gz'         lz4_pkg
build 8.10-zstd       'zstd-[0-9]*.tar.gz'        zstd_pkg
build 8.11-file       'file-[0-9]*.tar.gz'        file_pkg
build 8.12-readline   'readline-[0-9]*.tar.gz'    readline_pkg
build 8.13-m4         'm4-[0-9]*.tar.xz'          m4_pkg
build 8.14-bc         'bc-[0-9]*.tar.xz'          bc_pkg
build 8.15-flex       'flex-[0-9]*.tar.gz'        flex_pkg
build 8.19-pkgconf    'pkgconf-[0-9]*.tar.xz'     pkgconf_pkg
build 8.20-binutils   'binutils-[0-9]*.tar.xz'    binutils_pkg
build 8.21-gmp        'gmp-[0-9]*.tar.xz'         gmp_pkg
build 8.22-mpfr       'mpfr-[0-9]*.tar.xz'        mpfr_pkg
build 8.23-mpc        'mpc-[0-9]*.tar.gz'         mpc_pkg
build 8.24-attr       'attr-[0-9]*.tar.gz'        attr_pkg
build 8.25-acl        'acl-[0-9]*.tar.xz'         acl_pkg
build 8.26-libcap     'libcap-[0-9]*.tar.xz'      libcap_pkg
build 8.27-libxcrypt  'libxcrypt-[0-9]*.tar.xz'   libxcrypt_pkg
build 8.28-shadow     'shadow-[0-9]*.tar.xz'      shadow_pkg
build 8.29-gcc        'gcc-[0-9]*.tar.xz'         gcc_pkg
build 8.30-ncurses    'ncurses-[0-9]*.tgz'        ncurses_pkg
build 8.31-sed        'sed-[0-9]*.tar.xz'         sed_pkg
build 8.32-psmisc     'psmisc-[0-9]*.tar.xz'      psmisc_pkg
build 8.33-gettext    'gettext-[0-9]*.tar.xz'     gettext_pkg
build 8.34-bison      'bison-[0-9]*.tar.xz'       bison_pkg
build 8.35-grep       'grep-[0-9]*.tar.xz'        grep_pkg
build 8.36-bash       'bash-[0-9]*.tar.gz'        bash_pkg

# Continue in the newly built bash, as the book does.
if [ -z "${NEW_BASH:-}" ]; then NEW_BASH=1 exec /usr/bin/bash "$0" "$@"; fi

build 8.37-libtool    'libtool-[0-9]*.tar.xz'     libtool_pkg
build 8.38-gdbm       'gdbm-[0-9]*.tar.gz'        gdbm_pkg
build 8.39-gperf      'gperf-[0-9]*.tar.gz'       gperf_pkg
build 8.40-expat      'expat-[0-9]*.tar.xz'       expat_pkg
build 8.41-inetutils  'inetutils-[0-9]*.tar.xz'   inetutils_pkg
build 8.42-less       'less-[0-9]*.tar.gz'        less_pkg
build 8.43-perl       'perl-[0-9]*.tar.xz'        perl_pkg
build 8.44-xml-parser 'XML-Parser-[0-9]*.tar.gz'  xml_parser_pkg
build 8.45-intltool   'intltool-[0-9]*.tar.gz'    intltool_pkg
build 8.46-autoconf   'autoconf-[0-9]*.tar.xz'    autoconf_pkg
build 8.47-automake   'automake-[0-9]*.tar.xz'    automake_pkg
build 8.48-openssl    'openssl-[0-9]*.tar.gz'     openssl_pkg
build 8.49-libelf     'elfutils-[0-9]*.tar.bz2'   libelf_pkg
build 8.50-libffi     'libffi-[0-9]*.tar.gz'      libffi_pkg
build 8.51-python     'Python-[0-9]*.tar.xz'      python_pkg
build 8.52-flit-core  'flit_core-[0-9]*.tar.gz'   flit_core_pkg
build 8.53-packaging  'packaging-[0-9]*.tar.gz'   packaging_pkg
build 8.54-wheel      'wheel-[0-9]*.tar.gz'       wheel_pkg
build 8.55-setuptools 'setuptools-[0-9]*.tar.gz'  setuptools_pkg
build 8.56-ninja      'ninja-[0-9]*.tar.gz'       ninja_pkg
build 8.57-meson      'meson-[0-9]*.tar.gz'       meson_pkg
build 8.58-kmod       'kmod-[0-9]*.tar.xz'        kmod_pkg
build 8.59-coreutils  'coreutils-[0-9]*.tar.xz'   coreutils_pkg
build 8.60-diffutils  'diffutils-[0-9]*.tar.xz'   diffutils_pkg
build 8.61-gawk       'gawk-[0-9]*.tar.xz'        gawk_pkg
build 8.62-findutils  'findutils-[0-9]*.tar.xz'   findutils_pkg
build 8.63-groff      'groff-[0-9]*.tar.gz'       groff_pkg
build 8.64-grub       'grub-[0-9]*.tar.xz'        grub_pkg
build 8.65-gzip       'gzip-[0-9]*.tar.xz'        gzip_pkg
build 8.66-iproute2   'iproute2-[0-9]*.tar.xz'    iproute2_pkg
build 8.67-kbd        'kbd-[0-9]*.tar.xz'         kbd_pkg
build 8.68-libpipeline 'libpipeline-[0-9]*.tar.gz' libpipeline_pkg
build 8.69-make       'make-[0-9]*.tar.gz'        make_pkg
build 8.70-patch      'patch-[0-9]*.tar.xz'       patch_pkg
build 8.71-tar        'tar-[0-9]*.tar.xz'         tar_pkg
build 8.72-texinfo    'texinfo-[0-9]*.tar.xz'     texinfo_pkg
build 8.73-vim        'vim-[0-9]*.tar.gz'         vim_pkg
build 8.74-markupsafe 'markupsafe-[0-9]*.tar.gz'  markupsafe_pkg
build 8.75-jinja2     'jinja2-[0-9]*.tar.gz'      jinja2_pkg
build 8.76-udev       'systemd-[0-9]*.tar.gz'     udev_pkg
build 8.77-man-db     'man-db-[0-9]*.tar.xz'      man_db_pkg
build 8.78-procps     'procps-ng-[0-9]*.tar.xz'   procps_pkg
build 8.79-util-linux 'util-linux-[0-9]*.tar.xz'  util_linux_pkg
build 8.80-e2fsprogs  'e2fsprogs-[0-9]*.tar.gz'   e2fsprogs_pkg
build 8.81-sysklogd   'sysklogd-[0-9]*.tar.gz'    sysklogd_pkg
build 8.82-sysvinit   'sysvinit-[0-9]*.tar.xz'    sysvinit_pkg
step  8.85-cleanup                                cleanup_pkg

echo "Chapter 8 finished: the system software is built."
