#!/bin/bash
# Normal user accounts: sudo, and the default files for new users.
# Runs inside the chroot:  ./06-chroot.sh 20-users.sh
# The live user and the installer's account setup are in 13-iso.sh and
# iso/vespera-install.
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

sudo_pkg() {
    ./configure --prefix=/usr --libexecdir=/usr/lib --with-secure-path \
                --with-env-editor --with-passprompt="[sudo] password for %p: "
    make
    make install
}

users_config() {
    # Members of the "wheel" group may run administrator commands with sudo.
    install -d -m750 /etc/sudoers.d
    cat > /etc/sudoers.d/00-vespera << "EOF"
Defaults secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin"
%wheel ALL=(ALL) ALL
EOF
    chmod 440 /etc/sudoers.d/00-vespera
    visudo -c >/dev/null

    # Groups a desktop user needs: sound, video, input devices, USB sticks.
    getent group plugdev >/dev/null || groupadd -g 46 plugdev
    sed -i 's/^GROUP=.*/GROUP=999/' /etc/default/useradd

    # Default files for every new user.
    install -d /etc/skel
    cat > /etc/skel/.bash_profile << "EOF"
# ~/.bash_profile: read at login.
[ -f ~/.bashrc ] && . ~/.bashrc
# Start the desktop after logging in on the first console (Alt+F1).
# The other consoles (Alt+F2) stay in text mode. After "Log out" in the
# desktop menu you are back at this command line.
if [ -z "$DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    # Only if the PC has enough memory for the desktop (see /etc/vespera).
    mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
    if [ "$mem_kb" -ge "$(cat /etc/vespera/desktop-min-kb 2>/dev/null || echo 0)" ]; then
        startx
        clear
        echo "The desktop is closed. Type startx to start it again, or logout to log out."
    else
        echo "This PC has too little memory to start the desktop automatically."
        echo "Type startx to try it anyway."
    fi
fi
EOF
    cat > /etc/skel/.bashrc << "EOF"
# ~/.bashrc: settings for interactive shells.
PS1='\u@\h:\w\$ '
alias ls='ls --color=auto'
alias ll='ls -l'
EOF
    # Minimum memory (MemTotal, in kB) to start the desktop automatically.
    # 64-bit: the desktop needs a 128 MB PC (about 100 MB usable).
    # 32-bit: programs are smaller; a 64 MB PC is the target.
    install -d /etc/vespera
    case $VESPERA_ARCH in
        x86_64) echo 90000 > /etc/vespera/desktop-min-kb ;;
        *)      echo 40000 > /etc/vespera/desktop-min-kb ;;
    esac

    # Root gets the same shell settings, but no automatic desktop.
    cp /etc/skel/.bashrc /root/.bashrc
    [ -f /root/.bash_profile ] || echo '[ -f ~/.bashrc ] && . ~/.bashrc' > /root/.bash_profile
}

build 20.01-sudo 'hardware/sudo-*.tar.gz' sudo_pkg
rm -f "$LFS/logs/20.02-users-config.done"
step  20.02-users-config users_config
echo "User account support installed."
