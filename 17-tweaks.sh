#!/bin/bash
# Vespera's small changes to standard behaviour. Cheap, so always re-applied.
# Runs inside the chroot:  ./06-chroot.sh 17-tweaks.sh
set -euo pipefail
cd "$(dirname "$0")"; . ./config.sh; . ./lib.sh
need_chroot

tweaks() {
    # Programs in /usr/local/bin come first, so Vespera's small wrappers there
    # take the place of the standard commands. Normal users also get /usr/sbin:
    # tools like ip, iw, lspci and vespera-wifi live there.
    sed -i -e 's|^ENV_SUPATH.*|ENV_SUPATH\tPATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin|' \
           -e 's|^ENV_PATH.*|ENV_PATH\tPATH=/usr/local/bin:/usr/bin:/usr/sbin|' /etc/login.defs
    install -d /usr/local/bin

    # ping: stop after 4 replies, like on Windows, unless a limit is given.
    cat > /usr/local/bin/ping << "EOF"
#!/bin/sh
# Vespera Linux: "ping HOST" stops after 4 replies, like on Windows.
# Give your own limit to change that: ping -c 20 HOST, or ping -w 60 HOST
# (stop after 60 seconds). Ctrl+C stops it at any time.
for arg in "$@"; do
    case $arg in
        -c*|--count*|-w*|--timeout*|-f|--flood|--help|--usage|-V|--version|-\?)
            exec /usr/bin/ping "$@" ;;
    esac
done
exec /usr/bin/ping -c 4 "$@"
EOF
    chmod 755 /usr/local/bin/ping

    # "which": not in LFS; this is the small script BLFS suggests instead.
    cat > /usr/bin/which << "EOF"
#!/bin/bash
type -pa "$@" | head -n 1 ; exit ${PIPESTATUS[0]}
EOF
    chmod 755 /usr/bin/which

    # Set the clock from the internet at start-up. Many old PCs have a flat
    # clock battery, and PCs that also run Windows keep the clock in local
    # time; a wrong date breaks HTTPS. Reads the Date header of a web server
    # over plain HTTP (works even with a very wrong clock); does nothing
    # without a network. Runs in the background, so start-up does not wait.
    cat > /etc/rc.d/init.d/timesync << "EOF"
#!/bin/sh
# Vespera: set the system clock from the internet at start-up.
case "$1" in
    start)
        (
            for i in $(seq 1 45); do
                d=$(wget -q -S --spider --max-redirect=0 --timeout=5 --tries=1 \
                        http://www.kernel.org/ 2>&1 | sed -n 's/^ *Date: //p' | head -n 1)
                if [ -n "$d" ] && date -s "$d" >/dev/null 2>&1; then exit 0; fi
                sleep 2
            done
        ) </dev/null >/dev/null 2>&1 &
        ;;
    stop|status) ;;
    *) echo "Usage: $0 start"; exit 1 ;;
esac
EOF
    chmod 755 /etc/rc.d/init.d/timesync
    for r in 2 3 4 5; do ln -sfn ../init.d/timesync /etc/rc.d/rc$r.d/S21timesync; done

    # Keyboard layout of the console and the desktop (also used by the installer).
    install -m755 "$SCRIPTS/desktop/vespera-keyboard" /usr/sbin/vespera-keyboard
}
SCRIPTS=$PWD

rm -f "$LFS/logs/17.01-tweaks.done"
step 17.01-tweaks tweaks
echo "Tweaks applied."
