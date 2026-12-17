#!/bin/bash
# Book 7.5 to 7.13: layout, essential files and the last temporary tools.
# Runs inside the chroot:  ./06-chroot.sh 07-chroot-tools.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

layout() {
    mkdir -pv /{boot,home,mnt,opt,srv}
    mkdir -pv /etc/{opt,sysconfig}
    mkdir -pv /lib/firmware
    mkdir -pv /media/{floppy,cdrom}
    mkdir -pv /usr/{,local/}{include,src}
    mkdir -pv /usr/lib/locale
    mkdir -pv /usr/local/{bin,lib,sbin}
    mkdir -pv /usr/{,local/}share/{color,dict,doc,info,locale,man}
    mkdir -pv /usr/{,local/}share/{misc,terminfo,zoneinfo}
    mkdir -pv /usr/{,local/}share/man/man{1..8}
    mkdir -pv /var/{cache,local,log,mail,opt,spool}
    mkdir -pv /var/lib/{color,misc,locate,hwclock}
    ln -sfnv /run /var/run
    ln -sfnv /run/lock /var/lock
    install -dv -m 0750 /root
    install -dv -m 1777 /tmp /var/tmp

    ln -sfnv /proc/self/mounts /etc/mtab

    cat > /etc/hosts << EOF
127.0.0.1  localhost $DISTRO_ID
::1        localhost
EOF

    cat > /etc/passwd << "EOF"
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF

    cat > /etc/group << "EOF"
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
input:x:24:
mail:x:34:
kvm:x:61:
uuidd:x:80:
wheel:x:97:
users:x:999:
nogroup:x:65534:
EOF

    touch /var/log/{btmp,lastlog,faillog,wtmp}
    chgrp -v utmp /var/log/lastlog
    chmod -v 664  /var/log/lastlog
    chmod -v 600  /var/log/btmp
}

gettext_pkg() {
    ./configure --disable-shared
    make
    cp -v gettext-tools/src/{msgfmt,msgmerge,xgettext} /usr/bin
}

bison_pkg() {
    ./configure --prefix=/usr --docdir=/usr/share/doc/bison
    make
    make install
}

perl_pkg() {
    sh Configure -des                                         \
                 -D prefix=/usr                               \
                 -D vendorprefix=/usr                         \
                 -D useshrplib                                \
                 -D privlib=/usr/lib/perl5/5.42/core_perl     \
                 -D archlib=/usr/lib/perl5/5.42/core_perl     \
                 -D sitelib=/usr/lib/perl5/5.42/site_perl     \
                 -D sitearch=/usr/lib/perl5/5.42/site_perl    \
                 -D vendorlib=/usr/lib/perl5/5.42/vendor_perl \
                 -D vendorarch=/usr/lib/perl5/5.42/vendor_perl
    make
    make install
}

python_pkg() {
    ./configure --prefix=/usr       \
                --enable-shared     \
                --without-ensurepip \
                --without-static-libpython
    make
    make install
}

texinfo_pkg() {
    ./configure --prefix=/usr
    make
    make install
}

util_linux() {
    ./configure --libdir=/usr/lib     \
                --runstatedir=/run    \
                --disable-chfn-chsh   \
                --disable-login       \
                --disable-nologin     \
                --disable-su          \
                --disable-setpriv     \
                --disable-runuser     \
                --disable-pylibmount  \
                --disable-static      \
                --disable-liblastlog2 \
                --without-python      \
                ADJTIME_PATH=/var/lib/hwclock/adjtime \
                --docdir=/usr/share/doc/util-linux
    make
    make install
}

cleanup_pkg() {
    rm -rf /usr/share/{info,man,doc}/*
    find /usr/{lib,libexec} -name \*.la -delete
    rm -rf /tools
}

step  7.05-layout                          layout
build 7.07-gettext   'gettext-[0-9]*.tar.xz'    gettext_pkg
build 7.08-bison     'bison-[0-9]*.tar.xz'      bison_pkg
build 7.09-perl      'perl-[0-9]*.tar.xz'       perl_pkg
build 7.10-python    'Python-[0-9]*.tar.xz'     python_pkg
build 7.11-texinfo   'texinfo-[0-9]*.tar.xz'    texinfo_pkg
build 7.12-util-linux 'util-linux-[0-9]*.tar.xz' util_linux
step  7.13-cleanup                         cleanup_pkg

echo "Chapter 7 finished. Next: ./06-chroot.sh 08-system.sh"
