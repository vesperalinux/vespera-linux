#!/bin/bash
# Book chapter 9, 10.2 and 11.1: boot scripts, settings, fstab, branding.
# Runs inside the chroot:  ./06-chroot.sh 10-config.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

bootscripts_pkg() { make install; }

settings() {
    # 9.5 Network: eth0 (kernel option net.ifnames=0) with a fixed address.
    cat > /etc/sysconfig/ifconfig.eth0 << EOF
ONBOOT=yes
IFACE=eth0
SERVICE=ipv4-static
IP=$NET_IP
GATEWAY=$NET_GATEWAY
PREFIX=$NET_PREFIX
BROADCAST=$NET_BROADCAST
EOF
    cat > /etc/resolv.conf << EOF
# Begin /etc/resolv.conf
nameserver $NET_DNS
# End /etc/resolv.conf
EOF
    echo "$DISTRO_ID" > /etc/hostname
    cat > /etc/hosts << EOF
# Begin /etc/hosts

127.0.0.1 localhost.localdomain localhost
127.0.1.1 $DISTRO_ID.localdomain $DISTRO_ID
::1       localhost ip6-localhost ip6-loopback
ff02::1   ip6-allnodes
ff02::2   ip6-allrouters

# End /etc/hosts
EOF

    # 9.6 SysVinit. Two login consoles instead of six, to save memory.
    cat > /etc/inittab << "EOF"
# Begin /etc/inittab

id:3:initdefault:

si::sysinit:/etc/rc.d/init.d/rc S

l0:0:wait:/etc/rc.d/init.d/rc 0
l1:S1:wait:/etc/rc.d/init.d/rc 1
l2:2:wait:/etc/rc.d/init.d/rc 2
l3:3:wait:/etc/rc.d/init.d/rc 3
l4:4:wait:/etc/rc.d/init.d/rc 4
l5:5:wait:/etc/rc.d/init.d/rc 5
l6:6:wait:/etc/rc.d/init.d/rc 6

ca:12345:ctrlaltdel:/sbin/shutdown -t1 -a -r now

su:S06:once:/sbin/sulogin
s1:1:respawn:/sbin/sulogin

1:2345:respawn:/sbin/agetty --noclear tty1 9600
2:2345:respawn:/sbin/agetty tty2 9600

# End /etc/inittab
EOF
    cat > /etc/sysconfig/clock << "EOF"
# Begin /etc/sysconfig/clock

UTC=1

# Set this to any options you might need to give to hwclock,
# such as machine hardware clock type for Alphas.
# --noadjfile: udev runs setclock while / is still read-only, and hwclock
# would otherwise fail trying to use /var/lib/hwclock/adjtime.
CLOCKPARAMS=--noadjfile

# End /etc/sysconfig/clock
EOF
    # US English keyboard is the kernel default, so no KEYMAP is needed.
    # LOGLEVEL 4: only kernel errors go to the screen while booting.
    cat > /etc/sysconfig/console << "EOF"
# Begin /etc/sysconfig/console

UNICODE="1"
LOGLEVEL="4"

# End /etc/sysconfig/console
EOF

    # 9.7 Locale
    cat > /etc/profile << "EOF"
# Begin /etc/profile

for i in $(locale); do
  unset ${i%=*}
done

if [[ "$TERM" = linux ]]; then
  export LANG=C.UTF-8
else
  export LANG=en_US.UTF-8
fi

# End /etc/profile
EOF

    # 9.8 inputrc
    cat > /etc/inputrc << "EOF"
# Begin /etc/inputrc

# Allow the command prompt to wrap to the next line
set horizontal-scroll-mode Off

# Enable 8-bit input
set meta-flag On
set input-meta On

# Turns off 8th bit stripping
set convert-meta Off

# Keep the 8th bit for display
set output-meta On

# none, visible or audible
set bell-style none

"\eOd": backward-word
"\eOc": forward-word

# for linux console
"\e[1~": beginning-of-line
"\e[4~": end-of-line
"\e[5~": beginning-of-history
"\e[6~": end-of-history
"\e[3~": delete-char
"\e[2~": quoted-insert

# for xterm
"\eOH": beginning-of-line
"\eOF": end-of-line

# for Konsole
"\e[H": beginning-of-line
"\e[F": end-of-line

# End /etc/inputrc
EOF

    # 9.9 shells
    cat > /etc/shells << "EOF"
# Begin /etc/shells

/bin/sh
/bin/bash

# End /etc/shells
EOF

    # 10.2 fstab. No swap partition; compressed RAM swap comes later.
    cat > /etc/fstab << EOF
# Begin /etc/fstab

# file system    mount-point    type     options             dump  fsck
LABEL=$IMAGE_LABEL  /              ext4     defaults            1     1
proc             /proc          proc     nosuid,noexec,nodev 0     0
sysfs            /sys           sysfs    nosuid,noexec,nodev 0     0
devpts           /dev/pts       devpts   gid=5,mode=620      0     0
tmpfs            /run           tmpfs    defaults            0     0
devtmpfs         /dev           devtmpfs mode=0755,nosuid    0     0
tmpfs            /dev/shm       tmpfs    nosuid,nodev        0     0
cgroup2          /sys/fs/cgroup cgroup2  nosuid,noexec,nodev 0     0

# End /etc/fstab
EOF

    # 10.3 modprobe settings from the book
    install -v -m755 -d /etc/modprobe.d
    cat > /etc/modprobe.d/usb.conf << "EOF"
# Begin /etc/modprobe.d/usb.conf

install ohci_hcd /sbin/modprobe ehci_hcd ; /sbin/modprobe -i ohci_hcd ; true
install uhci_hcd /sbin/modprobe ehci_hcd ; /sbin/modprobe -i uhci_hcd ; true

# End /etc/modprobe.d/usb.conf
EOF

    # The kernel sets the clock from the hardware clock at boot (RTC_HCTOSYS).
    # The book's udev rule runs setclock again while / is still read-only,
    # where it fails, so drop that; setclock still saves the time at shutdown.
    sed -i 's|, RUN+="/etc/rc.d/init.d/setclock start"||' /etc/udev/rules.d/55-lfs.rules

    # Root has no password yet; it must be set at the first login.
    passwd -d root
    chage -d 0 root
}

branding() {
    echo 12.4 > /etc/lfs-release
    cat > /etc/lsb-release << EOF
DISTRIB_ID="$DISTRO_NAME"
DISTRIB_RELEASE="$DISTRO_VERSION"
DISTRIB_CODENAME="first-light"
DISTRIB_DESCRIPTION="$DISTRO_NAME $DISTRO_VERSION"
EOF
    cat > /etc/os-release << EOF
NAME="$DISTRO_NAME"
VERSION="$DISTRO_VERSION"
ID=$DISTRO_ID
ID_LIKE=lfs
PRETTY_NAME="$DISTRO_NAME $DISTRO_VERSION"
VERSION_CODENAME="first-light"
BUILD_ID="lfs-12.4"
EOF
    printf '\n%s %s  (\\l)\n\n' "$DISTRO_NAME" "$DISTRO_VERSION" > /etc/issue
}

build 9.02-bootscripts 'lfs-bootscripts-[0-9]*.tar.xz' bootscripts_pkg
step  9.05-settings  settings
step  11.1-branding  branding
echo "Settings done. Next: ./06-chroot.sh 11-kernel.sh"
